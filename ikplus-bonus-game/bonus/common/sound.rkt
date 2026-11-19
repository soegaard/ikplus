#lang racket/base

;;; Bonus / Sound Requests and Cooldowns

;; Converts ball, shield, bomb and reaction events into the original effect selections before they
;; reach the audio engine. The model retains foreground/interrupt request lanes, delayed cries and
;; cooldown counters in 50 Hz services.
;;
;; A request stores sound ID, lane, event source and optional projectile slot. Foreground promotion
;; wins over interrupt requests, and later accepted requests can overwrite a lane. Impact/deflection
;; timers suppress floor sounds while direct contacts retain their own rules. After an object scan, a
;; surviving shield request may be promoted immediately to reduce collision-to-sound delay.
;;
;; make-sound-state and sound-set-enabled! manage the latches. The sound-note-* functions apply
;; event-specific sounds and timers; sound-advance-services! counts them down. sound-promote! and
;; sound-promote-shield! select requests, and sound-program turns one into an effect-intent with the
;; original spawn/tick-dependent pitch. Mute clears pending playback and delayed cries.

(require "../../audio/protocol.rkt" "../../audio/sample-bank.rkt")

(provide make-sound-state sound-set-enabled! sound-enabled?
         (rename-out [sound? bonus-sound-state?])
         sound-impact sound-deflection sound-delay sound-delayed-id
         sound-promote! sound-promote-shield! sound-advance-services! sound-request!
         sound-note-shield! sound-note-first-hit! sound-note-later-hit!
         sound-note-floor! sound-note-reaction-pose! sound-note-bomb-hit! sound-program
         sound-queue-delayed!)

