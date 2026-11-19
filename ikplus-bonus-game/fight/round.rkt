#lang racket/base

;;; Fight / Round Progression and Results

;; Implements the fight's clock, ranking, result announcements and continuation decisions. The
;; session invokes these transitions at the appropriate service or publication boundary;
;; campaign/session.rkt handles the bonus scenes requested by the resulting round state.
;;
;; fight-round holds a packed-BCD level and seconds clock, phase/hold counters, difficulty and bonus
;; scheduling. Rankings compare unsigned round points followed by the packed-BCD round score.
;; Original result-table indices encode ties and human flags. Local multiplayer uses a separate
;; retention rule that keeps every human playing.
;;
;; make-round initializes bookkeeping; advance-round! resets the bout and selects an ordinary fight
;; or alternating bonus. advance-fight-clock! services the 50 Hz divider. begin-results!,
;; rank-fighters and result-index prepare standings, while apply-retention! and idle-participant!
;; implement continuation/elimination. prepare-time-award! converts each remaining second into a
;; winner's 100-point award.

(require "ai.rkt" "animation.rkt" "bank.rkt" "../game/number.rkt" "random.rkt" "rules.rkt"
         "score.rkt" "state.rkt")

(provide make-round advance-round! fight-continues? advance-fight-clock!
         rank-fighters result-index begin-results! hold-round-phase!
         idle-participant! apply-retention! prepare-time-award!)

