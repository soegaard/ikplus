#lang racket

;;; Application / Elapsed-Time Accumulator

;; Owns the timing state used by the GUI timer to turn irregular callbacks into 20 ms simulation
;; services. make-game-clock returns operations over a fresh elapsed-time accumulator and revision
;; counter; it does not create or run the timer.
;;
;; previous-ms is a monotonic timestamp, remainder-ms is elapsed time not yet consumed by whole
;; simulation ticks, and clock-revision identifies the current timing generation. A restart or scene
;; change must invalidate a catch-up batch already in progress, otherwise that batch could advance the
;; new scene using elapsed time from the old one.
;;
;; reset-clock! clears the remainder, samples a fresh timestamp and increments the revision together.
;; The exported getter/setter pairs let service.rkt accumulate and consume time while checking that
;; its saved revision is still current.

(provide make-game-clock
         (struct-out game-clock))

(struct game-clock
        (clock-revision-ref previous-ms-ref
                            previous-ms-set!
                            remainder-ms-ref
                            remainder-ms-set!
                            reset-clock!)
  #:transparent)
;; clock-revision-ref : (-> exact-nonnegative-integer?)
;;   Returns the generation checked by the current catch-up batch.
;; previous-ms-ref : (-> real?)
;;   Returns the last timer timestamp in monotonic milliseconds.
;; previous-ms-set! : (-> real? void?)
;;   Records the monotonic timestamp used by the next timer delta.
;; remainder-ms-ref : (-> real?)
;;   Returns the elapsed milliseconds still awaiting simulation service.
;; remainder-ms-set! : (-> real? void?)
;;   Updates the accumulator after elapsed time is added or ticks are consumed.
;; reset-clock! : (-> void?)
;;   Discards elapsed catch-up time and increments the revision used to invalidate an old timer pass.

; make-game-clock : -> game-clock?
;   Creates an independent elapsed-time accumulator and restart generation for one game timer.
(define (make-game-clock)

  ; remainder-ms : real?
  ;   Carries elapsed milliseconds not yet consumed by a 20 ms simulation tick.
  (define remainder-ms 0.0)

  ; previous-ms : real?
  ;   Stores the monotonic timestamp of the previous timer callback in milliseconds.
  (define previous-ms (current-inexact-monotonic-milliseconds))

  ; clock-revision : exact-nonnegative-integer?
  ;   Identifies the current clock generation so an old catch-up batch cannot step a restarted
  ;   scene.
  (define clock-revision 0)

  ; reset-clock! : -> void?
  ;   Discards elapsed catch-up time and increments the revision used to invalidate an old timer
  ;   pass.
  (define (reset-clock!)
    (set! clock-revision (add1 clock-revision))
    (set! remainder-ms 0.0)
    (set! previous-ms (current-inexact-monotonic-milliseconds)))

  ; remainder-ms-ref : -> real?
  ;   Returns the elapsed milliseconds still awaiting simulation service.
  (define (remainder-ms-ref)
    remainder-ms)

  ; remainder-ms-set! : real? -> void?
  ;   Updates the accumulator after elapsed time is added or ticks are consumed.
  (define (remainder-ms-set! value)
    (set! remainder-ms value))

  ; previous-ms-ref : -> real?
  ;   Returns the last timer timestamp in monotonic milliseconds.
  (define (previous-ms-ref)
    previous-ms)

  ; previous-ms-set! : real? -> void?
  ;   Records the monotonic timestamp used by the next timer delta.
  (define (previous-ms-set! value)
    (set! previous-ms value))

  ; clock-revision-ref : -> exact-nonnegative-integer?
  ;   Returns the generation checked by the current catch-up batch.
  (define (clock-revision-ref)
    clock-revision)

  (game-clock clock-revision-ref
              previous-ms-ref
              previous-ms-set!
              remainder-ms-ref
              remainder-ms-set!
              reset-clock!))
