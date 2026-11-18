#lang racket/base

;;; Input / Keyboard
;; Tracks held and consumed keyboard keys without depending on a scene implementation.

(provide press-key! release-key! clear-shield-input! consume-control-keys! shield-key-down?)

; press-key! : any/c any/c -> boolean?
;   Applies press key to the supplied mutable state.
(define (press-key! held key)
  (cond [(hash-ref held key #f) #f]
        [else (hash-set! held key 'held) #t]))

; release-key! : any/c any/c -> any/c
;   Applies release key to the supplied mutable state.
(define (release-key! held key) (hash-remove! held key))

; clear-shield-input! : any/c -> any/c
;   Ignore repeat events from directions down at a scene change until release.
(define (clear-shield-input! held)
  ;; Ignore repeat events from directions down at a scene change until release.
  (consume-control-keys! held '(left right up down)))

; consume-control-keys! : any/c any/c -> void?
;   Applies consume control keys to the supplied mutable state.
(define (consume-control-keys! held keys)
  (for ([key (in-list keys)] #:when (hash-has-key? held key))
    (hash-set! held key 'consumed)))

; shield-key-down? : any/c any/c -> boolean?
;   Tests whether shield key down holds for the supplied state.
(define (shield-key-down? held key) (eq? (hash-ref held key #f) 'held))
