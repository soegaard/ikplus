#lang racket/base

;;; Ball Bonus / Turn Service and Recovery

;; Coordinates one ball/shield turn: sound service, contact snapshots, projectile motion, shield
;; input, knockdown and final draining. It owns the order between these components so newly requested
;; shield positions do not retroactively change a contact already sampled this tick.
;;
;; A bonus-session combines the four-slot world, seven-state defender, decimal score, sound latches
;; and optional collision planes. After a hit it retains a reaction and a loose shield using shared
;; projectile motion. Phases distinguish play, recovery, draining and finished; numbered bonus-award
;; values transfer score without duplicate campaign credit.
;;
;; make-bonus-session establishes a seeded turn. bonus-step! samples published geometry before object
;; motion and applies foreground input afterward; a surviving shield sound can be promoted on that
;; same service. bonus-hold-step! advances intro input/audio without moving objects. bonus-fighter
;; and bonus-shield expose visible placements, bonus-take-awards! drains earned awards, and
;; bonus-clear-presentation! retires contact/shield state at handoff.

(require "../common/award.rkt")

(require "world.rkt"
         "score.rkt"
         "shield.rkt"
         "collision.rkt"
         "hit-reaction.rkt"
         "../common/sound.rkt")

(provide make-bonus-session bonus-session-world bonus-session-defender
         bonus-session-score bonus-session-sound bonus-session-tick
         bonus-session-phase bonus-session-active-count bonus-session-reaction
         bonus-hold-step! bonus-clear-presentation!
         bonus-take-awards! (struct-out bonus-award)
         bonus-step! bonus-finished? bonus-fighter bonus-shield)

