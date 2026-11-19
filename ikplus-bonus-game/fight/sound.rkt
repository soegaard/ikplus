#lang racket/base

;;; Fight / Pose Effects and Request Priority

;; Converts fight pose changes and delayed reactions into original sound-effect intents. It performs
;; game-side selection and arbitration; the audio worker later renders the selected sample.
;;
;; fight-sound-state tracks prior poses, a delayed-effect timer and separate foreground/service
;; request slots. Each request carries effect ID, priority lane, diagnostic source and optional
;; fighter slot. The original pose matrix distinguishes ordinary actions, dealt hits and received
;; hits. Scanning order and overwrites matter because only the highest-priority queued request is
;; promoted.
;;
;; make-fight-sound creates cleared tracking state. dispatch-pose-sounds! examines changed poses;
;; pose-sound-selection exposes the table lookup. fight-sound-request! queues an effect,
;; fight-delay-step! services a follow-up timer, and fight-promote-sound! removes the winning request
;; and supplies its original randomized period in an effect-intent.

(require "../audio/protocol.rkt" "bank.rkt" "../game/number.rkt" "random.rkt" "state.rkt")

(provide make-fight-sound fight-sound-request! fight-promote-sound!
         fight-delay-step! dispatch-pose-sounds! pose-sound-selection)

; pose-sound-selection : fight-bank? byte? byte? byte? boolean? -> (values (or/c #f byte?) (or/c #f
;     (integer-in 1 127)) (or/c #f byte?))
;   Looks up immediate and delayed sound IDs for a pose according to attack flags and whether it dealt
;   or received a hit.
(define (pose-sound-selection bank pose flags hit hit-this-pass?)
  (define matrix (bank-bytes bank 'pose-sound))
  (define (column n row) (bytes-ref matrix (+ (* 17 n) row)))
  (define row (for/first ([i (in-range 17)] #:when (= pose (column 0 i))) i))
  (define source
    (cond [hit-this-pass? 4] [(positive? hit) 7]
          [(flag? flags #x4d) 1] [else #f]))
  (if (and row source)
      (let ([id (column source row)]
            [delay (if (= source 7) 0 (s8 (column (add1 source) row)))])
        (values (and (not (negative? (s8 id))) id)
                (and (positive? delay) delay)
                (and (positive? delay) (column (+ source 2) row))))
      (values #f #f #f)))

(struct request (id lane source slot) #:transparent)
;; id : exact-nonnegative-integer?
;;   Original effect ID queued for playback, restricted to the supported range 0 through 17.
;; lane : symbol?
;;   Priority source: foreground animation or service-tick processing.
;; source : symbol?
;;   Diagnostic reason for the request, such as pose, delayed reaction or restart.
;; slot : (or/c #f exact-nonnegative-integer?)
;;   Fighter slot associated with the request, or #f for a scene-wide sound.

; make-fight-sound : [boolean?] -> fight-sound-state?
;   Creates cleared request slots, pose-change tracking and a delayed-sound timer with the requested
;   enable state.
(define (make-fight-sound [enabled? #t])
  (fight-sound-state enabled? (make-vector 3 0) #f #f 0 #f))

; sound-event : fight-state? symbol? request? -> void?
;   Sends a sound-request lifecycle event and current delay to the fight's optional trace sink.
(define (sound-event state phase req)
  (define sink (fight-state-event-sink state))
  (when sink
    (sink 'sound (list phase (request-id req) (request-lane req)
                       (request-source req) (request-slot req)
                       (fight-sound-state-delay (fight-state-sound state))))))

; fight-sound-request! : fight-state? (or/c 'foreground 'service) byte? symbol? [(or/c #f (integer-in
;     0 2))] -> void?
;   Queues a supported effect in its priority lane, recording any overwritten request.
(define (fight-sound-request! state lane id source [slot #f])
  (define snd (fight-state-sound state))
  (define masked (bitwise-and id 31))
  (when (and (fight-sound-state-enabled? snd) (< masked 18))
    (define foreground? (eq? lane 'foreground))
    (define pending
      (if foreground? (fight-sound-state-foreground snd) (fight-sound-state-service snd)))
    (define req (request masked lane source slot))
    (when pending (sound-event state 'overwritten pending))
    ((if foreground? set-fight-sound-state-foreground! set-fight-sound-state-service!) snd req)
    (sound-event state 'requested req)))

; fight-promote-sound! : fight-state? -> (or/c #f effect-intent?)
;   Removes the highest-priority pending request and creates a full-volume effect intent with the
;   original randomized period.
(define (fight-promote-sound! state)
  (define snd (fight-state-sound state))
  (define foreground (fight-sound-state-foreground snd))
  (define req (or foreground (fight-sound-state-service snd)))
  (and req
       (let ([rng (fight-state-random state)])
         ((if foreground set-fight-sound-state-foreground! set-fight-sound-state-service!) snd #f)
         (sound-event state 'promoted req)
         ;; One virtual programming pass per promoted request. The device and
         ;; render callback cannot change the fight's random draw order.
         (define period (+ 314 (bitwise-and (random-byte! rng) 63)
                           (bitwise-and (random-byte! rng) 15)))
         (effect-intent (fight-state-tick state) (request-id req) 0 period 64))))

; fight-delay-step! : fight-state? -> void?
;   Decrements the delayed-effect timer and queues its sound when it reaches zero.
(define (fight-delay-step! state)
  (define snd (fight-state-sound state))
  (when (positive? (fight-sound-state-delay snd))
    (define delay (sub1 (fight-sound-state-delay snd)))
    (set-fight-sound-state-delay! snd delay)
    (when (zero? delay)
      (fight-sound-request! state 'service (fight-sound-state-delayed-id snd) 'delayed))))

; dispatch-pose-sounds! : fight-state? -> void?
;   Scans changed fighter poses in original slot order, selecting an immediate sound and any delayed
;   follow-up from the pose matrix.
(define (dispatch-pose-sounds! state)
  (define snd (fight-state-sound state))
  (when (fight-sound-state-enabled? snd)
    (define matrix (bank-bytes (fight-state-bank state) 'pose-sound))
    (define immediate #f)
    (define immediate-slot #f)
    (define (column n row) (bytes-ref matrix (+ (* 17 n) row)))
    (for ([slot (in-range 2 -1 -1)])
      (define f (fighter-at state slot))
      (define previous (fight-sound-state-previous-poses snd))
      (define pose (fighter-pose f))
      (unless (= pose (vector-ref previous slot))
        (vector-set! previous slot pose)
        (define row (for/first ([i (in-range 17)] #:when (= pose (column 0 i))) i))
        (define source
          (cond [(fighter-hit-this-pass? f) 4]
                [(positive? (fighter-hit f)) 7]
                [(flag? (fighter-flags f) #x4d) 1]
                [else #f]))
        (when (and row source)
          (define id (column source row))
          (unless (negative? (s8 id))
            (set! immediate id)
            (set! immediate-slot slot))
          (unless (= source 7)
            (define delay (s8 (column (add1 source) row)))
            (when (positive? delay)
              (set-fight-sound-state-delay! snd delay)
              (set-fight-sound-state-delayed-id! snd (column (+ source 2) row)))))))
    (when immediate (fight-sound-request! state 'foreground immediate 'pose immediate-slot))))
