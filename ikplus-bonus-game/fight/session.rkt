#lang racket/base

;;; Fight / Service Loop and Published Frames

;; Coordinates AI, human moves, animation, contact, scoring, results and animated pause for one fight
;; session. It separates 50 Hz service work from the slower, speed-dependent publication of fighter
;; pictures, preserving the original order in which hits and reactions become visible.
;;
;; The mutable fight-state holds three fighters, round/sound state, clocks and prepared/presented
;; pictures. Input is a normalized per-slot vector of five-bit controls: directions are active-low
;; and Fire is active-high. Renderers receive immutable fight-display records instead of live
;; fighters. A fight-step returns the service's sound intent and optional scene transition. Bonus
;; handoffs carry a unique token and per-player award sequence numbers so obsolete or duplicate
;; awards cannot change scores.
;;
;; make-fight-session and fight-reset! establish deterministic initial state. fight-service-step!
;; advances timers/scenery, prepares animation, publishes at the selected speed threshold, then
;; resolves contacts and phase changes. fight-presented-frame exposes the visible result without
;; advancing it. Pause, speed, sound, belt and trousers commands modify session requests. The
;; fight-bonus-* and fight-resume-after-bonus! operations suspend and resume progression around
;; validated bonus awards; diagnostic and presentation-copy functions support inspection without
;; changing the live fight.

(require racket/vector "ai.rkt" "animation.rkt" "bank.rkt" "contact.rkt" "input.rkt"
         "../game/number.rkt" "pause.rkt"
         "messages.rkt" "random.rkt" "round.rkt" "rules.rkt" "score.rkt" "sound.rkt" "state.rkt"
         "../game/players.rkt" "../game/service-context.rkt")

(provide make-fight-session fight-reset! fight-service-step! fight-presented-frame fight-set-sound!
         fight-request-pause! fight-cancel-pause-request! fight-pause-active?
         fight-request-trousers!
         fight-pause-effects? fight-pause-diagnostics fight-toggle-pause-effects!
         fight-session-diagnostics fight-last-contact fight-speed fight-set-speed!
         fight-report-belt!
         fight-bonus-pending fight-accept-bonus-award! fight-resume-after-bonus! fight-cancel-bonus!
         copy-fight-presentation refresh-fight-picture! tick-fight-feedback! tick-fight-markers!
         (struct-out fight-step) (struct-out fight-bonus-handoff) (struct-out fight-match-over)
         (struct-out fight-demo-finished))

