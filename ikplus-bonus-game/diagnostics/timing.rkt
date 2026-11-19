#lang racket

;;; Diagnostics / Render Gaps and Catch-Up Metrics

;; Collects timing observations outside the game models so diagnostics do not become a source of
;; simulation time. The exported timing@ unit supplies timing^ for one window.
;;
;; Render gaps are monotonic millisecond intervals between completed unpaused callbacks, stored in a
;; bounded ring. Render duration and callback rate are separate measurements. Cumulative GC-time
;; differences count long gaps over 30 ms that coincide with collection; this is correlation, not
;; proof of causation. The service unit also updates maximum timer gap and extra catch-up tick/burst
;; counters through the signature.
;;
;; record-render! records a completed frame and excludes paused gaps. reset-timing-diagnostics!
;; clears history and GC baselines after restart. recent-frame-gap-stats returns retained p95/maximum
;; gaps or #f when absent, and format-milliseconds formats optional measurements for the window.

(require racket/list)
(require racket/unit
         "constants.rkt"
         "../app/interfaces.rkt"
         "../app/state-link.rkt")

(provide timing@)

; timing@ : unit?
;   Collects bounded frame-gap and catch-up measurements for one game window.
(define-unit timing@
  (import pause^)
  (export timing^)

  ; paused? : syntax
  ;   Shared access to the application freeze flag checked before simulation updates.
  (define-state-link paused? paused?-ref paused?-set!)

  ; last-render-ms : any/c
  ;   The elapsed milliseconds spent rendering the most recent frame.
  (define last-render-ms 0.0)

  ; frame-count : any/c
  ;   The number of completed render callbacks in the current FPS interval.
  (define frame-count 0)

  ; fps-start-ms : any/c
  ;   The monotonic start time of the current FPS measurement interval.
  (define fps-start-ms (current-inexact-monotonic-milliseconds))

  ; callback-rate : any/c
  ;   The measured rendering callbacks per second over the latest reporting interval.
  (define callback-rate 0.0)

  ; frame-gaps : vector?
  ;   Ring of elapsed milliseconds between completed unpaused render callbacks.
  (define frame-gaps (make-vector frame-gap-capacity 0.0))

  ; frame-gap-count : any/c
  ;   The number of valid samples in the bounded render-gap history.
  (define frame-gap-count 0)

  ; frame-gap-next : any/c
  ;   Ring-buffer index at which the next render gap will be stored.
  (define frame-gap-next 0)

  ; last-render-finished-ms : any/c
  ;   The previous running frame's monotonic completion time, or #f after a pause or reset.
  (define last-render-finished-ms #f)

  ; gc-baseline-ms : any/c
  ;   The cumulative GC time at the most recent diagnostics reset.
  (define gc-baseline-ms (current-gc-milliseconds))

  ; last-render-gc-ms : any/c
  ;   Cumulative GC time at the previous render, used to correlate long frame gaps with GC activity.
  (define last-render-gc-ms gc-baseline-ms)

  ; long-gaps-with-gc : any/c
  ;   The count of render gaps over 30 milliseconds during which cumulative GC time increased.
  (define long-gaps-with-gc 0)

  ; max-timer-gap-ms : any/c
  ;   The longest observed interval between game timer callbacks since diagnostics reset.
  (define max-timer-gap-ms 0.0)

  ; extra-catch-up-ticks : any/c
  ;   The number of simulation ticks executed beyond the first tick of a timer callback.
  (define extra-catch-up-ticks 0)

  ; catch-up-bursts : any/c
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
                                (vector-ref frame-gaps i)) <)]
               [p95-index (sub1 (inexact->exact
                                 (ceiling (* 0.95 frame-gap-count))))])
          (values (list-ref ordered p95-index) (last ordered)))))

  ; format-milliseconds : any/c -> any/c
  ;   Formats a present measurement to one decimal place, or n/a when it is unavailable.
  (define (format-milliseconds value)
    (if value (real->decimal-string value 1) "n/a"))

  ; record-render! : any/c -> void?
  ;   Records the finished frame and elapsed gap; paused frames do not enter the gap ring.
  (define (record-render! started)
    (define finished (current-inexact-monotonic-milliseconds))
    (define gc-now (current-gc-milliseconds))
    (when (and (not paused?) last-render-finished-ms)
      (define gap (max 0.0 (- finished last-render-finished-ms)))
      (vector-set! frame-gaps frame-gap-next gap)
      (set! frame-gap-next (modulo (add1 frame-gap-next) frame-gap-capacity))
      (set! frame-gap-count (min frame-gap-capacity (add1 frame-gap-count)))
      ;; A correlation, not proof that GC caused the long callback interval.
      (when (and (> gap 30.0) (> gc-now last-render-gc-ms))
        (set! long-gaps-with-gc (add1 long-gaps-with-gc))))
    ;; Explicit paused/manual frames are not samples of a running game.
    (set! last-render-finished-ms (and (not paused?) finished))
    (set! last-render-gc-ms gc-now)
    (set! last-render-ms (- finished started))
    (set! frame-count (add1 frame-count))
    (define elapsed (- finished fps-start-ms))
    (when (>= elapsed 1000.0)
      (set! callback-rate (/ (* 1000.0 frame-count) elapsed))
      (set! frame-count 0)
      (set! fps-start-ms finished)))

  ; last-render-ms-ref : -> any/c
  ;   Returns the elapsed milliseconds spent rendering the most recent frame.
  (define (last-render-ms-ref) last-render-ms)

  ; last-render-ms-set! : any/c -> void?
  ;   Replaces the elapsed milliseconds spent rendering the most recent frame.
  (define (last-render-ms-set! value) (set! last-render-ms value))

  ; frame-count-ref : -> any/c
  ;   Returns the number of completed render callbacks in the current FPS interval.
  (define (frame-count-ref) frame-count)

  ; frame-count-set! : any/c -> void?
  ;   Replaces the number of completed render callbacks in the current FPS interval.
  (define (frame-count-set! value) (set! frame-count value))

  ; fps-start-ms-ref : -> any/c
  ;   Returns the monotonic start time of the current FPS measurement interval.
  (define (fps-start-ms-ref) fps-start-ms)

  ; fps-start-ms-set! : any/c -> void?
  ;   Replaces the monotonic start time of the current FPS measurement interval.
  (define (fps-start-ms-set! value) (set! fps-start-ms value))

  ; callback-rate-ref : -> any/c
  ;   Returns the measured rendering callbacks per second over the latest reporting interval.
  (define (callback-rate-ref) callback-rate)

  ; callback-rate-set! : any/c -> void?
  ;   Replaces the measured rendering callbacks per second over the latest reporting interval.
  (define (callback-rate-set! value) (set! callback-rate value))

  ; frame-gap-count-ref : -> any/c
  ;   Returns the number of valid samples in the bounded render-gap history.
  (define (frame-gap-count-ref) frame-gap-count)

  ; frame-gap-count-set! : any/c -> void?
  ;   Replaces the number of valid samples in the bounded render-gap history.
  (define (frame-gap-count-set! value) (set! frame-gap-count value))

  ; last-render-finished-ms-ref : -> any/c
  ;   Returns the previous running frame's monotonic completion time, or #f after a pause or reset.
  (define (last-render-finished-ms-ref) last-render-finished-ms)

  ; last-render-finished-ms-set! : any/c -> void?
  ;   Replaces the previous running frame's monotonic completion time, or #f after a pause or reset.
  (define (last-render-finished-ms-set! value) (set! last-render-finished-ms value))

  ; gc-baseline-ms-ref : -> any/c
  ;   Returns the cumulative GC time at the most recent diagnostics reset.
  (define (gc-baseline-ms-ref) gc-baseline-ms)

  ; gc-baseline-ms-set! : any/c -> void?
  ;   Replaces the cumulative GC time at the most recent diagnostics reset.
  (define (gc-baseline-ms-set! value) (set! gc-baseline-ms value))

  ; long-gaps-with-gc-ref : -> any/c
  ;   Returns the count of render gaps over 30 milliseconds during which cumulative GC time increased.
  (define (long-gaps-with-gc-ref) long-gaps-with-gc)

  ; long-gaps-with-gc-set! : any/c -> void?
  ;   Replaces the count of render gaps over 30 milliseconds during which cumulative GC time
  ;   increased.
  (define (long-gaps-with-gc-set! value) (set! long-gaps-with-gc value))

  ; max-timer-gap-ms-ref : -> any/c
  ;   Returns the longest observed interval between game timer callbacks since diagnostics reset.
  (define (max-timer-gap-ms-ref) max-timer-gap-ms)

  ; max-timer-gap-ms-set! : any/c -> void?
  ;   Replaces the longest observed interval between game timer callbacks since diagnostics reset.
  (define (max-timer-gap-ms-set! value) (set! max-timer-gap-ms value))

  ; extra-catch-up-ticks-ref : -> any/c
  ;   Returns the number of simulation ticks executed beyond the first tick of a timer callback.
  (define (extra-catch-up-ticks-ref) extra-catch-up-ticks)

  ; extra-catch-up-ticks-set! : any/c -> void?
  ;   Replaces the number of simulation ticks executed beyond the first tick of a timer callback.
  (define (extra-catch-up-ticks-set! value) (set! extra-catch-up-ticks value))

  ; catch-up-bursts-ref : -> any/c
  ;   Returns the count of timer callbacks that executed more than one simulation tick.
  (define (catch-up-bursts-ref) catch-up-bursts)

  ; catch-up-bursts-set! : any/c -> void?
  ;   Replaces the count of timer callbacks that executed more than one simulation tick.
  (define (catch-up-bursts-set! value) (set! catch-up-bursts value)))
