#lang racket/base

;; A full freeze has an independent reason and revision. The fight model owns
;; animated pause, so a safety freeze can suspend either fight mode intact.
(provide make-pause-control pause-control-freeze! pause-control-resume!
         pause-control-reset! pause-control-mode (struct-out pause-control))

(struct pause-control (frozen? reason revision) #:mutable #:transparent)

(define (make-pause-control) (pause-control #f #f 0))

(define (pause-control-freeze! control reason)
  (unless (and (pause-control-frozen? control)
               (eq? (pause-control-reason control) reason))
    (set-pause-control-frozen?! control #t)
    (set-pause-control-reason! control reason)
    (set-pause-control-revision! control (add1 (pause-control-revision control)))))

(define (pause-control-resume! control)
  (when (pause-control-frozen? control)
    (set-pause-control-frozen?! control #f)
    (set-pause-control-reason! control #f)
    (set-pause-control-revision! control (add1 (pause-control-revision control)))))

(define (pause-control-reset! control [reason #f])
  (set-pause-control-frozen?! control (and reason #t))
  (set-pause-control-reason! control reason)
  (set-pause-control-revision! control (add1 (pause-control-revision control))))

(define (pause-control-mode control animated?)
  (cond [(pause-control-frozen? control)
         (if animated? 'frozen-animation 'frozen)]
        [animated? 'animated]
        [else 'running]))