(struct sound (enabled? foreground interrupt delay delayed-id impact deflection)
  #:mutable)
;; enabled? : boolean?
;;   Whether new sound requests may be accepted.
;; foreground : (or/c #f request?)
;;   Pending foreground request, or #f; promotion checks this lane first.
;; interrupt : (or/c #f request?)
;;   Pending interrupt-lane request, or #f.
;; delay : exact-nonnegative-integer?
;;   Service ticks remaining before the delayed reaction sound is requested.
;; delayed-id : (or/c #f exact-nonnegative-integer?)
;;   Effect number to request when delay reaches zero.
;; impact : exact-nonnegative-integer?
;;   Remaining impact cooldown in 50 Hz service ticks.
;; deflection : exact-nonnegative-integer?
;;   Remaining shield-deflection cooldown in service ticks.
(struct request (id context source slot) #:transparent)
;; id : exact-nonnegative-integer?
;;   Original effect number, masked to five bits on request.
;; context : symbol?
;;   Request lane: foreground or interrupt.
;; source : symbol?
;;   Event origin, used to identify the same-service shield promotion.
;; slot : (or/c #f exact-nonnegative-integer?)
;;   Projectile slot that caused the request, or #f for nonprojectile events.

; make-sound-state : [#:enabled? boolean?] -> sound?
;   Creates empty foreground and interrupt request slots with all sound suppression timers cleared.
(define (make-sound-state #:enabled? [enabled? #f])
  (sound enabled? #f #f 0 #f 0 0))

;; Desktop mute transitions discard pending playback and delayed cries.

; sound-set-enabled! : sound? boolean? -> void?
;   Desktop mute transitions discard pending playback and delayed cries.
(define (sound-set-enabled! state enabled?)
  (set-sound-enabled?! state enabled?)
  (set-sound-foreground! state #f)
  (set-sound-interrupt! state #f)
  (set-sound-delay! state 0)
  (set-sound-delayed-id! state #f))

;; Trace payload is captured at the point of the state change.

; note : (or/c #f (-> symbol? (or/c #f byte?) (or/c #f symbol?) (or/c #f symbol?) (or/c #f
;     exact-nonnegative-integer?) exact-nonnegative-integer? exact-nonnegative-integer?
;     exact-nonnegative-integer? void?)) sound? symbol? (or/c #f request?) -> void?
;   Trace payload is captured at the point of the state change.
(define (note trace state phase req)
  (when trace
    (trace phase (and req (request-id req)) (and req (request-context req))
           (and req (request-source req)) (and req (request-slot req))
           (sound-impact state) (sound-deflection state) (sound-delay state))))

; sound-request! : sound? (or/c 'foreground 'interrupt) exact-integer? [#:source symbol?] [#:slot
;     (or/c #f exact-nonnegative-integer?)] [#:trace (or/c #f (-> symbol? (or/c #f byte?) (or/c #f
;     symbol?) (or/c #f symbol?) (or/c #f exact-nonnegative-integer?) exact-nonnegative-integer?
;     exact-nonnegative-integer? exact-nonnegative-integer? void?))] -> void?
;   Validates and queues a sound ID in its foreground or interrupt slot, recording rejected or
;   overwritten requests when tracing.
(define (sound-request! state context id #:source [source 'manual]
                        #:slot [slot #f] #:trace [trace #f])
  (define masked (bitwise-and id #x1f))
  (define req (request masked context source slot))
  (define-values (get-pending set-pending!)
    (case context
      [(foreground) (values sound-foreground set-sound-foreground!)]
      [(interrupt) (values sound-interrupt set-sound-interrupt!)]
      [else (raise-argument-error 'sound-request! "(or/c 'foreground 'interrupt)" context)]))
  (cond [(or (not (sound-enabled? state)) (>= masked #x12))
         (note trace state 'rejected req)]
        [else
         (define previous (get-pending state))
         (when previous (note trace state 'overwritten previous))
         (set-pending! state req)
         (note trace state 'requested req)]))

; sound-promote! : sound? [#:trace (or/c #f (-> symbol? (or/c #f byte?) (or/c #f symbol?) (or/c #f
;     symbol?) (or/c #f exact-nonnegative-integer?) exact-nonnegative-integer?
;     exact-nonnegative-integer? exact-nonnegative-integer? void?))] -> (or/c #f request?)
;   Removes and returns one pending sound request, preferring foreground over interrupt requests.
(define (sound-promote! state #:trace [trace #f])
  (define promoted
    (cond [(sound-foreground state)
           => (lambda (req) (set-sound-foreground! state #f) req)]
          [(sound-interrupt state)
           => (lambda (req) (set-sound-interrupt! state #f) req)]
          [else #f]))
  (when promoted (note trace state 'promoted promoted))
  promoted)

;; After scanning every object, advance a surviving shield request without
;; waiting for the next VBlank. Consuming the latch prevents a second hit
;; sound from playing on the next tick.

; sound-promote-shield! : sound? [#:trace (or/c #f (-> symbol? (or/c #f byte?) (or/c #f symbol?) (or/c
;     #f symbol?) (or/c #f exact-nonnegative-integer?) exact-nonnegative-integer?
;     exact-nonnegative-integer? exact-nonnegative-integer? void?))] -> (or/c #f request?)
;   After scanning every object, advance a surviving shield request without waiting for the next
;   VBlank.
(define (sound-promote-shield! state #:trace [trace #f])
  (define pending (sound-interrupt state))
  (and pending (eq? (request-source pending) 'shield)
       (begin
         (set-sound-interrupt! state #f)
         (note trace state 'promoted pending)
         pending)))

; sound-advance-services! : sound? [#:trace (or/c #f (-> symbol? (or/c #f byte?) (or/c #f symbol?)
;     (or/c #f symbol?) (or/c #f exact-nonnegative-integer?) exact-nonnegative-integer?
;     exact-nonnegative-integer? exact-nonnegative-integer? void?))] -> void?
;   Decrements impact and deflection suppression timers and queues a delayed reaction sound when its
;   countdown expires.
(define (sound-advance-services! state #:trace [trace #f])
  (when (positive? (sound-impact state))
    (set-sound-impact! state (sub1 (sound-impact state))))
  (when (positive? (sound-deflection state))
    (set-sound-deflection! state (sub1 (sound-deflection state))))
  (when (positive? (sound-delay state))
    (set-sound-delay! state (sub1 (sound-delay state)))
    (when (zero? (sound-delay state))
      (sound-request! state 'interrupt (sound-delayed-id state)
                      #:source 'reaction #:trace trace))))

; sound-note-shield! : sound? byte? (integer-in 0 3) [#:trace (or/c #f (-> symbol? (or/c #f byte?)
;     (or/c #f symbol?) (or/c #f symbol?) (or/c #f exact-nonnegative-integer?)
;     exact-nonnegative-integer? exact-nonnegative-integer? exact-nonnegative-integer? void?))] ->
;     void?
;   Queues the special-ball bonk or ordinary shield clang and suppresses floor sounds for 30 ticks.
(define (sound-note-shield! state kind slot #:trace [trace #f])
  (set-sound-deflection! state 30)
  (sound-request! state 'interrupt (if (= kind 7) #x0b #x0f)
                  #:source 'shield #:slot slot #:trace trace))

; sound-note-first-hit! : sound? (integer-in 0 3) [#:trace (or/c #f (-> symbol? (or/c #f byte?) (or/c
;     #f symbol?) (or/c #f symbol?) (or/c #f exact-nonnegative-integer?) exact-nonnegative-integer?
;     exact-nonnegative-integer? exact-nonnegative-integer? void?))] -> void?
;   Queues the initial body-hit sound and starts 50-tick impact and deflection suppression periods.
(define (sound-note-first-hit! state slot #:trace [trace #f])
  (set-sound-impact! state 50)
  (set-sound-deflection! state 50)
  (sound-request! state 'interrupt #x11 #:source 'first-hit #:slot slot #:trace trace))

; sound-note-later-hit! : sound? (integer-in 0 3) [#:trace (or/c #f (-> symbol? (or/c #f byte?) (or/c
;     #f symbol?) (or/c #f symbol?) (or/c #f exact-nonnegative-integer?) exact-nonnegative-integer?
;     exact-nonnegative-integer? exact-nonnegative-integer? void?))] -> void?
;   Queues the quieter impact sound for a ball striking an already-hit fighter.
(define (sound-note-later-hit! state slot #:trace [trace #f])
  (sound-request! state 'interrupt #x03 #:source 'later-hit #:slot slot #:trace trace))

; sound-note-bomb-hit! : sound? (integer-in 0 9) [#:trace (or/c #f (-> symbol? (or/c #f byte?) (or/c
;     #f symbol?) (or/c #f symbol?) (or/c #f exact-nonnegative-integer?) exact-nonnegative-integer?
;     exact-nonnegative-integer? exact-nonnegative-integer? void?))] -> void?
;   Bomb contact sets only the impact cooldown.
(define (sound-note-bomb-hit! state slot #:trace [trace #f])
  ;; Bomb contact sets only the impact cooldown. The delayed pair is shared
  ;; with subsequent reaction requests and may be overwritten by them.
  (set-sound-impact! state 50)
  (sound-request! state 'interrupt #x11 #:source 'first-hit #:slot slot #:trace trace)
  (sound-queue-delayed! state #x11 #:trace trace))

; sound-note-floor! : sound? exact-integer? (integer-in 0 9) [#:trace (or/c #f (-> symbol? (or/c #f
;     byte?) (or/c #f symbol?) (or/c #f symbol?) (or/c #f exact-nonnegative-integer?)
;     exact-nonnegative-integer? exact-nonnegative-integer? exact-nonnegative-integer? void?))] ->
;     void?
;   Queues a bounce sound only for nonzero reflected velocity outside impact and deflection
;   suppression periods.
(define (sound-note-floor! state reflected-vy slot #:trace [trace #f])
  (cond [(and (not (zero? reflected-vy))
              (zero? (sound-deflection state)) (zero? (sound-impact state)))
         (set-sound-impact! state 10)
         (sound-request! state 'interrupt #x03 #:source 'floor #:slot slot #:trace trace)]
        [trace (note trace state 'suppressed (request #x03 'interrupt 'floor slot))]))

; sound-note-reaction-pose! : sound? byte? [#:trace (or/c #f (-> symbol? (or/c #f byte?) (or/c #f
;     symbol?) (or/c #f symbol?) (or/c #f exact-nonnegative-integer?) exact-nonnegative-integer?
;     exact-nonnegative-integer? exact-nonnegative-integer? void?))] -> void?
;   Schedules the appropriate cry three ticks after reaction pose $2E or $2A is observed.
(define (sound-note-reaction-pose! state pose #:trace [trace #f])
  (define id (case pose [(#x2e) #x0d] [(#x2a) #x0e] [else #f]))
  (when id
    (set-sound-delayed-id! state id)
    (set-sound-delay! state 3)
    (when trace (note trace state 'delayed (request id 'foreground 'reaction #f)))))

; sound-queue-delayed! : sound? (integer-in 0 17) [#:ticks exact-positive-integer?] [#:trace (or/c #f
;     (-> symbol? (or/c #f byte?) (or/c #f symbol?) (or/c #f symbol?) (or/c #f
;     exact-nonnegative-integer?) exact-nonnegative-integer? exact-nonnegative-integer?
;     exact-nonnegative-integer? void?))] -> void?
;   Replaces the delayed reaction request and sets how many services remain before it is queued.
(define (sound-queue-delayed! state id #:ticks [ticks 3] #:trace [trace #f])
  (set-sound-delayed-id! state id)
  (set-sound-delay! state ticks)
  (when trace (note trace state 'delayed (request id 'interrupt 'reaction #f))))

; sound-program : (or/c #f request?) exact-nonnegative-integer? exact-nonnegative-integer? byte? ->
;     (or/c #f effect-intent?)
;   Converts a promoted request into an effect intent with spawn-dependent pitch, tick and full Paula
;   volume, or returns #f.
(define (sound-program promoted spawned tick master-tick)
  (and promoted (effect-intent tick (request-id promoted) spawned
                               (effect-period spawned master-tick) 64)))
