#lang racket/base

;;; Fight / Original Model Regression Tests

;; Exercises the reconstructed fight rules against original table behavior and observed examples,
;; without a GUI event loop. Fixtures load the packaged fight bank and create seeded sessions with
;; sound playback disabled; tests can place fighter poses, facings and coarse anchors directly.
;;
;; The checks cover control-map selection, held/reversed animation, AI target aliases and random draw
;; order, contact endpoints, BCD carries, score latches, belt thresholds and result rankings.
;; Service-loop cases distinguish 50 Hz time from fighter publication, ensuring a newly scored hit
;; does not expose its reaction too early. Additional replays check sound priority, bonus suspension,
;; trousers activation and independence from batching or extra presentation reads.
;;
;; Run with raco test. RackUnit failures identify the specific original rule or ordering invariant
;; that changed.

(require "../../app/options.rkt" "../../input/scene-actions.rkt")

(require rackunit racket/list racket/set
         "../../audio/protocol.rkt" "../../input/keyboard.rkt"
         "../ai.rkt" "../animation.rkt" "../bank.rkt" "../contact.rkt"
         "../input.rkt" "../../game/number.rkt" "../random.rkt" "../round.rkt" "../score.rkt"
         "../session.rkt" "../sound.rkt" "../state.rkt")

; bank : fight-bank?
;   Original fighter poses and tables shared by the deterministic fight fixtures.
(define bank (load-fight-bank))