; make-round : -> fight-round?
;   Creates initial round bookkeeping with a 30-second BCD clock and no pending result or bonus.
(define (make-round)
  (fight-round 0 #x30 25 0 0 0 0 0 0 #f 'fight 'fight 0
               '(0 1 2) 0 0 #f #f 0 #f #xff 0 0 #f))

; advance-round! : fight-state? -> (or/c 'fight 'ball 'bomb)
;   Clears per-round scores, advances level and AI settings, and selects the next fight or alternating
;   bonus destination.
(define (advance-round! state)
  (define r (fight-state-round state))
  (define fighters (fight-state-fighters state))
  (define human-count (for/sum ([f (in-vector fighters)]) (fighter-human f)))
  (set-fight-round-human-count! r human-count)
  (set-fight-state-pending-score! state 0)
  (set-fight-state-pending-points! state 0)
  (set-fight-state-score-latch! state 0)
  (for ([i (in-range 2 -1 -1)])
    (define f (vector-ref fighters i))
    (set-fighter-round-score! f 0)
    (set-fighter-points! f 0)
    (set-fighter-last-request! f 0)
    (set-fighter-hit! f 0)
    (set-fighter-hit-this-pass?! f #f))
  (set-fight-state-last-contact! state #f)
  (when (zero? human-count)
    (set-fight-round-number! r 0)
    (set-fight-round-bonus-counter! r 0)
    (for ([f (in-vector fighters)]) (set-fighter-total-score! f 0))
    (define difficulty (add1 (fight-round-difficulty r)))
    (set-fight-round-difficulty! r (if (>= difficulty 4) 2 difficulty)))
  (set-fight-round-time! r #x30)
  (set-fight-round-divider! r 25)
  (when (< (fight-round-number r) #x99)
    (set-fight-round-number! r (bcd+ (fight-round-number r) 1 2)))
  (configure-ai! state)
  (define count (add1 (fight-round-bonus-counter r)))
  (cond [(= count 3)
         (define bomb? (fight-round-next-bonus-bomb? r))
         (set-fight-round-destination! r (if bomb? 'bomb 'ball))
         (set-fight-round-bonus-counter! r 0)
         (set-fight-round-next-bonus-bomb?! r (not bomb?))
         (set-fight-round-difficulty! r (min 5 (add1 (fight-round-difficulty r))))]
        [else
         (set-fight-round-destination! r 'fight)
         (set-fight-round-bonus-counter! r count)])
  (define destination (fight-round-destination r))
  (set-fight-round-message-number! r 0)
  (set-fight-round-aux-id! r 0)
  (set-fight-round-aux-ticks! r 0)
  (set-fight-round-suppress-recovery-sound?! r #f)
  (if (eq? destination 'fight)
      (begin
        (initialize-fighters! state)
        (hold-round-phase! state 'fight 0 #f))
      (hold-round-phase! state 'await-bonus 0 #f))
  destination)

;; $6394 is reached only on the ordinary-fight branch of AdvanceRoundCycle.
;; In particular a bonus must not consume these three starting-position draws.

; initialize-fighters! : fight-state? -> void?
;   $6394 is reached only on the ordinary-fight branch of AdvanceRoundCycle.
(define (initialize-fighters! state)
  (define r (fight-state-round state))
  (define bank (fight-state-bank state))
  (define human-count (fight-round-human-count r))
  (for ([i (in-range 2 -1 -1)])
    (define f (fighter-at state i))
    (set-fighter-request! f 0)
    (set-fighter-pose! f 0)
    (set-fighter-hit-ticks! f 0)
    (set-fighter-award-ticks! f 0)
    (set-fighter-burst?! f #f)
    ;; Cursor setup clears its own animation latches. The source retains
    ;; secondary wait, old threat and mark phase through round initialization.
    (set-fighter-x! f (+ (bank-u8 bank 'starts (+ #x63ae i))
                         (bitwise-and (random-byte! (fight-state-random state)) 3)))
    (set-fighter-facing! f (bank-u8 bank 'starts (+ (if (>= human-count 2) #x63b4 #x63b1) i)))
    (set-fighter-marker-ticks! f (if (or (< i 2) (positive? (fighter-human f))) 30 0))
    (force-move! state f #x1c))
  (set-fight-state-foreground! state 0)
  (set-fight-round-first-attack! r #xff))

; fight-continues? : fight-state? -> boolean?
;   Reports whether the clock's end grace period remains and every fighter has fewer than six round
;   points.
(define (fight-continues? state)
  (define r (fight-state-round state))
  (and (not (and (zero? (fight-round-time r)) (< (s8 (fight-round-divider r)) 20)))
       (for/and ([f (in-vector (fight-state-fighters state))]) (< (s8 (fighter-points f)) 6))))

; advance-fight-clock! : fight-round? -> void?
;   Counts 50 Hz services and decrements the packed-BCD seconds when the divider expires.
(define (advance-fight-clock! r)
  (define divider (u8 (sub1 (fight-round-divider r))))
  (set-fight-round-divider! r divider)
  (when (and (zero? divider) (positive? (fight-round-time r)))
    (set-fight-round-time! r (bcd-sub1 (fight-round-time r)))
    (set-fight-round-divider! r 50)))

; standing-key : fighter? -> exact-nonnegative-integer?
;   Compare the unsigned round point byte, then the two unsigned BCD bytes.
(define (standing-key f)
  ;; Compare the unsigned round point byte, then the two unsigned BCD bytes.
  (+ (arithmetic-shift (fighter-points f) 16) (fighter-round-score f)))

; rank-fighters : fight-state? -> (listof (integer-in 0 2))
;   Orders fighter slots by their combined round-point and round-score standing key.
(define (rank-fighters state)
  (rank-by-score (lambda (i) (standing-key (fighter-at state i)))))

; result-index : fight-state? (listof (integer-in 0 2)) -> (values (integer-in 0 28) (integer-in 0 7))
;   Encodes top/bottom ties and ranked human flags into the original result-table index.
(define (result-index state standings)
  (define (key i) (standing-key (fighter-at state i)))
  (define first-tie? (= (key (car standings)) (key (cadr standings))))
  (define last-tie? (= (key (cadr standings)) (key (caddr standings))))
  (define ranked-mask
    (for/fold ([mask 0]) ([slot (in-list standings)])
      (+ (* 2 mask) (fighter-human (fighter-at state slot)))))
  (values (+ (if first-tie? 14 0) (if last-tie? 7 0) ranked-mask) ranked-mask))

; hold-round-phase! : fight-state? symbol? exact-nonnegative-integer? (or/c #f byte? local-result?) ->
;     void?
;   Enters a round phase with its delay and message, clears the trousers request and emits a phase
;   trace event.
(define (hold-round-phase! state phase ticks message)
  (define r (fight-state-round state))
  (set-fight-round-phase! r phase)
  (set-fight-round-hold! r ticks)
  (set-fight-round-message! r message)
  (set-fight-round-trousers-request?! r #f)
  (define sink (fight-state-event-sink state))
  (when sink (sink 'round-phase (list phase (fight-round-number r) ticks message))))

; begin-results! : fight-state? -> void?
;   Ranks fighters, selects the local or original result and starts the recovery period before the
;   announcement.
(define (begin-results! state)
  (define bank (fight-state-bank state))
  (define r (fight-state-round state))
  (define standings (rank-fighters state))
  (set-fight-round-standings! r standings)
  (cond
    [(eq? (fight-state-rules state) 'local)
     (define result (resolve-local-result standings (lambda (i) (standing-key (fighter-at
                                                                               state i)))))
     (set-fight-round-outcome! r result)
     (set-fight-round-result-message! r result)]
    [else
     (define-values (index ranked) (result-index state standings))
     (define outcome (bank-u8 bank 'result (+ #x5cd0 index)))
     (set-fight-round-ranked-humans! r ranked)
     (set-fight-round-outcome! r index)
     (set-fight-round-result-message!
      r (if (zero? ranked)
            (bank-u8 bank 'result (+ #x5cec (bitwise-and (random-byte! (fight-state-random
                                                                        state)) 31)))
            (arithmetic-shift outcome -4)))])
  (for ([slot (in-range 2 -1 -1)])
    (define f (fighter-at state slot))
    (set-fighter-held?! f #f)
    (set-fighter-request! f 0)
    (set-fighter-idle! f 0)
    (set-fighter-hit-ticks! f (bitwise-and (fighter-hit-ticks f) #x3f))
    (set-fighter-award-ticks! f (bitwise-and (fighter-award-ticks f) #x3f))
    (when (positive? (fighter-wait-ticks f)) (set-fighter-wait-ticks! f 120)))
  (set-fight-round-suppress-recovery-sound?!
   r (eqv? (fight-sound-state-delayed-id (fight-state-sound state)) 6))
  (hold-round-phase! state 'recover 100 #f))

; idle-participant! : fight-state? -> (or/c #f 'both (integer-in 0 1))
;   Applies the original low-score/no-input elimination rule and reports which human slots were
;   removed.
(define (idle-participant! state)
  (define r (fight-state-round state))
  (and
   (eq? (fight-state-rules state) 'retail)
   (memv (fight-round-result-message r) '(6 9))
   (>= (s8 (fight-round-number r)) 2)
   (let ([f0 (fighter-at state 0)] [f1 (fighter-at state 1)])
     (cond
       [(and (= (fighter-human f0) (fighter-human f1) 1)
             (= (fighter-last-request f0) (fighter-last-request f1) 0))
        (set-fighter-human! f0 0)
        (set-fighter-human! f1 0)
        (set-fight-round-human-count! r 0)
        'both]
       [else
        (for/or ([f (in-list (list f0 f1))])
          (and (positive? (fighter-human f)) (zero? (fighter-last-request f))
               (< (s16 (arithmetic-shift (fighter-total-score f) -8)) #x50)
               (begin (set-fighter-human! f 0) (fighter-slot f))))]))))

; apply-retention! : fight-state? -> (or/c 'fight 'demo 'match-over)
;   Keeps all local multiplayer participants or applies the original campaign's ranked elimination
;   rules.
(define (apply-retention! state)
  (if (eq? (fight-state-rules state) 'local) 'fight (apply-retail-retention! state)))

; apply-retail-retention! : fight-state? -> (or/c 'fight 'demo 'match-over)
;   Applies the result table's human-retention mask and chooses another fight, demo exit or
;   match-over.
(define (apply-retail-retention! state)
  (define r (fight-state-round state))
  (define mask
    (bitwise-and (bank-u8 (fight-state-bank state) 'result (+ #x5cd0 (fight-round-outcome r))) 7))
  (cond
    [(zero? mask) (if (zero? (fight-round-ranked-humans r)) 'demo 'match-over)]
    [else
     (for ([slot (in-list (reverse (fight-round-standings r)))] [shift (in-naturals)])
       (define f (fighter-at state slot))
       (set-fighter-human! f (bitwise-and (fighter-human f) (arithmetic-shift mask (- shift)))))
     (set-fighter-human! (fighter-at state 2) 0)
     (if (for/or ([i (in-range 2)]) (positive? (fighter-human (fighter-at state i))))
         'fight
         'match-over)]))

; prepare-time-award! : fight-state? -> boolean?
;   Converts one remaining BCD second into 100 points for the winner, returning #f when no time
;   remains.
(define (prepare-time-award! state)
  (define r (fight-state-round state))
  (set-fight-state-pending-score! state 1)
  (set-fight-state-score-latch! state 0)
  (cond [(zero? (fight-round-time r)) #f]
        [else
         (set-fight-round-time! r (bcd-sub1 (fight-round-time r)))
         (award-score! state (fighter-at state (car (fight-round-standings r))))
         #t]))
