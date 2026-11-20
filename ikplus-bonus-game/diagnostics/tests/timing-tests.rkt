#lang racket/base

;;; Diagnostics / Clock and Gap Boundary Tests

;; Exercises real clock and timing constructors without creating a window. Timing receives one
;; callback that reads a test-owned pause flag, so it needs no inert scene or input operations.
;; The original reset, bounded-ring and pause-exclusion assertions remain in place.
;;
;; Additional checks create two clocks and two timing monitors to verify that their accumulators,
;; generations and render histories belong to individual instances. Constructing one instance must
;; not read the pause callback or change another instance's state. Run with raco test.

(require rackunit
         "../../app/clock.rkt"
         "../timing.rkt")

; paused? : boolean?
;   Test-owned freeze flag read by the primary timing monitor.
(define paused? #f)

; clock : game-clock?
;   Real clock whose reset behavior is checked independently of a GUI timer.
(define clock (make-game-clock))

; timing : timing-monitor?
;   Real render-gap recorder observing the test pause flag.
(define timing (make-timing-monitor #:paused?-ref (lambda () paused?)))

(test-case "Clock reset discards pending catch-up time and changes its revision"
  ((game-clock-remainder-ms-set! clock) 123.0)
  (define before ((game-clock-clock-revision-ref clock)))
  ((game-clock-reset-clock! clock))
  (check-equal? ((game-clock-remainder-ms-ref clock)) 0.0)
  (check-equal? ((game-clock-clock-revision-ref clock)) (add1 before)))
(test-case "Gap ring is bounded and paused renders do not enter it"
  (define (render!)
    ((timing-monitor-record-render! timing) (current-inexact-monotonic-milliseconds)))
  (for ([_ (in-range 300)])
    (render!))
  (check-equal? ((timing-monitor-frame-gap-count-ref timing)) 256)
  (define-values (p95 maximum) ((timing-monitor-recent-frame-gap-stats timing)))
  (check-true (<= 0 p95 maximum))
  (set! paused? #t)
  (render!)
  (check-false ((timing-monitor-last-render-finished-ms-ref timing)))
  (check-equal? ((timing-monitor-frame-gap-count-ref timing)) 256)
  ((timing-monitor-reset-timing-diagnostics! timing))
  (check-equal? ((timing-monitor-frame-gap-count-ref timing)) 0)
  (define-values (empty-p95 empty-max) ((timing-monitor-recent-frame-gap-stats timing)))
  (check-false empty-p95)
  (check-false empty-max))

(test-case "Clocks keep independent accumulators and restart generations"
  (define other (make-game-clock))
  ((game-clock-remainder-ms-set! other) 17.5)
  (define before ((game-clock-clock-revision-ref other)))
  ((game-clock-reset-clock! clock))
  (check-equal? ((game-clock-remainder-ms-ref other)) 17.5)
  (check-equal? ((game-clock-clock-revision-ref other)) before)
  ((game-clock-reset-clock! other))
  (check-equal? ((game-clock-remainder-ms-ref other)) 0.0))

(test-case "Timing constructors defer callbacks and keep separate histories"
  (define calls 0)
  (define first
    (make-timing-monitor #:paused?-ref (lambda ()
                                         (set! calls (add1 calls))
                                         #f)))
  (define second (make-timing-monitor #:paused?-ref (lambda () #f)))
  (check-equal? calls 0)
  (for ([_ (in-range 4)])
    ((timing-monitor-record-render! first) (current-inexact-monotonic-milliseconds)))
  (check-true (positive? calls))
  (check-equal? ((timing-monitor-frame-gap-count-ref first)) 3)
  (check-equal? ((timing-monitor-frame-gap-count-ref second)) 0)
  ((timing-monitor-reset-timing-diagnostics! second))
  (check-equal? ((timing-monitor-frame-gap-count-ref first)) 3))
