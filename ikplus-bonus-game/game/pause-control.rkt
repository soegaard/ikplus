#lang racket/base

;;; Game / Full Freeze and Resume Gate

;; Tracks a complete simulation freeze independently of the fight model's animated pause. Focus loss
;; or a missing controller can stop service even while a pause dance was active; clearing that safety
;; freeze must leave the underlying fight mode intact.
;;
;; A mutable pause-control stores a frozen flag, an optional symbolic reason and a revision counter.
;; Repeating the same freeze does not change the revision, allowing observers to detect actual
;; transitions. Reset establishes a new revision even if the resulting mode is unchanged.
;;
;; make-pause-control starts unfrozen. pause-control-freeze!, pause-control-resume! and
;; pause-control-reset! manage the gate. pause-control-mode combines it with the caller's
;; animated-pause flag and returns running, animated, frozen or frozen-animation for scheduling and
;; presentation.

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

; pause-control-freeze! : pause-control? symbol? -> void?
;   Freezes simulation for the given reason; repeated requests for the same freeze do not change its
;   revision.
(define (pause-control-freeze! control reason)
  (unless (and (pause-control-frozen? control)
               (eq? (pause-control-reason control) reason))
    (set-pause-control-frozen?! control #t)
    (set-pause-control-reason! control reason)
    (set-pause-control-revision! control (add1 (pause-control-revision control)))))

; pause-control-resume! : pause-control? -> void?
;   Clears an active freeze and its reason, incrementing the revision only when previously frozen.
(define (pause-control-resume! control)
  (when (pause-control-frozen? control)
    (set-pause-control-frozen?! control #f)
    (set-pause-control-reason! control #f)
    (set-pause-control-revision! control (add1 (pause-control-revision control)))))

; pause-control-reset! : pause-control? [(or/c #f symbol?)] -> void?
;   Starts a new pause-control revision, frozen only when a reason is supplied.
(define (pause-control-reset! control [reason #f])
  (set-pause-control-frozen?! control (and reason #t))
  (set-pause-control-reason! control reason)
  (set-pause-control-revision! control (add1 (pause-control-revision control))))

; pause-control-mode : pause-control? boolean? -> (or/c 'running 'animated 'frozen 'frozen-animation)
;   Combines the freeze flag and animated-pause flag into running, animated, frozen or
;   frozen-animation.
(define (pause-control-mode control animated?)
  (cond [(pause-control-frozen? control)
         (if animated? 'frozen-animation 'frozen)]
        [animated? 'animated]
        [else 'running]))
