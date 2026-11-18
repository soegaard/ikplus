#lang racket/base

;;; Game / Tests / Pause Control Tests
;; Full-freeze reasons and explicit resume gating.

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