; neutral : (vectorof (integer-in 0 31))
;   Active-low neutral control codes for the original two human input slots.
(define neutral #(#x0f #x0f))

; fresh : -> fight-state?
;   Creates a deterministic fight fixture with effects disabled.
(define (fresh) (make-fight-session bank #:effects? #f))

; put-fighter! : fight-state? (integer-in 0 2) byte? byte? (integer-in 0 1) -> fighter?
;   Sets one fixture fighter's pose, coarse X anchor and facing, returning the mutable fighter.
(define (put-fighter! state slot pose x facing)
  (define f (fighter-at state slot))
  (set-fighter-pose! f pose)
  (set-fighter-x! f x)
  (set-fighter-facing! f facing)
  f)

(test-case "Scene routing keeps Space available as fight Fire"
  (check-eq? (initial-scene #f #f #f #f #t) 'fight)
  (check-eq? (scene-key-action 'title #\b #f) 'bonus)
  (check-eq? (scene-key-action 'fight 'escape #f) 'title)
  (check-eq? (scene-key-action 'fight 'f10 #f) 'speed)
  (check-false (scene-key-action 'fight #\space #f))
  (define held (make-hasheq))
  (press-key! held #\space)
  (consume-control-keys! held '(#\space))
  (check-false (shield-key-down? held #\space))
  (check-false (press-key! held #\space))
  (release-key! held #\space)
  (check-true (press-key! held #\space)))

(test-case "T publishes the original trousers animation on idle fighters in rounds 1–4"
  (define s (make-fight-session bank #:humans '(1 1 1) #:rules 'local #:effects? #f))
  (define r (fight-state-round s))
  (define (publish-pose! slot codes)
    (for ([_ (in-range 5)]) (fight-service-step! s codes))
    (for/first ([body (in-list (fight-picture-bodies
                                (fight-display-picture (fight-presented-frame s))))]
                #:when (= (fight-body-slot body) slot))
      (fight-body-pose body)))
  (check-eq? (scene-key-action 'fight #\t #f) 'trousers)
  (check-false (scene-key-action 'fight #\t #t))
  (check-false (scene-key-action 'bonus #\t #f))
  (check-false (scene-key-action 'bonus #\t #f #:campaign? #t))
  (set-fight-round-number! r #x04)
  (for ([f (in-vector (fight-state-fighters s))]) (force-move! s f 0))
  (check-true (fight-request-trousers! s))
  ;; Blue requests a jump while the idle white and red fighters start $20.
  (check-equal? (publish-pose! 0 '#(15 15 14)) 0)
  (check-equal? (fighter-active (fighter-at s 1)) #x20)
  (check-equal? (fighter-active (fighter-at s 2)) 1)
  (check-equal? (for/list ([_ (in-range 15)]) (publish-pose! 0 '#(15 15 15)))
                '(#x32 #x33 #x33 #x33 #x40 #x40 #x40 #x40 #x40 #x40 #x40 #x40 #x40 0 0))
  (check-equal? (fighter-active (fighter-at s 0)) 0)
  (set-fight-round-number! r #x05)
  (check-false (fight-request-trousers! s))
  (check-equal? (publish-pose! 0 '#(15 15 15)) 0))

(test-case "The four input maps and the context fallback"
  ;; U, UF, F, DF, D, DB, B, UB in each facing, before adding fire bit 4.
  (for ([directions '((14 6 7 5 13 9 11 10) (14 10 11 9 13 5 7 6))]
        [facing (in-naturals)])
    (for ([fire '(0 16)])
      (check-equal? (for/list ([code (in-list directions)])
                      (input-move bank (+ code fire) facing #f))
                    (range (add1 (/ fire 2)) (+ 9 (/ fire 2)))))
    (for ([code (in-range 32)])
      (define expected (cond [(= code (+ (list-ref directions 5) 16)) #x06]
                             [(member (bitwise-and code 15) (drop directions 6)) #x14]
                             [else (input-move bank code facing #f)]))
      (check-equal? (input-move bank code facing #t) expected)))
  (check-equal? (fight-controller-code #t #t #t #t #t) #x1f)
  (check-equal? (fight-controller-code #t #f #f #t #f) 6)
  (define s (fresh))
  (define w (put-fighter! s 0 0 60 0))
  (define r (put-fighter! s 1 0 114 1))
  (put-fighter! s 2 0 72 1)
  (set-fighter-threat! r #x40)
  (translate-human-controls! s #(11 15))
  (check-equal? (fighter-request w) 7 "distant facing opponent prevents fallback")
  (set-fighter-facing! r 0)
  (translate-human-controls! s #(11 15))
  (check-equal? (fighter-request w) #x14 "failed facing test permits fighter 2")
  (translate-human-controls! s neutral #:results? #t)
  (check-equal? (list (fighter-request w) (fighter-last-request w)) '(0 20)))

(test-case "Hold applies displacement once, then release advances on the same pass"
  (define s (fresh))
  (define f (put-fighter! s 0 0 64 0))
  (set-fighter-request! f 2)
  (force-move! s f 2)
  (update-animation! s f)
  (check-equal? (list (fighter-cursor f) (fighter-pose f) (fighter-x f) (fighter-flags f))
                '(8 15 70 69))
  (update-animation! s f)
  (check-equal? (list (fighter-cursor f) (fighter-pose f) (fighter-x f) (fighter-hold f))
                '(9 20 69 1))
  (for ([_ (in-range 125)]) (update-animation! s f))
  (check-equal? (list (fighter-cursor f) (fighter-next f) (fighter-x f) (fighter-hold f))
                '(9 9 69 120))
  (set-fighter-request! f 0)
  (update-animation! s f)
  (check-equal? (list (fighter-cursor f) (fighter-pose f) (fighter-x f) (fighter-hold f)
                      (fighter-held? f))
                '(10 15 70 0 #f)))

(test-case "R66 reversal examples keep the earlier turn and reapply edge constraints"
  (for ([start '((13 134 1) (16 154 0))]
        [trace '(((64 58 1 134) (65 33 0 154) (64 58 0 151))
                 ((88 65 0 154) (89 66 0 146) (88 65 0 154)))])
    (define s (fresh))
    (define f (put-fighter! s 0 0 (cadr start) (caddr start)))
    (define move (car start))
    (force-move! s f move)
    (set-fighter-request! f move)
    (for ([expected (in-list trace)] [i (in-naturals)])
      (when (= i 2) (set-fighter-request! f 0))
      (update-animation! s f)
      (check-equal? (list (fighter-cursor f) (fighter-pose f) (fighter-facing f)
                          (fighter-x f))
                    expected)))
  (check-equal? (displaced-x 0 2 20 1 1) 16))

(test-case "AI uses signed point ranking, one fallback, and original response aliases"
  (define draws 0)
  (define (supply) (set! draws (add1 draws)) 1)
  (define s (make-fight-session bank #:humans '(1 1 0) #:random-source supply
                                #:effects? #f))
  (define r (fight-state-round s))
  (define f (put-fighter! s 2 0 45 0))
  (define other (put-fighter! s 0 0 65 0))
  (set-fighter-points! (fighter-at s 1) #xff)
  (check-equal? (select-opponent s 2) 0)
  (set-fighter-hit! other 1)
  (check-equal? (select-opponent s 2) 1)
  (set-fighter-hit! other 0)
  (set-fighter-active! other #x28)
  (set-fighter-threat! other #x40)
  (set-fighter-active! f 0)
  (set-fight-round-response! r #x80)
  (set! draws 0)
  ;; Folded geometry zero, class $1A, choice 1 reads the $B0 opcode byte.
  (check-equal? (choose-ai-move s f) #xb0)
  (check-equal? draws 1)
  (update-ai! s f)
  (check-equal? (fighter-active f) #xb0)
  ;; Its reversed interval reselects idle at the first frame load.
  (update-animation! s f)
  ;; The aliased ID seeded the signed idle counter, so this draw starts $20.
  (check-equal? (fighter-active f) #x20)
  (set-fighter-threat! other 0)
  (set-fight-round-initiative! r #x80)
  (set! draws 0)
  (check-false (choose-ai-move s f))
  (check-equal? draws 0))

(test-case "Solo target views overlap and bounded choice reuses the rejected draw"
  (for ([side '(0 1)]
        [controls '((1 0 0) (0 1 0))]
        [target-tables '(((0 0 0) (2 2 1)) ((1 1 1) (2 2 0)))]
        [remap-tables  '(((2 2 1) (0 0 0)) ((2 2 0) (1 1 1)))])
    (define s (make-fight-session bank #:humans controls #:effects? #f))
    (for ([bias '(0 6)] [targets (in-list target-tables)] [remaps (in-list remap-tables)])
      (set-fight-round-target-bias! (fight-state-round s) bias)
      (for ([slot (in-range 3)] [target (in-list targets)] [fallback (in-list remaps)])
        (check-equal? (select-opponent s slot) target)
        (set-fighter-hit! (fighter-at s target) 1)
        (check-equal? (select-opponent s slot) fallback)
        (set-fighter-hit! (fighter-at s target) 0))))
  (define supply '(31 19))
  (define rng (make-fight-random 0 (lambda () (begin0 (car supply) (set! supply
                                                                         (cdr supply))))))
  (check-equal? (bounded-choice! rng 6) 3)
  (check-equal? supply '()))

(test-case "Original observed one-point hit commits score and a later reaction"
  ;; R34 fighting-runtime.json, white $15 vs red $20.
  (define s (fresh))
  (define w (put-fighter! s 0 #x15 55 0))
  (define t (put-fighter! s 1 #x20 74 0))
  (put-fighter! s 2 0 125 1)
  (define h (resolve-contact s w t 4))
  (check-equal? (list (fight-contact-geometry h) (fight-contact-shape h)
                      (fight-contact-lane h) (fight-contact-delta h)
                      (fight-contact-class h))
                '(0 23 2 2 1))
  (check-equal? (fight-contact-shape (resolve-contact s (put-fighter! s 0 #x12 54
                                                                      0) t 2)) 35)
  (put-fighter! s 0 #x15 55 0)
  (set-fighter-hold! w 1)
  (check-contacts! s)
  (check-equal? (list (fighter-points w) (fighter-round-score w) (fighter-total-score w))
                '(1 2 #x200))
  (check-equal? (list (fighter-hit t) (fighter-award-x t) (fighter-award-y t)
                      (fighter-wait-ticks t) (fighter-pose t))
                '(1 86 125 255 #x20))
  (update-animation! s t)
  (check-not-equal? (fighter-pose t) #x20))

(test-case "Original observed two-point hits include equality and seven stored pips"
  ;; R35 special-contact-runtime.json. First witness is white vs blue.
  (define s (fresh))
  (define w (put-fighter! s 0 #x15 79 0))
  (define t (put-fighter! s 2 0 72 1))
  (put-fighter! s 1 0 130 1)
  (define h (resolve-contact s w t 4))
  (check-equal? (list (fight-contact-geometry h) (fight-contact-lane h)
                      (fight-contact-delta h) (fight-contact-class h))
                '(1 2 0 2))
  (set-fighter-points! w 3)
  (set-fighter-round-score! w 6)
  (set-fighter-total-score! w #x600)
  (check-contacts! s)
  (check-equal? (list (fighter-points w) (fighter-round-score w) (fighter-total-score w))
                '(5 #x10 #x1000))
  ;; Second witness is red vs blue. Red is already on five points.
  (define s2 (fresh))
  (put-fighter! s2 0 0 130 0)
  (define r (put-fighter! s2 1 #x14 34 1))
  (define b (put-fighter! s2 2 0 39 0))
  (set-fighter-points! r 5)
  (set-fighter-round-score! r #x18)
  (set-fighter-total-score! r #x1800)
  (define h2 (resolve-contact s2 r b 3))
  (check-equal? (list (fight-contact-geometry h2) (fight-contact-delta h2)
                      (fight-contact-width h2) (fight-contact-award h2))
                '(6 1 5 2))
  (check-contacts! s2)
  (check-equal? (list (fighter-points r) (fighter-round-score r) (fighter-total-score r))
                '(7 #x26 #x2600))
  (check-false (fight-continues? s2)))

(test-case "Exact reach endpoint and directed mutual contact use snapshotted holds"
  (define s (fresh))
  (define w (put-fighter! s 0 #x0e 0 0))
  (define t (put-fighter! s 1 0 0 1))
  (check-equal? (fight-contact-delta (resolve-contact s w t 0)) 7)
  (set-fighter-x! w 1)
  (check-false (resolve-contact s w t 0))
  (for ([hold '(0 2)] [expected '(((2 1) (1 2)) ((2 1)))])
    (define state (fresh))
    (define hits '())
    (set-fight-state-event-sink!
     state (lambda (_ hit) (set! hits (cons (list (fight-contact-attacker hit)
                                                  (fight-contact-target hit)) hits))))
    (put-fighter! state 0 #x58 150 0)
    (define r (put-fighter! state 1 #x14 60 0))
    (put-fighter! state 2 #x44 70 0)
    (set-fighter-hold! r hold)
    (check-contacts! state)
    (check-equal? (reverse hits) expected)
    (check-equal? (fighter-hold r) 0)))

(test-case "Independent BCD carries, award latch and belt threshold equality"
  (define s (fresh))
  (define f (fighter-at s 0))
  (set-fighter-round-score! f #x0099)
  (set-fighter-total-score! f #x999987)
  (set-fight-state-pending-score! s 1)
  (award-score! s f)
  (award-score! s f)
  (check-equal? (list (fighter-round-score f) (fighter-total-score f)) '(#x0100 #x000087))
  (check-equal? (map (lambda (score) (belt-rank bank score)) '(#x005999 #x006000 #x800000))
                '(0 1 0)))

(test-case "All regular standings orderings and packed-BCD time awards"
  (define reachable
    (for*/set ([flags (in-list '((0 0 0) (1 0 0) (0 1 0) (1 1 0)))]
               [points (in-list '((0 0 0) (0 0 1) (0 1 0) (0 1 1) (0 1 2) (0 2 1)
                                          (1 0 0) (1 0 1) (1 0 2) (1 1 0) (1 2 0)
                                          (2 0 1) (2 1 0)))])
      (define s (make-fight-session bank #:humans flags #:effects? #f))
      (for ([f (in-vector (fight-state-fighters s))] [p (in-list points)])
        (set-fighter-points! f p))
      (define-values (index ranked) (result-index s (rank-fighters s)))
      index))
  (check-equal? reachable (set 0 1 2 3 4 5 6 7 8 9 10 11 13 14 15 16 18 19 20 21 23 25 27))
  (define s (fresh))
  (define r (fight-state-round s))
  (set-fight-round-time! r #x12)
  (set-fighter-points! (fighter-at s 2) 6)
  (begin-results! s)
  (check-equal? (fight-round-standings r) '(2 0 1))
  (for ([_ (in-range 12)]) (check-true (prepare-time-award! s)))
  (check-false (prepare-time-award! s))
  (check-equal? (list (fight-state-score-latch s) (fight-state-pending-score s)
                      (fighter-total-score (fighter-at s 2)))
                '(0 1 #x1200)))

(test-case "Inactivity uses the saved requests and signed BCD prefixes"
  (define s (make-fight-session bank #:humans '(1 1 0) #:effects? #f))
  (define r (fight-state-round s))
  (set-fight-round-number! r #x80)
  (set-fight-round-result-message! r 9)
  (check-false (idle-participant! s))
  (set-fight-round-number! r #x02)
  (set-fighter-last-request! (fighter-at s 1) 3)
  (set-fighter-total-score! (fighter-at s 0) #x800000)
  (check-equal? (idle-participant! s) 0)
  (check-equal? (fight-round-human-count r) 2)
  (check-equal? (map (lambda (i) (fighter-human (fighter-at s i))) '(0 1 2)) '(0 1 0)))

(test-case "50 Hz service has five independent fight wait thresholds"
  (for ([threshold '(2 4 5 6 7)] [speed (in-naturals)])
    (define s (make-fight-session bank #:speed speed #:effects? #f))
    (for ([_ (in-range (sub1 threshold))]) (fight-service-step! s neutral))
    (check-equal? (fight-state-frame-counter s) 1)
    (fight-service-step! s neutral)
    (check-equal? (fight-state-frame-counter s) 2))
  (define s (fresh))
  (for ([_ (in-range 4)]) (fight-service-step! s neutral))
  (fight-set-speed! s 0)
  (fight-service-step! s neutral)
  (check-equal? (fight-state-frame-counter s) 2)
  (define r (make-round))
  (for ([_ (in-range 1505)]) (advance-fight-clock! r))
  (check-equal? (list (fight-round-time r) (fight-round-divider r)) '(0 20))
  (advance-fight-clock! r)
  (check-equal? (fight-round-divider r) 19)
  (define f (fighter-at s 0))
  (set-fighter-hit-ticks! f 1)
  (set-fighter-wait-ticks! f 1)
  (fight-service-step! s neutral)
  (check-equal? (list (fighter-hit-ticks f) (fighter-wait-ticks f)) '(0 1))
  (fight-service-step! s neutral)
  (check-equal? (fighter-wait-ticks f) 0))

(test-case "The HUD clock first shows the VBlank timer change at publication"
  (define s (fresh))
  (define r (fight-state-round s))
  (for ([f (in-vector (fight-state-fighters s))])
    (force-move! s f 0)
    (set-fighter-recovery?! f #t)
    (set-fighter-hit-ticks! f 50))
  (set-fight-round-divider! r 1)
  (fight-service-step! s neutral)
  (check-equal? (fight-round-time r) #x29)
  (check-equal? (fight-hud-time (fight-display-hud (fight-presented-frame s))) #x30)
  (for ([_ (in-range 4)]) (fight-service-step! s neutral))
  (check-equal? (fight-hud-time (fight-display-hud (fight-presented-frame s))) #x29))

(test-case "Published bodies cannot reveal a hit reaction during its scoring pass"
  (define s (fresh))
  (define a (put-fighter! s 0 #x15 55 0))
  (put-fighter! s 1 #x20 74 0)
  (put-fighter! s 2 0 125 1)
  (define old (fight-state-presented s))
  (define bodies
    (for/list ([body (in-list (fight-picture-bodies old))])
      (define f (fighter-at s (fight-body-slot body)))
      (struct-copy fight-body body [pose (fighter-pose f)] [x (fighter-x f)]
        [facing (fighter-facing f)])))
  (set-fight-state-prepared! s (struct-copy fight-picture old [bodies bodies]))
  (set-fight-state-wait-count! s 4)
  (define events '())
  (fight-service-step! s neutral #:trace (lambda (kind _) (set! events (cons kind
                                                                             events))))
  (check-equal? (reverse events) '(publication contact))
  (define frame (fight-presented-frame s))
  (check-equal? (fight-hud-points (fight-display-hud frame)) '(1 0 0))
  (check-equal? (fight-body-pose (findf (lambda (b) (= (fight-body-slot b) 1))
                                        (fight-picture-bodies
                                         (fight-display-picture frame))))
                #x20)
  (for ([_ (in-range 5)]) (fight-service-step! s neutral))
  (check-not-equal? (fight-body-pose (findf (lambda (b) (= (fight-body-slot b) 1))
                                            (fight-picture-bodies
                                             (fight-state-presented s))))
                    #x20))

(test-case "Foreground effects take priority and delayed IDs survive consumption"
  (define s (make-fight-session bank #:random-source (lambda () 255)))
  (check-equal? (effect-intent-id (fight-promote-sound! s)) #x0f)
  (define blue (put-fighter! s 2 #x10 120 0))
  (set-fighter-hit-this-pass?! blue #t)
  (define white (put-fighter! s 0 #x27 60 0))
  (set-fighter-hit! white 1)
  (dispatch-pose-sounds! s)
  (fight-sound-request! s 'service 8 'fixture)
  (define intent (fight-promote-sound! s))
  (check-equal? (list (effect-intent-id intent) (effect-intent-period intent)
                      (effect-intent-volume intent))
                '(14 392 64))
  (dispatch-pose-sounds! s)
  (check-equal? (effect-intent-id (fight-promote-sound! s)) 8)
  (for ([_ (in-range 3)]) (fight-delay-step! s))
  (check-equal? (effect-intent-id (fight-promote-sound! s)) 1)
  (check-false (fight-promote-sound! s))
  (set-fight-sound-state-enabled?! (fight-state-sound s) #f)
  (set-fighter-pose! white #x2b)
  (dispatch-pose-sounds! s)
  (check-equal? (vector-ref (fight-sound-state-previous-poses (fight-state-sound
                                                               s)) 0) #x27))

(test-case "Seeded sessions suspend once at a bonus boundary and can finish after resuming"
  (define s (fresh))
  (define r (fight-state-round s))
  (define transition #f)
  (define (run-until pred)
    (let loop ([limit 2200])
      (cond [(pred) #t]
            [(zero? limit) #f]
            [else
             (define step (fight-service-step! s neutral))
             (when (fight-step-scene-request step)
               (set! transition (fight-step-scene-request step)))
             (loop (sub1 limit))])))
  (for ([round '(2 3)])
    (set-fighter-points! (fighter-at s 0) 6)
    (set-fighter-last-request! (fighter-at s 0) 3)
    (check-true (run-until (lambda () (= (fight-round-number r) round))))
    (check-equal? (fighter-points (fighter-at s 0)) 0))
  (check-eq? (fight-round-destination r) 'ball)
  (check-true (fight-round-next-bonus-bomb? r))
  (check-equal? (fighter-total-score (fighter-at s 0)) #x6000)
  (check-eq? (fight-round-phase r) 'await-bonus)
  (define pending (fight-bonus-pending s))
  (check-eq? pending transition)
  (check-equal? pending
                (fight-bonus-handoff (fight-bonus-handoff-token pending)
                                     'ball '(0) '(#x6000 0 0) 3 1 0 'bomb #f))
  (define before (fight-session-diagnostics s))
  (check-equal? (fight-service-step! s neutral) (fight-step #f #f))
  (check-equal? (fight-session-diagnostics s) before)
  (check-true (fight-resume-after-bonus! s (fight-bonus-handoff-token pending)))
  (check-false (fight-resume-after-bonus! s (fight-bonus-handoff-token pending)))
  (check-equal? (fight-round-number r) 4)
  (set-fighter-points! (fighter-at s 1) 6)
  (set-fighter-points! (fighter-at s 2) 1)
  (check-true (run-until (lambda () (eq? (fight-round-phase r) 'finished))))
  (fight-reset! s)
  (check-equal? (fight-session-diagnostics s) (fight-session-diagnostics (fresh))))

(test-case "Different batches and intermediate presentation reads give the same game"
  (define a (make-fight-session bank))
  (define b (make-fight-session bank))
  (define (code i) (vector (vector-ref '#(7 7 6 21 13 9 27 15) (modulo (quotient i
                                                                                 22) 8)) 15))
  (for ([i (in-range 500)]) (fight-service-step! a (code i)))
  (for ([start (in-range 0 500 5)])
    (for ([i (in-range start (+ start 5))]) (fight-service-step! b (code i)))
    (fight-presented-frame b)
    (fight-presented-frame b))
  (check-equal? (fight-session-diagnostics a) (fight-session-diagnostics b))
  (check-equal? (fight-presented-frame a) (fight-presented-frame b)))

(test-case "Bounded three-AI matches use the packaged alias windows"
  (define publications 0)
  (define contacts 0)
  (for ([seed (in-range 32)])
    (define s (make-fight-session bank #:seed seed #:humans '(0 0 0) #:speed
                                  (modulo seed 5)))
    (define finish
      (for/or ([_ (in-range 2200)])
        (fight-step-scene-request
         (fight-service-step!
          s neutral #:trace (lambda (kind data)
                              (case kind
                                [(publication)
                                 (set! publications (add1 publications))
                                 (for ([b (in-list (fight-picture-bodies
                                                    (fight-state-presented s)))])
                                   (bank-pose bank (fight-body-pose b)))]
                                [(contact) (set! contacts (add1 contacts))]))))))
    (check-true (fight-demo-finished? finish))
    (check-eq? (fight-round-phase (fight-state-round s)) 'demo-finished)
    (check-false (fight-step-scene-request (fight-service-step! s neutral))))
  (check-true (> publications 3000))
  (check-true (> contacts 100)))