(struct fight-bonus-handoff
  (token kind human-slots scores round difficulty bonus-counter next-bonus-kind sound-enabled?)
  #:transparent)
;; token : symbol?
;;   Unique identity used to reject awards or resume requests from an obsolete bonus.
;; kind : symbol?
;;   Scheduled bonus scene, ball or bomb.
;; human-slots : (listof exact-nonnegative-integer?)
;;   Participating human fighter slots in bonus-turn order.
;; scores : (listof exact-nonnegative-integer?)
;;   Packed-BCD cumulative scores for all three fighter slots at handoff.
;; round : exact-nonnegative-integer?
;;   Packed-BCD campaign level assigned to this bonus.
;; difficulty : exact-nonnegative-integer?
;;   Current campaign difficulty used to configure bonus behavior.
;; bonus-counter : exact-nonnegative-integer?
;;   Round-scheduling counter preserved across the bonus handoff.
;; next-bonus-kind : symbol?
;;   Ball or bomb selection already scheduled for the following bonus.
;; sound-enabled? : boolean?
;;   Whether effects were enabled when leaving the fight scene.
(struct bonus-gate (handoff sequences) #:transparent)
;; handoff : fight-bonus-handoff?
;;   Active bonus handoff whose token authorizes incoming score awards and resumption.
;; sequences : (vectorof exact-nonnegative-integer?)
;;   Last accepted award sequence number for each fighter slot, preventing duplicate or skipped
;;   awards.
(struct fight-match-over (slot total) #:transparent)
;; slot : exact-nonnegative-integer?
;;   Sole human fighter slot whose finished campaign may qualify for the Top 50.
;; total : exact-nonnegative-integer?
;;   Final packed-BCD cumulative score submitted for high-score qualification.
(struct fight-demo-finished () #:transparent)
;; Marker emitted when the computer demonstration finishes; it carries no fields.

; fight-bonus-pending : fight-state? -> (or/c #f fight-bonus-handoff?)
;   Returns the active bonus handoff, or #f when no bonus is awaiting completion.
(define (fight-bonus-pending state)
  (define gate (fight-state-bonus-gate state))
  (and gate (bonus-gate-handoff gate)))

; open-bonus! : fight-state? (or/c 'ball 'bomb) -> void?
;   Captures the bonus participants and campaign state, clears pending fight presentation/sounds and
;   requests the bonus scene.
(define (open-bonus! state kind)
  (define r (fight-state-round state))
  (define enabled? (fight-sound-state-enabled? (fight-state-sound state)))
  (define order (if (eq? (fight-state-rules state) 'local) '(0 1 2) '(1 0)))
  (define handoff
    (fight-bonus-handoff
     (gensym 'bonus) kind
     (for/list ([slot (in-list order)] #:when (positive? (fighter-human (fighter-at state
                                                                                    slot)))) slot)
     (for/list ([f (in-vector (fight-state-fighters state))]) (fighter-total-score f))
     (fight-round-number r) (fight-round-difficulty r) (fight-round-bonus-counter r)
     (if (fight-round-next-bonus-bomb? r) 'bomb 'ball) enabled?))
  (set-fight-state-prepared! state #f)
  (set-fight-state-sound! state (make-fight-sound enabled?))
  (set-fight-state-bonus-gate! state (bonus-gate handoff (make-vector 3 0)))
  (set-fight-state-scene-request! state handoff))

; active-bonus? : fight-state? symbol? -> boolean?
;   Tests whether a token identifies the currently active bonus handoff.
(define (active-bonus? state token)
  (define pending (fight-bonus-pending state))
  (and pending (eq? token (fight-bonus-handoff-token pending))))

; fight-cancel-bonus! : fight-state? -> void?
;   Invalidates the active bonus handoff and clears any pending scene request.
(define (fight-cancel-bonus! state)
  (set-fight-state-bonus-gate! state #f)
  (set-fight-state-scene-request! state #f))

; fight-accept-bonus-award! : fight-state? symbol? (integer-in 0 2) exact-positive-integer? (or/c #x01
;     #x50) -> boolean?
;   Applies the next valid award for an active bonus participant, ignores duplicates and rejects
;   sequence gaps.
(define (fight-accept-bonus-award! state token slot sequence hundreds)
  (and (active-bonus? state token)
       (let* ([gate (fight-state-bonus-gate state)]
              [sequences (bonus-gate-sequences gate)])
         (unless (and (memv slot (fight-bonus-handoff-human-slots (bonus-gate-handoff gate)))
                      (exact-positive-integer? sequence) (memv hundreds '(#x01 #x50)))
           (raise-arguments-error 'fight-accept-bonus-award! "invalid bonus award"
                                  "slot" slot "sequence" sequence "hundreds (BCD)" hundreds))
         (define previous (vector-ref sequences slot))
         (cond [(<= sequence previous) #f]
               [(not (= sequence (add1 previous)))
                (error 'fight-accept-bonus-award! "slot ~a: expected award ~a, received ~a"
                       slot (add1 previous) sequence)]
               [else
                (set-fight-state-score-latch! state 0)
                (set-fight-state-pending-score! state hundreds)
                (award-score! state (fighter-at state slot))
                (set-fight-state-pending-score! state 0)
                (set-fight-state-score-latch! state 0)
                (vector-set! sequences slot sequence)
                (publish-belts! state)
                #t]))))

; fight-resume-after-bonus! : fight-state? symbol? -> boolean?
;   Validates the handoff token, advances to the next ordinary round and publishes its initial fighter
;   frame and belts.
(define (fight-resume-after-bonus! state token)
  (and (active-bonus? state token)
       (begin
         (fight-cancel-bonus! state)
         (unless (eq? (advance-round! state) 'fight)
           (error 'fight-resume-after-bonus! "bonus did not lead to an ordinary fight"))
         (set-fight-state-wait-count! state 0)
         (set-fight-state-prepared! state #f)
         (publish-belts! state)
         (set-fight-state-presented! state (make-picture! state))
         #t)))

; make-fight-session : fight-bank? [#:seed (integer-in 0 #xffffffff)] [#:humans (or/c (listof
;     (integer-in 0 1)) (vectorof (integer-in 0 1)))] [#:rules (or/c 'retail 'local)] [#:speed
;     (integer-in 0 4)] [#:random-source (or/c #f (-> (integer-in 0 #xffff)))] [#:effects? boolean?]
;     [#:restart-effect? boolean?] -> fight-state?
;   Creates and resets a deterministic fight session with the requested roster, rules, speed and
;   effect settings.
(define (make-fight-session bank #:seed [seed #x1988] #:humans [humans '(1 0 0)]
                            #:rules [rules 'retail] #:speed [speed 2]
                            #:random-source [supply #f] #:effects? [effects? #t]
                            #:restart-effect? [restart-effect? #t])
  (unless (memv speed '(0 1 2 3 4))
    (raise-argument-error 'make-fight-session "fight speed from 0 to 4" speed))
  (define state
    (fight-state bank (make-fight-random seed supply) (normalize-roster humans rules) rules
                 speed #f #f
                 (make-fight-sound effects?) 0 0 0 0 0 0 #f #f
                 0 0 0 #f #f (make-speaker) #f #f #f #f #f 0 #f))
  (fight-reset! state #:restart-effect? restart-effect?)
  state)

; fight-speed : (-> fight-state? (integer-in 0 4))
;   Public accessor for the selected fight speed, an index from 0 through 4.
(define fight-speed fight-state-speed)

; fight-last-contact : (-> fight-state? (or/c #f fight-contact?))
;   Public accessor for the most recently resolved hit, or #f before a contact occurs.
(define fight-last-contact fight-state-last-contact)

; fight-pause-active? : fight-state? -> boolean?
;   Reports whether the animated pause choreography currently owns the fighter display.
(define (fight-pause-active? state) (and (fight-state-pause state) #t))

; fight-request-pause! : fight-state? -> boolean?
;   Queues pause entry or exit for a publication boundary when the phase and cooldown permit it.
(define (fight-request-pause! state)
  (cond [(or (positive? (fight-state-pause-cooldown state))
             (fight-state-pause-request state)) #f]
        [(fight-pause-active? state)
         (set-fight-state-pause-request! state 'exit)
         #t]
        [(eq? (fight-round-phase (fight-state-round state)) 'fight)
         (set-fight-state-pause-request! state 'enter)
         #t]
        [else #f]))

; fight-toggle-pause-effects! : fight-state? -> void?
;   Toggles sound effects for the active pause choreography.
(define (fight-toggle-pause-effects! state) (toggle-pause-effects! state))

; fight-cancel-pause-request! : fight-state? -> (or/c #f 'enter 'exit)
;   Removes and returns a queued pause transition, if one exists.
(define (fight-cancel-pause-request! state)
  (define pending (fight-state-pause-request state))
  (set-fight-state-pause-request! state #f)
  pending)

; fight-pause-effects? : fight-state? -> boolean?
;   Reports whether the active pause choreography may emit sound effects.
(define (fight-pause-effects? state)
  (and (fight-state-pause state) (pause-display-effects? (fight-state-pause state))))

; fight-pause-diagnostics : fight-state? -> (list/c (or/c 'animated 'running)
;     exact-nonnegative-integer? (or/c #f 'enter 'exit) (or/c #f (listof byte?)) boolean?)
;   Collects pause mode, debounce cooldown, pending transition, choreography cursors and effect enable
;   state.
(define (fight-pause-diagnostics state)
  (list (if (fight-state-pause state) 'animated 'running)
        (fight-state-pause-cooldown state)
        (fight-state-pause-request state)
        (and (fight-state-pause state)
             (vector->list (pause-display-cursors (fight-state-pause state))))
        (fight-pause-effects? state)))

; fight-set-sound! : fight-state? boolean? -> void?
;   Changes effect enable state by replacing sound queues and pose tracking with a fresh sound state.
(define (fight-set-sound! state enabled?)
  (set-fight-state-sound! state (make-fight-sound enabled?)))

; fight-set-speed! : fight-state? (integer-in 0 4) -> void?
;   Validates and sets the speed-table index from 0 through 4.
(define (fight-set-speed! state speed)
  (unless (memv speed '(0 1 2 3 4))
    (raise-argument-error 'fight-set-speed! "fight speed from 0 to 4" speed))
  (set-fight-state-speed! state speed))

; update-pending-belts! : fight-state? -> void?
;   Recomputes score-derived fighter belt colors for the next palette publication.
(define (update-pending-belts! state)
  (define b (fight-state-bank state))
  (define colors
    (for/list ([f (in-vector (fight-state-fighters state))]
               #:when (or (< (fighter-slot f) 2) (positive? (fighter-human f))))
      (belt-color b f)))
  (unless (equal? colors (fight-state-pending-belts state))
    (set-fight-state-pending-belts! state colors)))

; publish-belts! : fight-state? -> void?
;   Recomputes belt colors and makes them immediately available to the presented HUD/palette.
(define (publish-belts! state)
  (update-pending-belts! state)
  (set-fight-state-belts! state (fight-state-pending-belts state)))

; fight-reset! : fight-state? [#:restart-effect? boolean?] -> void?
;   Restores the initial roster, random source, clocks and first round, optionally queuing the restart
;   effect.
(define (fight-reset! state #:restart-effect? [restart-effect? #t])
  (define sounds? (fight-sound-state-enabled? (fight-state-sound state)))
  (random-reset! (fight-state-random state))
  (set-fight-state-fighters!
   state (for/vector ([human (in-vector (fight-state-initial-humans state))] [slot (in-naturals)])
           (make-fighter slot human)))
  (set-fight-state-round! state (make-round))
  (set-fight-state-sound! state (make-fight-sound sounds?))
  (set-fight-state-tick! state 0)
  (set-fight-state-master! state 0)
  (set-fight-state-active-service-count! state 0)
  (set-fight-state-frame-counter! state 1)
  (set-fight-state-wait-count! state 0)
  (set-fight-state-prepared! state #f)
  (set-fight-state-speaker! state (make-speaker))
  (set-fight-state-pause! state #f)
  (set-fight-state-pause-cooldown! state 0)
  (set-fight-state-pause-request! state #f)
  (fight-cancel-bonus! state)
  (set-fight-state-last-contact! state #f)
  (advance-round! state)
  (publish-belts! state)
  (set-fight-state-presented! state (make-picture! state))
  (when restart-effect? (fight-sound-request! state 'foreground #x0f 'restart)))

; fight-report-belt! : fight-state? -> void?
;   Shows the appropriate original or three-player belt message for 150 service ticks during a fight.
(define (fight-report-belt! state)
  (define r (fight-state-round state))
  (when (eq? (fight-round-phase r) 'fight)
    (set-fight-round-aux-id! r
                             (case (fight-round-human-count r)
                               [(0) 0] [(2) 3] [(3) 'local-belts]
                               [else (if (positive? (fighter-human (fighter-at state 0))) 1 2)]))
    (set-fight-round-aux-ticks! r 150)))

; fight-request-trousers! : fight-state? -> boolean?
;   Latches the trousers gag during an unpaused fight before level five, returning whether the request
;   was accepted.
(define (fight-request-trousers! state)
  (define r (fight-state-round state))
  (and (eq? (fight-round-phase r) 'fight)
       (not (fight-pause-active? state))
       (< (fight-round-number r) #x05)
       (begin (set-fight-round-trousers-request?! r #t) #t)))

; make-picture! : fight-state? -> fight-picture?
;   Captures ordered fighter drawings, hit markers, messages and round/time values for a foreground
;   publication.
(define (make-picture! state)
  (define r (fight-state-round state))
  (define priority (fight-state-foreground state))
  (define bodies
    (for/list ([slot (in-list (list 2 (bitwise-xor priority 1) priority))])
      (define f (fighter-at state slot))
      (define pose (fighter-pose f))
      (when (and (<= #x24 pose #x2f) (positive? (fighter-hit-ticks f)))
        (set-fighter-mark-phase! f (modulo (add1 (fighter-mark-phase f)) 5)))
      (fight-body slot (fighter-x f) (fighter-facing f) pose
                  (fighter-hit-ticks f) (fighter-mark-phase f)
                  (fighter-award-ticks f) (fighter-award-id f)
                  (fighter-award-slot f) (fighter-award-x f) (fighter-award-y f)
                  (fighter-burst? f) (fighter-burst-x f))))
  (define id (fight-round-message r))
  (define aux-ticks (fight-round-aux-ticks r))
  (fight-picture (fight-state-frame-counter state) bodies id (fight-round-message-number r)
                 (fight-round-standings r)
                 (prepare-speaker-view! (fight-state-speaker state) (fight-state-bank state)
                                        (fight-state-random state) bodies (and (number? id) id)
                                        (fight-state-frame-counter state)
                                        (fight-state-wait-count state))
                 (and (> aux-ticks (if (eq? (fight-round-phase r) 'fight) 20 0))
                      (fight-round-aux-id r))
                 (fight-round-number r) (fight-round-time r)))

; copy-fight-presentation : fight-state? -> fight-state?
;   Copies mutable fighter, round, random and pause state for isolated presentation work, with sounds
;   and external events disabled.
(define (copy-fight-presentation state)
  (struct-copy fight-state state
    [random (make-fight-random (random-state (fight-state-random state)))]
    [fighters (for/vector ([f (in-vector (fight-state-fighters state))])
                (struct-copy fighter f))]
    [round (struct-copy fight-round (fight-state-round state))]
    [sound (make-fight-sound #f)]
    [pause (and (fight-state-pause state)
                (struct-copy pause-display (fight-state-pause state)
                  [saved (vector-copy (pause-display-saved
                                       (fight-state-pause state)))]
                  [cursors (vector-copy (pause-display-cursors
                                         (fight-state-pause state)))]) )]
    [speaker (make-speaker)]
    [prepared #f] [event-sink #f] [scene-request #f] [bonus-gate #f]))

; refresh-fight-picture! : fight-state? -> void?
;   Immediately replaces the presented picture with a snapshot of current fighter and message state.
(define (refresh-fight-picture! state)
  (set-fight-state-presented! state (make-picture! state)))

; fight-presented-frame : fight-state? -> fight-display?
;   Combines the published foreground picture with current scores, human markers, belts and pause/HUD
;   state.
(define (fight-presented-frame state)
  (define r (fight-state-round state))
  (define fighters (fight-state-fighters state))
  (define picture (fight-state-presented state))
  (define (values-by-slot get) (for/list ([f (in-vector fighters)]) (get f)))
  (fight-display picture
                 (fight-hud (if (fight-pause-active? state) 'pause (fight-round-phase r))
                            (fight-state-master state) (fight-speed state)
                            (fight-picture-round picture) (fight-picture-time picture)
                            (values-by-slot fighter-human) (values-by-slot fighter-points)
                            (values-by-slot fighter-total-score)
                            (values-by-slot fighter-marker-ticks) (fight-state-belts state))))

; tick-fight-feedback! : fight-state? -> void?
;   Decrements award visibility, hit delay and subsequent recovery-wait counters for each fighter.
(define (tick-fight-feedback! state)
  (for ([f (in-vector (fight-state-fighters state))])
    (when (positive? (fighter-award-ticks f))
      (set-fighter-award-ticks! f (sub1 (fighter-award-ticks f))))
    (cond [(positive? (fighter-hit-ticks f))
           (set-fighter-hit-ticks! f (sub1 (fighter-hit-ticks f)))]
          [(positive? (fighter-wait-ticks f))
           (set-fighter-wait-ticks! f (sub1 (fighter-wait-ticks f)))])))

; tick-fight-markers! : fight-state? -> void?
;   Decrements active human-player marker timers once every four master ticks.
(define (tick-fight-markers! state)
  (when (zero? (bitwise-and (fight-state-master state) 3))
    (for ([f (in-vector (fight-state-fighters state))])
      (when (and (positive? (fighter-human f)) (positive? (fighter-marker-ticks f)))
        (set-fighter-marker-ticks! f (sub1 (fighter-marker-ticks f)))))))

; update-fighters! : fight-state? (vectorof (integer-in 0 31)) symbol? -> void?
;   Translates human input and advances each fighter's AI/animation, consuming a pending trousers
;   request once.
(define (update-fighters! state codes phase)
  (define fighting? (eq? phase 'fight))
  (define r (fight-state-round state))
  ;; A short key press can arrive between fighter updates.
  (define trousers? (and fighting? (fight-round-trousers-request? r)))
  (set-fight-round-trousers-request?! r #f)
  (translate-fighter-controls! state codes #:results? (not fighting?))
  (for ([f (in-vector (fight-state-fighters state))])
    (when fighting? (update-ai! state f))
    (update-animation! state f #:trousers? trousers?)))

; begin-time-or-finish! : fight-state? -> void?
;   Starts the remaining-time award announcement, or goes directly to the final hold when the clock is
;   empty.
(define (begin-time-or-finish! state)
  (define r (fight-state-round state))
  (if (zero? (fight-round-time r))
      (hold-round-phase! state 'final-hold 50 (fight-round-message r))
      (begin
        (set-fight-round-message-number! r (fight-round-time r))
        (hold-round-phase! state 'time-intro 50 #x10))))

; begin-announcement-exit! : fight-state? -> void?
;   Chooses time awards, idle-player messages or the final result hold according to local/original
;   rules.
(define (begin-announcement-exit! state)
  (define r (fight-state-round state))
  (cond
    [(eq? (fight-state-rules state) 'local)
     (if (pair? (cdr (local-result-leaders (fight-round-outcome r))))
         (hold-round-phase! state 'final-hold 50 (fight-round-message r))
         (begin-time-or-finish! state))]
    [(or (zero? (fight-round-human-count r)) (= (fight-round-outcome r) 1))
     (hold-round-phase! state 'final-hold 50 (fight-round-message r))]
    [else
     (case (idle-participant! state)
       [(both) (hold-round-phase! state 'idle-both 200 #x23)]
       [(0) (hold-round-phase! state 'idle-player 200 #x24)]
       [(1) (hold-round-phase! state 'idle-player 200 #x25)]
       [else (begin-time-or-finish! state)])]))

; after-publication! : fight-state? -> void?
;   Resolves fight contacts or completed result phases after a frame becomes visible, including bonus
;   and high-score handoffs.
(define (after-publication! state)
  (define r (fight-state-round state))
  (case (fight-round-phase r)
    [(fight)
     (check-contacts! state)
     (dispatch-pose-sounds! state)]
    [else
     (when (zero? (fight-round-hold r))
       (case (fight-round-phase r)
         [(recover)
          (define duration (bank-u8 (fight-state-bank state) 'result
                                    (+ #x5d0c (fight-round-difficulty r))))
          (hold-round-phase! state 'announce duration (fight-round-result-message r))]
         [(announce) (begin-announcement-exit! state)]
         [(idle-player) (begin-time-or-finish! state)]
         [(idle-both)
          (hold-round-phase! state 'finished 0 (fight-round-message r))
          (set-fight-state-scene-request! state 'title)]
         [(time-intro) (hold-round-phase! state 'time-award 0 #x10)]
         [(final-hold)
          (case (apply-retention! state)
            [(fight) (hold-round-phase! state 'continuation 20 #f)]
            [(match-over) (hold-round-phase! state 'match-over 200 #x11)]
            [(demo)
             ;; $6120–$614A clears the result message before the mode-4 handoff.
             (set-fight-round-aux-id! r 0)
             (set-fight-round-aux-ticks! r 15)
             (hold-round-phase! state 'demo-exit 20 #f)])]
         [(demo-exit)
          (hold-round-phase! state 'demo-finished 0 #f)
          (set-fight-state-scene-request! state (fight-demo-finished))]
         [(continuation)
          (define destination (advance-round! state))
          (unless (eq? destination 'fight) (open-bonus! state destination))]
         [(match-over)
          (hold-round-phase! state 'finished 0 #x11)
          (define humans
            (for/list ([flag (in-vector (fight-state-initial-humans state))]
                       [slot (in-naturals)] #:when (positive? flag))
              slot))
          (when (and (eq? (fight-state-rules state) 'retail) (= (length humans) 1))
            (define slot (car humans))
            (set-fight-state-scene-request!
             state (fight-match-over slot (fighter-total-score (fighter-at state slot)))))]))]))

; prepare-foreground! : fight-state? (vectorof (integer-in 0 31)) -> void?
;   Advances fighters or time awards and builds the next picture without publishing it yet.
(define (prepare-foreground! state codes)
  (define r (fight-state-round state))
  (when (and (eq? (fight-round-phase r) 'fight) (not (fight-continues? state)))
    (begin-results! state))
  (case (fight-round-phase r)
    [(time-award)
     (cond [(prepare-time-award! state)
            ;; Time awards explicitly draw the clock to both buffers before
            ;; their next publication. Normal VBlank changes the RAM clock.
            (set-fight-state-presented!
             state (struct-copy fight-picture (fight-state-presented state)
                     [time (fight-round-time r)]))]
           [else (hold-round-phase! state 'final-hold 50 #x10)])
     (update-pending-belts! state)
     (set-fight-state-prepared! state (make-picture! state))]
    [(finished demo-finished await-bonus) (void)]
    [else
     (define phase (fight-round-phase r))
     (when (memq phase '(fight recover))
       (update-fighters! state codes phase)
       (when (and (eq? phase 'recover) (not (fight-round-suppress-recovery-sound? r)))
         (dispatch-pose-sounds! state)))
     (set-fight-state-prepared! state (make-picture! state))]))

; fight-service-step! : fight-state? (vectorof (integer-in 0 31)) [#:scenery-step! (or/c (-> any/c)
;     (-> service-context? any/c))] [#:trace (or/c #f (-> symbol? any/c any/c))] -> fight-step?
;   Normalizes player controls and performs one fight service, returning no work while a bonus owns
;   the campaign.
(define (fight-service-step! state codes #:scenery-step! [scenery-step! void] #:trace [trace #f])
  (define normalized
    (normalize-player-codes 'fight-service-step! codes (positive? (fighter-human
                                                                   (fighter-at state 2)))))
  (if (eq? (fight-round-phase (fight-state-round state)) 'await-bonus)
      (fight-step #f #f)
      (service-fight! state normalized scenery-step! trace)))

; service-fight! : fight-state? (vector/c (integer-in 0 31) (integer-in 0 31) (integer-in 0 31)) (or/c
;     (-> any/c) (-> service-context? any/c)) (or/c #f (-> symbol? any/c any/c)) -> fight-step?
;   Runs one 50 Hz service, advances scenery and timers, and publishes prepared fighter frames at the
;   selected speed interval.
(define (service-fight! state codes scenery-step! trace)
  (define r (fight-state-round state))
  (define paused? (fight-pause-active? state))
  (set-fight-state-event-sink! state trace)
  (set-fight-state-tick! state (add1 (fight-state-tick state)))
  (set-fight-state-master! state (u8 (add1 (fight-state-master state))))
  (when (positive? (fight-state-pause-cooldown state))
    (set-fight-state-pause-cooldown! state (sub1 (fight-state-pause-cooldown state))))
  (when (and (not paused?) (positive? (fight-round-hold r)))
    (set-fight-round-hold! r (sub1 (fight-round-hold r))))
  (define intent (fight-promote-sound! state))
  (set-fight-state-belts! state (fight-state-pending-belts state))
  (set-fight-state-active-service-count! state (u8 (add1 (fight-state-active-service-count state))))
  (set-fight-state-wait-count! state (u8 (add1 (fight-state-wait-count state))))
  (tick-fight-feedback! state)
  (fight-delay-step! state)
  (define mode (cond [paused? 6]
                     [(eq? (fight-round-phase r) 'fight) 1]
                     [(memq (fight-round-phase r) '(match-over demo-exit demo-finished finished)) 4]
                     [else 3]))
  (if (procedure-arity-includes? scenery-step! 1)
      (scenery-step! (service-context (fight-state-master state) mode #f))
      (scenery-step!))
  (tick-fight-markers! state)
  (when (and (eq? (fight-round-phase r) 'demo-exit) (positive? (fight-round-aux-ticks r)))
    (set-fight-round-aux-ticks! r (sub1 (fight-round-aux-ticks r))))
  (when (and (not paused?) (eq? (fight-round-phase r) 'fight)
             (not (= (fighter-active (fighter-at state 0)) #x1c)))
    (when (positive? (fight-round-aux-ticks r))
      (set-fight-round-aux-ticks! r (sub1 (fight-round-aux-ticks r))))
    (advance-fight-clock! r))
  (unless (fight-state-prepared state)
    (if paused?
        (begin (advance-pause! state)
               (set-fight-state-prepared! state (pause-picture! state)))
        (prepare-foreground! state codes)))
  (when (and (fight-state-prepared state)
             (> (fight-state-wait-count state)
                (bank-u8 (fight-state-bank state) 'speed (+ #x65a0 (fight-state-speed state)))))
    (define counter (u8 (add1 (fight-state-frame-counter state))))
    (set-fight-state-frame-counter! state counter)
    (set-fight-state-wait-count! state 0)
    (set-fight-state-presented!
     state (struct-copy fight-picture (fight-state-prepared state)
             [counter counter] [round (fight-round-number r)] [time
                                                               (fight-round-time r)]))
    (set-fight-state-prepared! state #f)
    (update-pending-belts! state)
    (when trace (trace 'publication (list (fight-state-tick state) counter (fight-round-phase r))))
    (cond
      [paused?
       (when (pause-display-effects? (fight-state-pause state))
         (dispatch-pose-sounds! state))
       (when (eq? (fight-state-pause-request state) 'exit)
         (set-fight-state-pause-request! state #f)
         (set-fight-state-pause-cooldown! state 25)
         (leave-pause! state)
         (when trace (trace 'pause-resumed (list (fight-state-tick state) counter)))
         (set-fight-state-presented! state (make-picture! state)))]
      [else
       (after-publication! state)
       (when (and (eq? (fight-state-pause-request state) 'enter)
                  (eq? (fight-round-phase r) 'fight))
         (set-fight-state-pause-request! state #f)
         (set-fight-state-pause-cooldown! state 25)
         (set-fight-round-trousers-request?! r #f)
         (enter-pause! state)
         (when trace (trace 'pause-entered (list (fight-state-tick state) counter))))])
    (if (fight-pause-active? state)
        (begin (advance-pause! state)
               (set-fight-state-prepared! state (pause-picture! state)))
        (prepare-foreground! state codes)))
  (define transition (fight-state-scene-request state))
  (set-fight-state-scene-request! state #f)
  (set-fight-state-event-sink! state #f)
  (fight-step intent transition))

; fight-session-diagnostics : fight-state? -> (list/c exact-nonnegative-integer? symbol? byte? byte?
;     byte? byte? (listof (listof exact-nonnegative-integer?)))
;   Collects service clocks, round state and per-fighter animation, hit and score values for trace
;   comparison.
(define (fight-session-diagnostics state)
  (define r (fight-state-round state))
  (list (fight-state-tick state) (fight-round-phase r) (fight-state-frame-counter state)
        (fight-state-wait-count state) (fight-round-number r) (fight-round-time r)
        (for/list ([f (in-vector (fight-state-fighters state))])
          (list (fighter-slot f) (fighter-request f) (fighter-active f) (fighter-pose f)
                (fighter-x f) (fighter-facing f) (fighter-hold f) (fighter-hit-ticks f)
                (fighter-wait-ticks f) (fighter-points f) (fighter-total-score f)))))
