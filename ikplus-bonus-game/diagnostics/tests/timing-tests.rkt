#lang racket/base

;;; Diagnostics / Tests / Timing Tests
;; Checks clock revision resets, bounded frame gaps and paused-frame exclusion.

;;; Timing Boundary Checks
;; Validates clock resets, the bounded gap ring and pause exclusions via unit interfaces.
(require rackunit racket/unit "../../app/interfaces.rkt" "../../app/clock.rkt" "../timing.rkt")

; pause-fixture@ : unit?
;   Owns pause fixture state and callbacks for one application instance.
(define-unit pause-fixture@
  (import)
  (export pause^)

  ; paused? : any/c
  ;   Provides the paused fixture used by the checks below.
  (define paused? #f)

  ; paused?-ref : -> any/c
  ;   Reads the current paused from this component.
  (define (paused?-ref) paused?)

  ; paused?-set! : any/c -> void?
  ;   Replaces this component’s paused with the supplied value.
  (define (paused?-set! value) (set! paused? value))

  ; advance-one! : any/c
  ;   Provides the advance one fixture used by the checks below.
  (define advance-one! void)

  ; cancel-fight-pause-request! : any/c
  ;   Provides the cancel fight pause request fixture used by the checks below.
  (define cancel-fight-pause-request! void)

  ; change-pause! : any/c
  ;   Applies a pause request with its reason and synchronizes input, clock and audio gates.
  (define change-pause! void)

  ; fight-pause-phase?-ref : any/c
  ;   Provides the fight pause phase? ref fixture used by the checks below.
  (define fight-pause-phase?-ref void)

  ; fight-pause-phase?-set! : any/c
  ;   Provides the fight pause phase? set fixture used by the checks below.
  (define fight-pause-phase?-set! void)

  ; fight-pause-start-ms-ref : any/c
  ;   Provides the fight pause start ms ref fixture used by the checks below.
  (define fight-pause-start-ms-ref void)

  ; fight-pause-start-ms-set! : any/c
  ;   Provides the fight pause start ms set fixture used by the checks below.
  (define fight-pause-start-ms-set! void)

  ; fight-pause-tick : any/c
  ;   Provides the fight pause tick fixture used by the checks below.
  (define fight-pause-tick void)

  ; next-spawn! : any/c
  ;   Provides the next spawn fixture used by the checks below.
  (define next-spawn! void)

  ; pause-control-ref : any/c
  ;   Provides the pause control ref fixture used by the checks below.
  (define pause-control-ref void)

  ; pause-control-set! : any/c
  ;   Provides the pause control set fixture used by the checks below.
  (define pause-control-set! void)

  ; reset-pause! : any/c
  ;   Provides the reset pause fixture used by the checks below.
  (define reset-pause! void)

  ; reset-pause-hud! : any/c
  ;   Provides the reset pause hud fixture used by the checks below.
  (define reset-pause-hud! void)

  ; toggle-pause! : any/c
  ;   Provides the toggle pause fixture used by the checks below.
  (define toggle-pause! void)
  )

; export : any/c any/c any/c -> any/c
;   Validates clock resets, the bounded gap ring and pause exclusions via unit interfaces.
(define-values/invoke-unit/infer
  (export clock^ timing^ pause^)
  (link clock@ pause-fixture@ timing@))
(test-case "Clock reset discards pending catch-up time and changes its revision"
  (remainder-ms-set! 123.0)
  (define before (clock-revision-ref))
  (reset-clock!)
  (check-equal? (remainder-ms-ref) 0.0)
  (check-equal? (clock-revision-ref) (add1 before)))
(test-case "Gap ring is bounded and paused renders do not enter it"
  (define (render!) (record-render! (current-inexact-monotonic-milliseconds)))
  (for ([_ (in-range 300)]) (render!))
  (check-equal? (frame-gap-count-ref) 256)
  (define-values (p95 maximum) (recent-frame-gap-stats))
  (check-true (<= 0 p95 maximum))
  (paused?-set! #t)
  (render!)
  (check-false (last-render-finished-ms-ref))
  (check-equal? (frame-gap-count-ref) 256)
  (reset-timing-diagnostics!)
  (check-equal? (frame-gap-count-ref) 0)
  (define-values (empty-p95 empty-max) (recent-frame-gap-stats))
  (check-false empty-p95)
  (check-false empty-max))