(struct bonus-session (world defender score sound masks targets
                             [tick #:mutable] [phase #:mutable] [active-count #:mutable]
                             [reaction #:mutable] [loose-shield #:mutable]
                             [award-sequence #:mutable] [awards #:mutable]))
;; world : world?
;;   Ball positions, velocities, spawn schedule and hit/completion state.
;; defender : shield?
;;   Current pose of the player-controlled shield and its paired body sprite.
;; score : bonus-score?
;;   Decimal bonus points, deflection count and completion-award latch.
;; sound : bonus-sound-state?
;;   Pending and delayed sound requests serviced alongside the ball simulation.
;; masks : (or/c #f masks?)
;;   Loaded pixel coverage for balls, shield views and fighter poses, or #f without collision assets.
;; targets : (or/c #f collision-targets?)
;;   Cached collision planes for changing post-hit fighter and loose-shield placements, or #f without
;;   masks.
;; tick : exact-nonnegative-integer?
;;   Number of 50 Hz audio/simulation services since this bonus session was created.
;; phase : symbol?
;;   Turn lifecycle: playing, recovering from a hit, draining remaining balls, or finished.
;; active-count : exact-nonnegative-integer?
;;   Number of occupied ball slots visited in the last object pass, before spawning a new ball.
;; reaction : (or/c #f reaction?)
;;   Knockdown animation after the first body hit, or #f while the player still holds the shield.
;; loose-shield : (or/c #f ball?)
;;   Ball-physics object carrying the dropped shield after a hit, or #f before release or after
;;   removal.
;; award-sequence : exact-nonnegative-integer?
;;   Increasing ID assigned to each score award for campaign transfer.
;; awards : (listof bonus-award?)
;;   Undrained score awards in reverse chronological order.

; make-bonus-session : (or/c #f masks?) [#:seed exact-integer?] [#:sound? boolean?] [#:sound-state
;     sound?] [#:difficulty (or/c #f (integer-in 0 7))] [#:spawn-distance (integer-in 0 #xffff)] ->
;     bonus-session?
;   Creates a ball world, defender, score tally and optional collision cache with the requested seed
;   and difficulty.
(define (make-bonus-session masks #:seed [seed #x1988] #:sound? [sound? #f]
                            #:sound-state [sound (make-sound-state #:enabled? sound?)]
                            #:difficulty [difficulty #f] #:spawn-distance [distance 0])
  (unless (bonus-sound-state? sound)
    (raise-argument-error 'make-bonus-session "bonus sound state" sound))
  (define defender (make-shield))
  (define targets (and masks (make-collision-targets)))
  (bonus-session (make-world #:seed seed #:difficulty difficulty #:spawn-distance distance)
                 defender (make-bonus-score) sound masks targets 0 'playing 0 #f #f 0 '()))

; note-award! : bonus-session? symbol? exact-nonnegative-integer? -> void?
;   Queues a campaign score award with a new sequence ID and an amount in packed-BCD hundreds.
(define (note-award! session kind hundreds)
  (define sequence (add1 (bonus-session-award-sequence session)))
  (set-bonus-session-award-sequence! session sequence)
  (set-bonus-session-awards! session
                             (cons (bonus-award sequence kind hundreds)
                                   (bonus-session-awards session))))

; bonus-take-awards! : bonus-session? -> (listof bonus-award?)
;   Returns pending score awards in chronological order and clears the queue.
(define (bonus-take-awards! session)
  (define awards (bonus-session-awards session))
  (set-bonus-session-awards! session '())
  (reverse awards))

; bonus-finished? : bonus-session? -> boolean?
;   Reports whether the turn has drained its active balls and entered the finished phase.
(define (bonus-finished? session)
  (eq? (bonus-session-phase session) 'finished))

; bonus-fighter : bonus-session? -> fighter-placement?
;   Returns the current held-shield body placement or the active knockdown placement.
(define (bonus-fighter session)
  (define reaction (bonus-session-reaction session))
  (if reaction
      (reaction-placement reaction)
      (held-fighter-placement (bonus-session-defender session))))

; bonus-shield : bonus-session? -> (or/c #f shield-placement?)
;   Returns the held or falling shield's visible placement, or #f once the loose shield has
;   disappeared.
(define (bonus-shield session)
  (define defender (bonus-session-defender session))
  (cond [(not (world-hit? (bonus-session-world session))) (held-shield-placement defender)]
        [(bonus-session-loose-shield session)
         => (lambda (object)
              (define view (shield-view-index defender))
              (shield-placement view (+ (ball-screen-x object) (shield-art-x-offset view))
                                (ball-screen-y object)))]
        [else #f]))

; begin-hit! : bonus-session? (integer-in 0 3) ball? (or/c #f (-> symbol? (or/c #f byte?) (or/c #f
;     symbol?) (or/c #f symbol?) (or/c #f exact-nonnegative-integer?) exact-nonnegative-integer?
;     exact-nonnegative-integer? exact-nonnegative-integer? void?)) -> void?
;   Starts the knockdown animation, releases a bouncing shield and queues the initial body-hit sound.
(define (begin-hit! session slot b trace)
  (define defender (bonus-session-defender session))
  (define state (shield-state defender))
  (set-bonus-session-reaction! session (make-hit-reaction defender (ball-vx b)))
  (set-bonus-session-loose-shield!
   session (make-ball #:x (vector-ref coarse-xs state) #:y (vector-ref coarse-ys state)
                      #:vx-raw (if (shield-fighter-mirrored? defender) -64 64)
                      #:vy-raw -64 #:gravity 36 #:floor 127))
  (set-bonus-session-phase! session 'recovering)
  (sound-note-first-hit! (bonus-session-sound session) slot #:trace trace))

; empty-contacts : (vectorof #f)
;   Four no-contact entries used when collision processing is disabled.
(define empty-contacts '#(#f #f #f #f))

; step-objects! : bonus-session? (or/c #f (vectorof (or/c #f 'shield 'player))) boolean? boolean?
;     (or/c #f (-> symbol? (or/c #f byte?) (or/c #f symbol?) (or/c #f symbol?) (or/c #f
;     exact-nonnegative-integer?) exact-nonnegative-integer? exact-nonnegative-integer?
;     exact-nonnegative-integer? void?)) -> void?
;   Samples contacts, advances balls and the loose shield, records awards and detects turn completion.
(define (step-objects! session overrides collisions? player-hit? trace)
  (define world (bonus-session-world session))
  (define sound (bonus-session-sound session))
  (define targets (bonus-session-targets session))
  (define masks (bonus-session-masks session))
  (define contacts
    (cond [overrides overrides]
          [(and collisions? targets)
           (define scene
             (cond [(world-hit? world)
                    (update-collision-targets! targets masks (bonus-fighter session)
                                               (bonus-shield session))
                    targets]
                   [else (bonus-session-defender session)]))
           (snapshot-bonus-contacts world masks scene #:player-hit? player-hit?)]
          [else empty-contacts]))

  (world-begin-step! world)
  ;; Slot 4 can reflect off the floor, but never collides as a projectile
  ;; and never contributes to the count that keeps the round active.
  (define loose-shield (bonus-session-loose-shield session))
  (when (and loose-shield
             (not (ball-step! loose-shield (world-frame world)
                              #:on-floor (lambda (vy)
                                           (sound-note-floor! sound vy 4 #:trace trace)))))
    (set-bonus-session-loose-shield! session #f))

  (define active
    (for/sum ([slot (in-range 3 -1 -1)]
              #:do [(define b (vector-ref (world-balls world) slot))]
              #:when b)
      (unless (bitwise-bit-set? (ball-flags b) 1)
        (case (vector-ref contacts slot)
          [(shield)
           (world-deflect! world slot)
           (bonus-score-deflection! (bonus-session-score session))
           (note-award! session 'deflection #x01)
           (sound-note-shield! sound (ball-sprite b) slot #:trace trace)]
          [(player)
           (when player-hit?
             (if (world-hit? world)
                 (sound-note-later-hit! sound slot #:trace trace)
                 (begin-hit! session slot b trace))
             (world-player-hit! world slot))]))
      (world-step-slot! world slot
                        #:on-floor (lambda (vy) (sound-note-floor! sound vy slot #:trace trace)))
      1))
  (set-bonus-session-active-count! session active)
  (world-spawn! world)
  (when (and (zero? active) (world-finished? world))
    (set-bonus-session-phase! session 'finished)
    (when (bonus-score-update-end! (bonus-session-score session) world)
      (note-award! session 'completion #x50))))

; foreground! : bonus-session? (integer-in 0 15) (or/c #f (-> symbol? (or/c #f byte?) (or/c #f
;     symbol?) (or/c #f symbol?) (or/c #f exact-nonnegative-integer?) exact-nonnegative-integer?
;     exact-nonnegative-integer? exact-nonnegative-integer? void?)) -> (or/c void? shield?)
;   Advances the knockdown animation after a hit, otherwise applies the player's shield direction.
(define (foreground! session nibble trace)
  (define reaction (bonus-session-reaction session))
  (cond [reaction
         (unless (reaction-finished? reaction)
           (reaction-step! reaction)
           (sound-note-reaction-pose! (bonus-session-sound session)
                                      (reaction-pose reaction) #:trace trace))
         (when (reaction-finished? reaction)
           (set-bonus-session-phase! session 'draining))]
        [else (shield-step! (bonus-session-defender session) nibble)]))

;; One 50 Hz VBlank and the following foreground service. Target geometry
;; comes from the previous foreground pass, so the new input affects the
;; following tick's collisions. Audio services continue at the result screen.

; bonus-step! : bonus-session? (integer-in 0 15) [#:collisions? boolean?] [#:player-hit? boolean?]
;     [#:contacts (or/c #f (vectorof (or/c #f 'shield 'player)))] [#:trace (or/c #f (-> symbol? (or/c
;     #f byte?) (or/c #f symbol?) (or/c #f symbol?) (or/c #f exact-nonnegative-integer?)
;     exact-nonnegative-integer? exact-nonnegative-integer? exact-nonnegative-integer? void?))] ->
;     (or/c #f effect-intent?)
;   One 50 Hz VBlank and the following foreground service.
(define (bonus-step! session nibble #:collisions? [collisions? #t]
                     #:player-hit? [player-hit? #t]
                     #:contacts [overrides #f] #:trace [trace #f])
  (service-bonus! session nibble #t collisions? player-hit? overrides trace))

;; Intro input and delayed audio can advance without servicing any objects.

; bonus-hold-step! : bonus-session? [(or/c #f (integer-in 0 15))] [#:trace (or/c #f (-> symbol? (or/c
;     #f byte?) (or/c #f symbol?) (or/c #f symbol?) (or/c #f exact-nonnegative-integer?)
;     exact-nonnegative-integer? exact-nonnegative-integer? exact-nonnegative-integer? void?))] ->
;     (or/c #f effect-intent?)
;   Intro input and delayed audio can advance without servicing any objects.
(define (bonus-hold-step! session [preview-nibble #f] #:trace [trace #f])
  (service-bonus! session preview-nibble #f #f #f #f trace))

; bonus-clear-presentation! : bonus-session? -> void?
;   Clears the cached fighter/shield collision planes and removes any loose shield at a scene handoff.
(define (bonus-clear-presentation! session)
  (define targets (bonus-session-targets session))
  (when targets
    (update-collision-targets! targets (bonus-session-masks session) #f #f))
  (set-bonus-session-loose-shield! session #f))

; service-bonus! : bonus-session? (or/c #f (integer-in 0 15)) boolean? boolean? boolean? (or/c #f
;     (vectorof (or/c #f 'shield 'player))) (or/c #f (-> symbol? (or/c #f byte?) (or/c #f symbol?)
;     (or/c #f symbol?) (or/c #f exact-nonnegative-integer?) exact-nonnegative-integer?
;     exact-nonnegative-integer? exact-nonnegative-integer? void?)) -> (or/c #f effect-intent?)
;   Services sound, optional ball motion and optional foreground input; shield-hit requests can be
;   promoted on this same tick.
(define (service-bonus! session nibble objects? collisions? player-hit? overrides trace)
  (define tick (add1 (bonus-session-tick session)))
  (set-bonus-session-tick! session tick)
  (define sound (bonus-session-sound session))
  (define promoted (sound-promote! sound #:trace trace))
  (sound-advance-services! sound #:trace trace)
  (when (and objects? (not (bonus-finished? session)))
    (step-objects! session overrides collisions? player-hit? trace))
  ;; An accepted shield hit can replace another sound on the single effects
  ;; voice as soon as this scan is complete.
  (define shield-request (sound-promote-shield! sound #:trace trace))
  (define command
    (sound-program (or shield-request promoted) (world-spawned (bonus-session-world session))
                   tick (bitwise-and tick #xff)))
  (when (and nibble (not (bonus-finished? session)))
    (foreground! session nibble trace))
  command)
