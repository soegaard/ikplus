#lang racket/base

;;; Input / Held and Consumed Keyboard Keys

;; Maintains the keyboard latch used by gameplay without depending on a particular scene or GUI event
;; class. The caller supplies the key hash and forwards press/release events.
;;
;; An entry distinguishes an active held key from one consumed at a scene boundary. A consumed key
;; remains recorded until physical release, preventing OS repeat events or a held direction from
;; triggering the next scene. An absent key is released.
;;
;; press-key! records a new press and reports whether it was an edge; release-key! removes either
;; held or consumed state. shield-key-down? exposes only active holds. clear-shield-input! and
;; consume-control-keys! suppress existing holds until release, despite the historical
;; shield-specific names being used by broader game input.

(provide press-key! release-key! clear-shield-input! consume-control-keys! shield-key-down?)

; press-key! : (hash/c (or/c char? symbol?) (or/c 'held 'consumed)) (or/c char? symbol?) -> boolean?
;   Latches a new key as held and reports a press edge; repeated key-down events return #f.
(define (press-key! held key)
  (cond [(hash-ref held key #f) #f]
        [else (hash-set! held key 'held) #t]))

; release-key! : (hash/c (or/c char? symbol?) (or/c 'held 'consumed)) (or/c char? symbol?) -> void?
;   Removes a released key, including any consumed state left by a scene transition.
(define (release-key! held key) (hash-remove! held key))

; clear-shield-input! : (hash/c (or/c char? symbol?) (or/c 'held 'consumed)) -> void?
;   Ignore repeat events from directions down at a scene change until release.
(define (clear-shield-input! held)
  ;; Ignore repeat events from directions down at a scene change until release.
  (consume-control-keys! held '(left right up down)))

; consume-control-keys! : (hash/c (or/c char? symbol?) (or/c 'held 'consumed)) (listof (or/c char?
;     symbol?)) -> void?
;   Marks listed keys already present in the latch consumed until release.
(define (consume-control-keys! held keys)
  (for ([key (in-list keys)] #:when (hash-has-key? held key))
    (hash-set! held key 'consumed)))

; shield-key-down? : (hash/c (or/c char? symbol?) (or/c 'held 'consumed)) (or/c char? symbol?) ->
;     boolean?
;   Reports true only for an actively held key, excluding consumed and absent entries.
(define (shield-key-down? held key) (eq? (hash-ref held key #f) 'held))
