#lang racket

;;; App / Clock
;; Owns the elapsed-time accumulator and revision used to discard stale catch-up work.

(require racket/unit
         "interfaces.rkt")

(provide clock@)

; clock@ : unit?
;   Maintains the elapsed-time accumulator and restart generation for one game timer.
(define-unit clock@
  (import)
  (export clock^)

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
  (define (remainder-ms-ref) remainder-ms)

  ; remainder-ms-set! : real? -> void?
  ;   Updates the accumulator after elapsed time is added or ticks are consumed.
  (define (remainder-ms-set! value) (set! remainder-ms value))

  ; previous-ms-ref : -> real?
  ;   Returns the last timer timestamp in monotonic milliseconds.
  (define (previous-ms-ref) previous-ms)

  ; previous-ms-set! : real? -> void?
  ;   Records the monotonic timestamp used by the next timer delta.
  (define (previous-ms-set! value) (set! previous-ms value))

  ; clock-revision-ref : -> exact-nonnegative-integer?
  ;   Returns the generation checked by the current catch-up batch.
  (define (clock-revision-ref) clock-revision)

  ; clock-revision-set! : exact-nonnegative-integer? -> void?
  ;   Replaces the generation; normal restarts use reset-clock! to change all clock state together.
  (define (clock-revision-set! value) (set! clock-revision value)))
