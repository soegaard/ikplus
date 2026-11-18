#lang racket

;;; Diagnostics / Timing
;; Records bounded frame gaps, timer catch-up and GC correlation outside the model.

(require racket/list)
(require racket/unit
         "constants.rkt"
         "../app/interfaces.rkt"
         "../app/state-link.rkt")

(provide timing@)

; timing@ : unit?
;   Owns timing state and callbacks for one application instance.
(define-unit timing@
  (import pause^)
  (export timing^)

  ; paused? : syntax
  ;   Reads and writes paused through its owning component; introduces no copied state.
  (define-state-link paused? paused?-ref paused?-set!)

  ; last-render-ms : any/c
  ;   Holds last render ms for the operations in this module.
  (define last-render-ms 0.0)

  ; frame-count : any/c
  ;   Defines frame count in the representation used by this module.
  (define frame-count 0)

  ; fps-start-ms : any/c
  ;   Holds fps start ms for the operations in this module.
  (define fps-start-ms (current-inexact-monotonic-milliseconds))

  ; callback-rate : any/c
  ;   Holds callback rate for the operations in this module.
  (define callback-rate 0.0)

  ; frame-gaps : vector?
  ;   Holds frame gaps for the operations in this module.
  (define frame-gaps (make-vector frame-gap-capacity 0.0))

  ; frame-gap-count : any/c
  ;   Defines frame gap count in the representation used by this module.
  (define frame-gap-count 0)

  ; frame-gap-next : any/c
  ;   Defines frame gap next in the representation used by this module.
  (define frame-gap-next 0)

  ; last-render-finished-ms : any/c
  ;   Initializes last render finished ms before this component begins servicing events.
  (define last-render-finished-ms #f)

  ; gc-baseline-ms : any/c
  ;   Holds gc baseline ms for the operations in this module.
  (define gc-baseline-ms (current-gc-milliseconds))

  ; last-render-gc-ms : any/c
  ;   Holds last render gc ms for the operations in this module.
  (define last-render-gc-ms gc-baseline-ms)

  ; long-gaps-with-gc : any/c
  ;   Defines long gaps with gc in the representation used by this module.
  (define long-gaps-with-gc 0)

  ; max-timer-gap-ms : any/c
  ;   Holds max timer gap ms for the operations in this module.
  (define max-timer-gap-ms 0.0)

  ; extra-catch-up-ticks : any/c
  ;   Defines extra catch up ticks in the representation used by this module.
  (define extra-catch-up-ticks 0)

  ; catch-up-bursts : any/c
  ;   Defines catch up bursts in the representation used by this module.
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
  ;   Returns format milliseconds for the supplied state or lookup arguments.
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
  ;   Reads the current last render ms from this component.
  (define (last-render-ms-ref) last-render-ms)

  ; last-render-ms-set! : any/c -> void?
  ;   Replaces this component’s last render ms with the supplied value.
  (define (last-render-ms-set! value) (set! last-render-ms value))

  ; frame-count-ref : -> any/c
  ;   Reads the current frame count from this component.
  (define (frame-count-ref) frame-count)

  ; frame-count-set! : any/c -> void?
  ;   Replaces this component’s frame count with the supplied value.
  (define (frame-count-set! value) (set! frame-count value))

  ; fps-start-ms-ref : -> any/c
  ;   Reads the current fps start ms from this component.
  (define (fps-start-ms-ref) fps-start-ms)

  ; fps-start-ms-set! : any/c -> void?
  ;   Replaces this component’s fps start ms with the supplied value.
  (define (fps-start-ms-set! value) (set! fps-start-ms value))

  ; callback-rate-ref : -> any/c
  ;   Reads the current callback rate from this component.
  (define (callback-rate-ref) callback-rate)

  ; callback-rate-set! : any/c -> void?
  ;   Replaces this component’s callback rate with the supplied value.
  (define (callback-rate-set! value) (set! callback-rate value))

  ; frame-gap-count-ref : -> any/c
  ;   Reads the current frame gap count from this component.
  (define (frame-gap-count-ref) frame-gap-count)

  ; frame-gap-count-set! : any/c -> void?
  ;   Replaces this component’s frame gap count with the supplied value.
  (define (frame-gap-count-set! value) (set! frame-gap-count value))

  ; last-render-finished-ms-ref : -> any/c
  ;   Reads the current last render finished ms from this component.
  (define (last-render-finished-ms-ref) last-render-finished-ms)

  ; last-render-finished-ms-set! : any/c -> void?
  ;   Replaces this component’s last render finished ms with the supplied value.
  (define (last-render-finished-ms-set! value) (set! last-render-finished-ms value))

  ; gc-baseline-ms-ref : -> any/c
  ;   Reads the current gc baseline ms from this component.
  (define (gc-baseline-ms-ref) gc-baseline-ms)

  ; gc-baseline-ms-set! : any/c -> void?
  ;   Replaces this component’s gc baseline ms with the supplied value.
  (define (gc-baseline-ms-set! value) (set! gc-baseline-ms value))

  ; long-gaps-with-gc-ref : -> any/c
  ;   Reads the current long gaps with gc from this component.
  (define (long-gaps-with-gc-ref) long-gaps-with-gc)

  ; long-gaps-with-gc-set! : any/c -> void?
  ;   Replaces this component’s long gaps with gc with the supplied value.
  (define (long-gaps-with-gc-set! value) (set! long-gaps-with-gc value))

  ; max-timer-gap-ms-ref : -> any/c
  ;   Reads the current max timer gap ms from this component.
  (define (max-timer-gap-ms-ref) max-timer-gap-ms)

  ; max-timer-gap-ms-set! : any/c -> void?
  ;   Replaces this component’s max timer gap ms with the supplied value.
  (define (max-timer-gap-ms-set! value) (set! max-timer-gap-ms value))

  ; extra-catch-up-ticks-ref : -> any/c
  ;   Reads the current extra catch up ticks from this component.
  (define (extra-catch-up-ticks-ref) extra-catch-up-ticks)

  ; extra-catch-up-ticks-set! : any/c -> void?
  ;   Replaces this component’s extra catch up ticks with the supplied value.
  (define (extra-catch-up-ticks-set! value) (set! extra-catch-up-ticks value))

  ; catch-up-bursts-ref : -> any/c
  ;   Reads the current catch up bursts from this component.
  (define (catch-up-bursts-ref) catch-up-bursts)

  ; catch-up-bursts-set! : any/c -> void?
  ;   Replaces this component’s catch up bursts with the supplied value.
  (define (catch-up-bursts-set! value) (set! catch-up-bursts value)))
