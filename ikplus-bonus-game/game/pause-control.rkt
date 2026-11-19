#lang racket/base

;;; Game / Pause Control
;; Coordinate full freezes and explicit resume requirements.

;; A full freeze has an independent reason and revision. The fight model owns
;; animated pause, so a safety freeze can suspend either fight mode intact.
(provide make-pause-control pause-control-freeze! pause-control-resume!
         pause-control-reset! pause-control-mode (struct-out pause-control))

(struct pause-control (frozen? reason revision) #:mutable #:transparent)
;; frozen? : boolean?
;;   #t when simulation service must stop, independently of the fight's animated pause phase.
;; reason : (or/c #f symbol?)
;;   Symbol identifying the freeze cause, such as focus loss or controller loss; #f when running.
;; revision : exact-nonnegative-integer?
;;   Change counter incremented when the freeze state or reason changes, and on every reset.

; make-pause-control : -> pause-control?
;   Creates a running controller with no freeze reason and revision zero.
(define (make-pause-control) (pause-control #f #f 0))

; pause-control-freeze! : any/c any/c -> void?
;   Freezes simulation for the given reason; repeated requests for the same freeze do not change its
;   revision.
(define (pause-control-freeze! control reason)
  (unless (and (pause-control-frozen? control)
               (eq? (pause-control-reason control) reason))
    (set-pause-control-frozen?! control #t)
    (set-pause-control-reason! control reason)
    (set-pause-control-revision! control (add1 (pause-control-revision control)))))

; pause-control-resume! : any/c -> void?
;   Clears an active freeze and its reason, incrementing the revision only when previously frozen.
(define (pause-control-resume! control)
  (when (pause-control-frozen? control)
    (set-pause-control-frozen?! control #f)
    (set-pause-control-reason! control #f)
    (set-pause-control-revision! control (add1 (pause-control-revision control)))))

; pause-control-reset! : any/c [any/c] -> any/c
;   Starts a new pause-control revision, frozen only when a reason is supplied.
(define (pause-control-reset! control [reason #f])
  (set-pause-control-frozen?! control (and reason #t))
  (set-pause-control-reason! control reason)
  (set-pause-control-revision! control (add1 (pause-control-revision control))))

; pause-control-mode : any/c boolean? -> symbol?
;   Combines the freeze flag and animated-pause flag into running, animated, frozen or
;   frozen-animation.
(define (pause-control-mode control animated?)
  (cond [(pause-control-frozen? control)
         (if animated? 'frozen-animation 'frozen)]
        [animated? 'animated]
        [else 'running]))
