#lang racket/base

;;; Diagnostics / Clock and Gap Boundary Tests

;; Tests timing and clock units through their declared signatures without a native game window. A
;; small pause-fixture@ supplies a controllable freeze flag and inert callbacks for operations
;; outside the measurement scenario.
;;
;; Assertions verify that reset-clock! discards elapsed catch-up remainder and changes the
;; generation. Frame-gap tests fill and wrap the bounded history, inspect its statistics and confirm
;; that paused renders do not enter the running-gap sample set.
;;
;; Run with raco test. Linking real clock@ and timing@ units checks their state-access interfaces
;; while keeping unrelated gameplay, audio and rendering resources out of the fixture.

(require rackunit racket/unit "../../app/interfaces.rkt" "../../app/clock.rkt" "../timing.rkt")

; pause-fixture@ : unit?
;   Supplies a controllable paused flag and inert pause operations so timing tests can link without a
;   GUI.
(define-unit pause-fixture@
  (import)
  (export pause^)

  ; paused? : any/c
  ;   Test-controlled freeze flag used to exclude paused frames from timing measurements.
  (define paused? #f)

  ; paused?-ref : -> any/c
  ;   Returns the fixture's freeze flag for the timing unit.
  (define (paused?-ref) paused?)

  ; paused?-set! : any/c -> void?
  ;   Changes the fixture's freeze flag without running any gameplay pause logic.
  (define (paused?-set! value) (set! paused? value))

  ; advance-one! : any/c
  ;   No-op signature stub: these timing tests never single-step simulation.
  (define advance-one! void)

  ; cancel-fight-pause-request! : any/c
  ;   No-op signature stub: these timing tests never cancel an animated pause request.
  (define cancel-fight-pause-request! void)

  ; change-pause! : any/c
  ;   Inert pause-change callback required by the unit signature; timing checks do not exercise pause
  ;   transitions.
  (define change-pause! void)

  ; fight-pause-phase?-ref : any/c
  ;   No-op signature stub: these timing tests never read the pause blink phase.
  (define fight-pause-phase?-ref void)

  ; fight-pause-phase?-set! : any/c
  ;   No-op signature stub: these timing tests never update the pause blink phase.
  (define fight-pause-phase?-set! void)

  ; fight-pause-start-ms-ref : any/c
  ;   No-op signature stub: these timing tests never read the pause blink timestamp.
  (define fight-pause-start-ms-ref void)

  ; fight-pause-start-ms-set! : any/c
  ;   No-op signature stub: these timing tests never update the pause blink timestamp.
  (define fight-pause-start-ms-set! void)

  ; fight-pause-tick : any/c
  ;   No-op signature stub: these timing tests never compute a pause display tick.
  (define fight-pause-tick void)

  ; next-spawn! : any/c
  ;   No-op signature stub: these timing tests never advance to a spawn.
  (define next-spawn! void)

  ; pause-control-ref : any/c
  ;   No-op signature stub: these timing tests never read the pause controller.
  (define pause-control-ref void)

  ; pause-control-set! : any/c
  ;   No-op signature stub: these timing tests never replace the pause controller.
  (define pause-control-set! void)

  ; reset-pause! : any/c
  ;   No-op signature stub: these timing tests never reset pause state.
  (define reset-pause! void)

  ; reset-pause-hud! : any/c
  ;   No-op signature stub: these timing tests never reset the paused HUD.
  (define reset-pause-hud! void)

  ; toggle-pause! : any/c
  ;   No-op signature stub: these timing tests never toggle pause.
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
