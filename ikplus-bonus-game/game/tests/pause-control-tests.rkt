#lang racket/base

;;; Game / Freeze and Resume Regression

;; Tests the full-freeze controller separately from the fight's animated-pause model. The fixture
;; enters a recovery freeze and combines that gate with both running and animated fight states.
;;
;; Assertions verify the resulting mode symbols, reason/revision changes and the requirement for
;; explicit resume. Repeated requests must not manufacture extra transitions, and unfreezing an
;; animation must preserve its animated identity. Run with raco test; the test uses only the small
;; pause-control record and needs no GUI resources.

(require rackunit "../pause-control.rkt")

(test-case "A recovery freeze suspends animation until explicit resume"
  (define control (make-pause-control))
  (check-eq? (pause-control-mode control #t) 'animated)
  (pause-control-freeze! control 'controller-loss)
  (define revision (pause-control-revision control))
  (check-eq? (pause-control-mode control #t) 'frozen-animation)
  (check-eq? (pause-control-reason control) 'controller-loss)
  (pause-control-freeze! control 'controller-loss)
  (check-equal? (pause-control-revision control) revision)
  (pause-control-resume! control)
  (check-eq? (pause-control-mode control #t) 'animated)
  (check-equal? (pause-control-revision control) (add1 revision))
  (pause-control-reset! control)
  (check-eq? (pause-control-mode control #f) 'running))
