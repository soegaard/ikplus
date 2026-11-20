#lang racket

;;; Diagnostics / Render Gaps and Catch-Up Metrics

;; Collects timing observations outside the game models so diagnostics do not become a source of
;; simulation time. make-timing-monitor creates a private bounded history and returns operations for
;; recording, resetting and reading measurements. Its sole dependency is a query for the current pause
;; state.
;;
;; Render gaps are monotonic millisecond intervals between completed unpaused callbacks, stored in a
;; bounded ring. Render duration and callback rate are separate measurements. Cumulative GC-time
;; differences count long gaps over 30 ms that coincide with collection; this is correlation, not
;; proof of causation. The service controller also updates maximum timer gap and extra catch-up
;; tick/burst counters through the operation record.
;;
;; record-render! records a completed frame and excludes paused gaps. reset-timing-diagnostics! clears
;; history and GC baselines after restart. recent-frame-gap-stats returns retained p95/maximum gaps or
;; #f when absent, and format-milliseconds formats optional measurements for the window.

(require racket/list)
(require "constants.rkt")

(provide make-timing-monitor
         (struct-out timing-monitor))

(struct timing-monitor
        (callback-rate-ref callback-rate-set!
                           catch-up-bursts-ref
                           catch-up-bursts-set!
                           extra-catch-up-ticks-ref
                           extra-catch-up-ticks-set!
                           format-milliseconds
                           fps-start-ms-set!
                           frame-count-set!
                           frame-gap-count-ref
                           gc-baseline-ms-ref
                           last-render-finished-ms-ref
                           last-render-finished-ms-set!
                           last-render-ms-ref
                           long-gaps-with-gc-ref
                           max-timer-gap-ms-ref
                           max-timer-gap-ms-set!
                           recent-frame-gap-stats
                           record-render!
                           reset-timing-diagnostics!)
  #:transparent)
;; callback-rate-ref : (-> real?)
;;   Returns the measured rendering callbacks per second over the latest reporting interval.
;; callback-rate-set! : (-> real? void?)
;;   Replaces the measured rendering callbacks per second over the latest reporting interval.
;; catch-up-bursts-ref : (-> exact-nonnegative-integer?)
;;   Returns the count of timer callbacks that executed more than one simulation tick.
;; catch-up-bursts-set! : (-> exact-nonnegative-integer? void?)
;;   Replaces the count of timer callbacks that executed more than one simulation tick.
;; extra-catch-up-ticks-ref : (-> exact-nonnegative-integer?)
;;   Returns the number of simulation ticks executed beyond the first tick of a timer callback.
;; extra-catch-up-ticks-set! : (-> exact-nonnegative-integer? void?)
;;   Replaces the number of simulation ticks executed beyond the first tick of a timer callback.
;; format-milliseconds : (-> (or/c #f real?) string?)
;;   Formats a present measurement to one decimal place, or n/a when it is unavailable.
;; fps-start-ms-set! : (-> real? void?)
;;   Replaces the monotonic start time of the current FPS measurement interval.
;; frame-count-set! : (-> exact-nonnegative-integer? void?)
;;   Replaces the number of completed render callbacks in the current FPS interval.
;; frame-gap-count-ref : (-> exact-nonnegative-integer?)
;;   Returns the number of valid samples in the bounded render-gap history.
;; gc-baseline-ms-ref : (-> exact-nonnegative-integer?)
;;   Returns the cumulative GC time at the most recent diagnostics reset.
;; last-render-finished-ms-ref : (-> (or/c #f real?))
;;   Returns the previous running frame's monotonic completion time, or #f after a pause or reset.
;; last-render-finished-ms-set! : (-> (or/c #f real?) void?)
;;   Replaces the previous running frame's monotonic completion time, or #f after a pause or reset.
;; last-render-ms-ref : (-> real?)
;;   Returns the elapsed milliseconds spent rendering the most recent frame.
;; long-gaps-with-gc-ref : (-> exact-nonnegative-integer?)
;;   Returns the count of render gaps over 30 milliseconds during which cumulative GC time increased.
;; max-timer-gap-ms-ref : (-> real?)
;;   Returns the longest observed interval between game timer callbacks since diagnostics reset.
;; max-timer-gap-ms-set! : (-> real? void?)
;;   Replaces the longest observed interval between game timer callbacks since diagnostics reset.
;; recent-frame-gap-stats : (-> (values (or/c #f real?) (or/c #f real?)))
;;   Returns the 95th percentile and maximum retained gap in milliseconds, or two #f values.
;; record-render! : (-> real? void?)
;;   Records the finished frame and elapsed gap; paused frames do not enter the gap ring.
;; reset-timing-diagnostics! : (-> void?)
;;   Clears frame-gap and catch-up measurements so restart GC is excluded from gameplay data.

; make-timing-monitor : #:paused?-ref (-> boolean?) -> timing-monitor?
;   Creates a bounded measurement history whose frame-gap sampling consults the pause query.
(define (make-timing-monitor #:paused?-ref paused?-ref)

  ; last-render-ms : real?
  ;   The elapsed milliseconds spent rendering the most recent frame.
  (define last-render-ms 0.0)

  ; frame-count : exact-nonnegative-integer?
  ;   The number of completed render callbacks in the current FPS interval.
  (define frame-count 0)

  ; fps-start-ms : real?
  ;   The monotonic start time of the current FPS measurement interval.
  (define fps-start-ms (current-inexact-monotonic-milliseconds))

  ; callback-rate : real?
  ;   The measured rendering callbacks per second over the latest reporting interval.
  (define callback-rate 0.0)

  ; frame-gaps : (vectorof real?)
  ;   Ring of elapsed milliseconds between completed unpaused render callbacks.
  (define frame-gaps (make-vector frame-gap-capacity 0.0))

  ; frame-gap-count : exact-nonnegative-integer?
  ;   The number of valid samples in the bounded render-gap history.
  (define frame-gap-count 0)

  ; frame-gap-next : exact-nonnegative-integer?
  ;   Ring-buffer index at which the next render gap will be stored.
  (define frame-gap-next 0)

  ; last-render-finished-ms : (or/c #f real?)
  ;   The previous running frame's monotonic completion time, or #f after a pause or reset.
  (define last-render-finished-ms #f)

  ; gc-baseline-ms : exact-nonnegative-integer?
  ;   The cumulative GC time at the most recent diagnostics reset.
  (define gc-baseline-ms (current-gc-milliseconds))

  ; last-render-gc-ms : exact-nonnegative-integer?
  ;   Cumulative GC time at the previous render, used to correlate long frame gaps with GC activity.
  (define last-render-gc-ms gc-baseline-ms)

  ; long-gaps-with-gc : exact-nonnegative-integer?
  ;   The count of render gaps over 30 milliseconds during which cumulative GC time increased.
  (define long-gaps-with-gc 0)

  ; max-timer-gap-ms : real?
  ;   The longest observed interval between game timer callbacks since diagnostics reset.
  (define max-timer-gap-ms 0.0)

  ; extra-catch-up-ticks : exact-nonnegative-integer?
  ;   The number of simulation ticks executed beyond the first tick of a timer callback.
  (define extra-catch-up-ticks 0)

  ; catch-up-bursts : exact-nonnegative-integer?
  ;   The count of timer callbacks that executed more than one simulation tick.
  (define catch-up-bursts 0)

  ; reset-timing-diagnostics! : -> void?
  ;   Clears frame-gap and catch-up measurements so restart GC is excluded from gameplay data.
  (define (reset-timing-diagnostics!)
    ;; The explicit full GC on R is not an in-gameplay timing outlier.
    (set! frame-gap-count 0)
    (set! frame-gap-next 0)
    (set! last-render-finished-ms #f)
    (set! gc-baseline-ms (current-gc-milliseconds))
    (set! last-render-gc-ms gc-baseline-ms)
    (set! long-gaps-with-gc 0)
    (set! max-timer-gap-ms 0.0)
    (set! extra-catch-up-ticks 0)
    (set! catch-up-bursts 0))

  ; recent-frame-gap-stats : -> (values (or/c #f real?) (or/c #f real?))
  ;   Returns the 95th percentile and maximum retained gap in milliseconds, or two #f values.
  (define (recent-frame-gap-stats)
    (if (zero? frame-gap-count)
        (values #f #f)
        (let* ([ordered (sort (for/list ([i (in-range frame-gap-count)])
                                (vector-ref frame-gaps i))
                              <)]
               [p95-index (sub1 (inexact->exact (ceiling (* 0.95 frame-gap-count))))])
          (values (list-ref ordered p95-index) (last ordered)))))

  ; format-milliseconds : (or/c #f real?) -> string?
  ;   Formats a present measurement to one decimal place, or n/a when it is unavailable.
  (define (format-milliseconds value)
    (if value
        (real->decimal-string value 1)
        "n/a"))

  ; record-render! : real? -> void?
  ;   Records the finished frame and elapsed gap; paused frames do not enter the gap ring.
  (define (record-render! started)
    (define finished (current-inexact-monotonic-milliseconds))
    (define gc-now (current-gc-milliseconds))
    (when (and (not (paused?-ref)) last-render-finished-ms)
      (define gap (max 0.0 (- finished last-render-finished-ms)))
      (vector-set! frame-gaps frame-gap-next gap)
      (set! frame-gap-next (modulo (add1 frame-gap-next) frame-gap-capacity))
      (set! frame-gap-count (min frame-gap-capacity (add1 frame-gap-count)))
      ;; A correlation, not proof that GC caused the long callback interval.
      (when (and (> gap 30.0) (> gc-now last-render-gc-ms))
        (set! long-gaps-with-gc (add1 long-gaps-with-gc))))
    ;; Explicit paused/manual frames are not samples of a running game.
    (set! last-render-finished-ms (and (not (paused?-ref)) finished))
    (set! last-render-gc-ms gc-now)
    (set! last-render-ms (- finished started))
    (set! frame-count (add1 frame-count))
    (define elapsed (- finished fps-start-ms))
    (when (>= elapsed 1000.0)
      (set! callback-rate (/ (* 1000.0 frame-count) elapsed))
      (set! frame-count 0)
      (set! fps-start-ms finished)))

  ; last-render-ms-ref : -> real?
  ;   Returns the elapsed milliseconds spent rendering the most recent frame.
  (define (last-render-ms-ref)
    last-render-ms)

  ; frame-count-set! : exact-nonnegative-integer? -> void?
  ;   Replaces the number of completed render callbacks in the current FPS interval.
  (define (frame-count-set! value)
    (set! frame-count value))

  ; fps-start-ms-set! : real? -> void?
  ;   Replaces the monotonic start time of the current FPS measurement interval.
  (define (fps-start-ms-set! value)
    (set! fps-start-ms value))

  ; callback-rate-ref : -> real?
  ;   Returns the measured rendering callbacks per second over the latest reporting interval.
  (define (callback-rate-ref)
    callback-rate)

  ; callback-rate-set! : real? -> void?
  ;   Replaces the measured rendering callbacks per second over the latest reporting interval.
  (define (callback-rate-set! value)
    (set! callback-rate value))

  ; frame-gap-count-ref : -> exact-nonnegative-integer?
  ;   Returns the number of valid samples in the bounded render-gap history.
  (define (frame-gap-count-ref)
    frame-gap-count)

  ; last-render-finished-ms-ref : -> (or/c #f real?)
  ;   Returns the previous running frame's monotonic completion time, or #f after a pause or reset.
  (define (last-render-finished-ms-ref)
    last-render-finished-ms)

  ; last-render-finished-ms-set! : (or/c #f real?) -> void?
  ;   Replaces the previous running frame's monotonic completion time, or #f after a pause or reset.
  (define (last-render-finished-ms-set! value)
    (set! last-render-finished-ms value))

  ; gc-baseline-ms-ref : -> exact-nonnegative-integer?
  ;   Returns the cumulative GC time at the most recent diagnostics reset.
  (define (gc-baseline-ms-ref)
    gc-baseline-ms)

  ; long-gaps-with-gc-ref : -> exact-nonnegative-integer?
  ;   Returns the count of render gaps over 30 milliseconds during which cumulative GC time increased.
  (define (long-gaps-with-gc-ref)
    long-gaps-with-gc)

  ; max-timer-gap-ms-ref : -> real?
  ;   Returns the longest observed interval between game timer callbacks since diagnostics reset.
  (define (max-timer-gap-ms-ref)
    max-timer-gap-ms)

  ; max-timer-gap-ms-set! : real? -> void?
  ;   Replaces the longest observed interval between game timer callbacks since diagnostics reset.
  (define (max-timer-gap-ms-set! value)
    (set! max-timer-gap-ms value))

  ; extra-catch-up-ticks-ref : -> exact-nonnegative-integer?
  ;   Returns the number of simulation ticks executed beyond the first tick of a timer callback.
  (define (extra-catch-up-ticks-ref)
    extra-catch-up-ticks)

  ; extra-catch-up-ticks-set! : exact-nonnegative-integer? -> void?
  ;   Replaces the number of simulation ticks executed beyond the first tick of a timer callback.
  (define (extra-catch-up-ticks-set! value)
    (set! extra-catch-up-ticks value))

  ; catch-up-bursts-ref : -> exact-nonnegative-integer?
  ;   Returns the count of timer callbacks that executed more than one simulation tick.
  (define (catch-up-bursts-ref)
    catch-up-bursts)

  ; catch-up-bursts-set! : exact-nonnegative-integer? -> void?
  ;   Replaces the count of timer callbacks that executed more than one simulation tick.
  (define (catch-up-bursts-set! value)
    (set! catch-up-bursts value))
  (timing-monitor callback-rate-ref
                  callback-rate-set!
                  catch-up-bursts-ref
                  catch-up-bursts-set!
                  extra-catch-up-ticks-ref
                  extra-catch-up-ticks-set!
                  format-milliseconds
                  fps-start-ms-set!
                  frame-count-set!
                  frame-gap-count-ref
                  gc-baseline-ms-ref
                  last-render-finished-ms-ref
                  last-render-finished-ms-set!
                  last-render-ms-ref
                  long-gaps-with-gc-ref
                  max-timer-gap-ms-ref
                  max-timer-gap-ms-set!
                  recent-frame-gap-stats
                  record-render!
                  reset-timing-diagnostics!))
