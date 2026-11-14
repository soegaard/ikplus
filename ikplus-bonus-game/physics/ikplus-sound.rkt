#lang racket/base

(require "../audio/protocol.rkt" "../audio/sample-bank.rkt")

(provide make-sound-state sound-set-enabled! sound-enabled?
         (rename-out [sound? bonus-sound-state?])
         sound-impact sound-deflection sound-delay sound-delayed-id
         sound-promote! sound-promote-shield! sound-advance-services! sound-request!
         sound-note-shield! sound-note-first-hit! sound-note-later-hit!
         sound-note-floor! sound-note-reaction-pose! sound-note-bomb-hit! sound-program
         sound-queue-delayed!)

(struct sound (enabled? foreground interrupt delay delayed-id impact deflection)
  #:mutable)
(struct request (id context source slot) #:transparent)

(define (make-sound-state #:enabled? [enabled? #f])
  (sound enabled? #f #f 0 #f 0 0))

;; Desktop mute transitions discard pending playback and delayed cries.
(define (sound-set-enabled! state enabled?)
  (set-sound-enabled?! state enabled?)
  (set-sound-foreground! state #f)
  (set-sound-interrupt! state #f)
  (set-sound-delay! state 0)
  (set-sound-delayed-id! state #f))

;; Trace payload is captured at the point of the state change.
(define (note trace state phase req)
  (when trace
    (trace phase (and req (request-id req)) (and req (request-context req))
           (and req (request-source req)) (and req (request-slot req))
           (sound-impact state) (sound-deflection state) (sound-delay state))))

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
(define (sound-promote-shield! state #:trace [trace #f])
  (define pending (sound-interrupt state))
  (and pending (eq? (request-source pending) 'shield)
       (begin
         (set-sound-interrupt! state #f)
         (note trace state 'promoted pending)
         pending)))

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

(define (sound-note-shield! state kind slot #:trace [trace #f])
  (set-sound-deflection! state 30)
  (sound-request! state 'interrupt (if (= kind 7) #x0b #x0f)
                  #:source 'shield #:slot slot #:trace trace))

(define (sound-note-first-hit! state slot #:trace [trace #f])
  (set-sound-impact! state 50)
  (set-sound-deflection! state 50)
  (sound-request! state 'interrupt #x11 #:source 'first-hit #:slot slot #:trace trace))

(define (sound-note-later-hit! state slot #:trace [trace #f])
  (sound-request! state 'interrupt #x03 #:source 'later-hit #:slot slot #:trace trace))

(define (sound-note-bomb-hit! state slot #:trace [trace #f])
  ;; Bomb contact sets only the impact cooldown. The delayed pair is shared
  ;; with subsequent reaction requests and may be overwritten by them.
  (set-sound-impact! state 50)
  (sound-request! state 'interrupt #x11 #:source 'first-hit #:slot slot #:trace trace)
  (sound-queue-delayed! state #x11 #:trace trace))

(define (sound-note-floor! state reflected-vy slot #:trace [trace #f])
  (cond [(and (not (zero? reflected-vy))
              (zero? (sound-deflection state)) (zero? (sound-impact state)))
         (set-sound-impact! state 10)
         (sound-request! state 'interrupt #x03 #:source 'floor #:slot slot #:trace trace)]
        [trace (note trace state 'suppressed (request #x03 'interrupt 'floor slot))]))

(define (sound-note-reaction-pose! state pose #:trace [trace #f])
  (define id (case pose [(#x2e) #x0d] [(#x2a) #x0e] [else #f]))
  (when id
    (set-sound-delayed-id! state id)
    (set-sound-delay! state 3)
    (when trace (note trace state 'delayed (request id 'foreground 'reaction #f)))))

(define (sound-queue-delayed! state id #:ticks [ticks 3] #:trace [trace #f])
  (set-sound-delayed-id! state id)
  (set-sound-delay! state ticks)
  (when trace (note trace state 'delayed (request id 'interrupt 'reaction #f))))

(define (sound-program promoted spawned tick master-tick)
  (and promoted (effect-intent tick (request-id promoted) spawned
                               (effect-period spawned master-tick) 64)))
