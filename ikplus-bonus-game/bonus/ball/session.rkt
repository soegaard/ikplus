#lang racket/base

;;; Bonus / Ball / Session
;; Ball bonus service ordering, reactions and completion; extract shared award type.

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
;;   World retained by the bonus session record.
;; defender : shield?
;;   Defender retained by the bonus session record.
;; score : bonus-score?
;;   Score retained by the bonus session record.
;; sound : bonus-sound-state?
;;   Sound retained by the bonus session record.
;; masks : (or/c #f masks?)
;;   Masks retained by the bonus session record.
;; targets : (or/c #f collision-targets?)
;;   Targets retained by the bonus session record.
;; tick : exact-nonnegative-integer?
;;   Tick in this model’s service ticks.
;; phase : symbol?
;;   Phase retained by the bonus session record.
;; active-count : exact-nonnegative-integer?
;;   Active count retained by the bonus session record.
;; reaction : (or/c #f reaction?)
;;   Reaction retained by the bonus session record.
;; loose-shield : (or/c #f ball?)
;;   Loose shield retained by the bonus session record.
;; award-sequence : exact-nonnegative-integer?
;;   Award sequence retained by the bonus session record.
;; awards : (listof bonus-award?)
;;   Awards retained by the bonus session record.

; make-bonus-session : any/c [#:seed exact-integer?] [#:sound? boolean?] [#:sound-state any/c]
;     [#:difficulty any/c] [#:spawn-distance exact-integer?] -> bonus-session?
;   Creates bonus session for the supplied arguments.
(define (make-bonus-session masks #:seed [seed #x1988] #:sound? [sound? #f]
                            #:sound-state [sound (make-sound-state #:enabled? sound?)]
                            #:difficulty [difficulty #f] #:spawn-distance [distance 0])
  (unless (bonus-sound-state? sound)
    (raise-argument-error 'make-bonus-session "bonus sound state" sound))
  (define defender (make-shield))
  (define targets (and masks (make-collision-targets)))
  (bonus-session (make-world #:seed seed #:difficulty difficulty #:spawn-distance distance)
                 defender (make-bonus-score) sound masks targets 0 'playing 0 #f #f 0 '()))

; note-award! : any/c any/c any/c -> any/c
;   Applies note award to the supplied mutable state.
(define (note-award! session kind hundreds)
  (define sequence (add1 (bonus-session-award-sequence session)))
  (set-bonus-session-award-sequence! session sequence)
  (set-bonus-session-awards! session
                             (cons (bonus-award sequence kind hundreds)
                                   (bonus-session-awards session))))

; bonus-take-awards! : any/c -> list?
;   Applies bonus take awards to the supplied mutable state.
(define (bonus-take-awards! session)
  (define awards (bonus-session-awards session))
  (set-bonus-session-awards! session '())
  (reverse awards))

; bonus-finished? : any/c -> boolean?
;   Tests whether bonus finished holds for the supplied state.
(define (bonus-finished? session)
  (eq? (bonus-session-phase session) 'finished))

; bonus-fighter : any/c -> any/c
;   Returns bonus fighter for the supplied state or lookup arguments.
(define (bonus-fighter session)
  (define reaction (bonus-session-reaction session))
  (if reaction
      (reaction-placement reaction)
      (held-fighter-placement (bonus-session-defender session))))

; bonus-shield : any/c -> any/c
;   Returns bonus shield for the supplied state or lookup arguments.
(define (bonus-shield session)
  (define defender (bonus-session-defender session))
  (cond [(not (world-hit? (bonus-session-world session))) (held-shield-placement defender)]
        [(bonus-session-loose-shield session)
         => (lambda (object)
              (define view (shield-view-index defender))
              (shield-placement view (+ (ball-screen-x object) (shield-art-x-offset view))
                                (ball-screen-y object)))]
        [else #f]))

; begin-hit! : any/c any/c any/c any/c -> any/c
;   Starts hit in the supplied mutable state.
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

; empty-contacts : vector?
;   Holds empty contacts for the operations in this module.
(define empty-contacts '#(#f #f #f #f))

; step-objects! : any/c any/c boolean? boolean? any/c -> void?
;   Advances objects in the supplied mutable state.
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

; foreground! : any/c any/c any/c -> any/c
;   Applies foreground to the supplied mutable state.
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

; bonus-step! : any/c any/c [#:collisions? boolean?] [#:player-hit? boolean?] [#:contacts any/c]
;     [#:trace any/c] -> any/c
;   One 50 Hz VBlank and the following foreground service.
(define (bonus-step! session nibble #:collisions? [collisions? #t]
                     #:player-hit? [player-hit? #t]
                     #:contacts [overrides #f] #:trace [trace #f])
  (service-bonus! session nibble #t collisions? player-hit? overrides trace))

;; Intro input and delayed audio can advance without servicing any objects.

; bonus-hold-step! : any/c [any/c] [#:trace any/c] -> any/c
;   Intro input and delayed audio can advance without servicing any objects.
(define (bonus-hold-step! session [preview-nibble #f] #:trace [trace #f])
  (service-bonus! session preview-nibble #f #f #f #f trace))

; bonus-clear-presentation! : any/c -> any/c
;   Applies bonus clear presentation to the supplied mutable state.
(define (bonus-clear-presentation! session)
  (define targets (bonus-session-targets session))
  (when targets
    (update-collision-targets! targets (bonus-session-masks session) #f #f))
  (set-bonus-session-loose-shield! session #f))

; service-bonus! : any/c any/c boolean? boolean? boolean? any/c any/c -> any/c
;   Services bonus in the supplied mutable state.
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
