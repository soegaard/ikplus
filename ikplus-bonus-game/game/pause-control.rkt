#lang racket/base

;;; Game / Pause Control
;; Coordinate full freezes and explicit resume requirements.

;; A full freeze has an independent reason and revision. The fight model owns
;; animated pause, so a safety freeze can suspend either fight mode intact.
(provide make-pause-control pause-control-freeze! pause-control-resume!
         pause-control-reset! pause-control-mode (struct-out pause-control))

(struct pause-control (frozen? reason revision) #:mutable #:transparent)
;; Fields are listed in constructor order.
;; frozen?: Whether frozen; updated only when the owning model changes it.
;; reason: Reason retained by the pause control record.
;; revision: Revision identifying the current state/publication.
;; Mutable fields belong to the component that created the record.

; make-pause-control : -> pause-control?
;   Creates pause control for the supplied arguments.
(define (make-pause-control) (pause-control #f #f 0))

; pause-control-freeze! : any/c any/c -> void?
;   Applies pause control freeze to the supplied mutable state.
(define (pause-control-freeze! control reason)
  (unless (and (pause-control-frozen? control)
               (eq? (pause-control-reason control) reason))
    (set-pause-control-frozen?! control #t)
    (set-pause-control-reason! control reason)
    (set-pause-control-revision! control (add1 (pause-control-revision control)))))

; pause-control-resume! : any/c -> void?
;   Applies pause control resume to the supplied mutable state.
(define (pause-control-resume! control)
  (when (pause-control-frozen? control)
    (set-pause-control-frozen?! control #f)
    (set-pause-control-reason! control #f)
    (set-pause-control-revision! control (add1 (pause-control-revision control)))))

; pause-control-reset! : any/c [any/c] -> any/c
;   Applies pause control reset to the supplied mutable state.
(define (pause-control-reset! control [reason #f])
  (set-pause-control-frozen?! control (and reason #t))
  (set-pause-control-reason! control reason)
  (set-pause-control-revision! control (add1 (pause-control-revision control))))

; pause-control-mode : any/c boolean? -> symbol?
;   Returns pause control mode for the supplied state or lookup arguments.
(define (pause-control-mode control animated?)
  (cond [(pause-control-frozen? control)
         (if animated? 'frozen-animation 'frozen)]
        [animated? 'animated]
        [else 'running]))
