#lang racket/base

;;; Fight / Sound
;; Fight sound requests, priority and promotion.

(require "../audio/protocol.rkt" "bank.rkt" "../game/number.rkt" "random.rkt" "state.rkt")

(provide make-fight-sound fight-sound-request! fight-promote-sound!
         fight-delay-step! dispatch-pose-sounds! pose-sound-selection)

; pose-sound-selection : any/c any/c any/c any/c boolean? -> (or/c (values any/c any/c any/c)
;     (values boolean? boolean? boolean?))
;   Returns pose sound selection for the supplied state or lookup arguments.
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
;;   Id retained by the request record.
;; lane : symbol?
;;   Lane retained by the request record.
;; source : symbol?
;;   Source retained by the request record.
;; slot : (or/c #f exact-nonnegative-integer?)
;;   Slot retained by the request record.

; make-fight-sound : [boolean?] -> fight-sound-state?
;   Creates fight sound for the supplied arguments.
(define (make-fight-sound [enabled? #t])
  (fight-sound-state enabled? (make-vector 3 0) #f #f 0 #f))

; sound-event : any/c any/c any/c -> void?
;   Returns sound event for the supplied state or lookup arguments.
(define (sound-event state phase req)
  (define sink (fight-state-event-sink state))
  (when sink
    (sink 'sound (list phase (request-id req) (request-lane req)
                       (request-source req) (request-slot req)
                       (fight-sound-state-delay (fight-state-sound state))))))

; fight-sound-request! : any/c any/c any/c any/c [any/c] -> void?
;   Applies fight sound request to the supplied mutable state.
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

; fight-promote-sound! : any/c -> any/c
;   Applies fight promote sound to the supplied mutable state.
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

; fight-delay-step! : any/c -> void?
;   Applies fight delay step to the supplied mutable state.
(define (fight-delay-step! state)
  (define snd (fight-state-sound state))
  (when (positive? (fight-sound-state-delay snd))
    (define delay (sub1 (fight-sound-state-delay snd)))
    (set-fight-sound-state-delay! snd delay)
    (when (zero? delay)
      (fight-sound-request! state 'service (fight-sound-state-delayed-id snd) 'delayed))))

; dispatch-pose-sounds! : any/c -> void?
;   Applies dispatch pose sounds to the supplied mutable state.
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
