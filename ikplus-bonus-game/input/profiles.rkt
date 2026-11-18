#lang racket/base

;;; Input / Profiles
;; Button masks, supported profiles and controller mapping policy.

(require racket/list)
(provide (struct-out pad-profile) pad-mask pad-buttons pad-pressed?
         pad-up pad-down pad-left pad-right pad-start pad-back pad-south pad-east pad-guide
         profile-for-device profile-action-mask)

;; Keep physical contributors distinct until after release/scene gating.

; button-names : vector?
;   Holds button names for the operations in this module.
(define button-names '#(up down left right south east west north start back guide))

; pad-mask : any/c ... -> any/c
;   Holds pad mask for the operations in this module.
(define (pad-mask . names)
  (for/fold ([mask 0]) ([name (in-list names)])
    (define index (index-of (vector->list button-names) name))
    (unless index (raise-argument-error 'pad-mask "standardized pad button" name))
    (bitwise-ior mask (arithmetic-shift 1 index))))

; pad-buttons : any/c -> list?
;   Keep physical contributors distinct until after release/scene gating.
(define (pad-buttons mask)
  (for/list ([name (in-vector button-names)] [i (in-naturals)] #:when (bitwise-bit-set? mask i))
    name))

; pad-pressed? : any/c any/c -> boolean?
;   Keep physical contributors distinct until after release/scene gating.
(define (pad-pressed? mask buttons) (not (zero? (bitwise-and mask buttons))))

; pad-up : exact-nonnegative-integer?
;   Holds pad up for the operations in this module.
(define pad-up (pad-mask 'up))

; pad-down : exact-nonnegative-integer?
;   Holds pad down for the operations in this module.
(define pad-down (pad-mask 'down))

; pad-left : exact-nonnegative-integer?
;   Holds pad left for the operations in this module.
(define pad-left (pad-mask 'left))

; pad-right : exact-nonnegative-integer?
;   Holds pad right for the operations in this module.
(define pad-right (pad-mask 'right))

; pad-south : exact-nonnegative-integer?
;   Holds pad south for the operations in this module.
(define pad-south (pad-mask 'south))

; pad-east : exact-nonnegative-integer?
;   Holds pad east for the operations in this module.
(define pad-east (pad-mask 'east))

; pad-start : exact-nonnegative-integer?
;   Holds pad start for the operations in this module.
(define pad-start (pad-mask 'start))

; pad-back : exact-nonnegative-integer?
;   Holds pad back for the operations in this module.
(define pad-back (pad-mask 'back))

; pad-guide : exact-nonnegative-integer?
;   Holds pad guide for the operations in this module.
(define pad-guide (pad-mask 'guide))

(struct pad-profile (name fire start select) #:transparent)
;; name : symbol?
;;   Name retained by the pad profile record.
;; fire : exact-nonnegative-integer?
;;   Fire retained by the pad profile record.
;; start : exact-nonnegative-integer?
;;   Start retained by the pad profile record.
;; select : exact-nonnegative-integer?
;;   Select retained by the pad profile record.

; standard-profile : pad-profile?
;   Holds standard profile for the operations in this module.
(define standard-profile (pad-profile 'standard (pad-mask 'south 'east) pad-start pad-back))

; nes30-profile : any/c
;   Holds nes30 profile for the operations in this module.
(define nes30-profile (struct-copy pad-profile standard-profile [name 'nes30]))

; profile-for-device : any/c any/c any/c -> any/c
;   macOS's Game Controller driver can report Apple's IDs for this pad.
(define (profile-for-device name vendor product)
  ;; macOS's Game Controller driver can report Apple's IDs for this pad.
  ;; The name check avoids identifying every Apple mapped device as a NES30.
  (if (and (regexp-match? #px"(?i:\\bNES30\\b)" name)
           (or (and (= vendor #x2dc8) (= product #xab12))
               (and (= vendor #x1235) (= product #xab12))
               (and (= vendor #x05ac) (= product #x0004))))
      nes30-profile
      standard-profile))

; profile-action-mask : any/c -> exact-integer?
;   Returns profile action mask for the supplied state or lookup arguments.
(define (profile-action-mask profile)
  (bitwise-ior pad-up pad-down pad-left pad-right
               (pad-profile-fire profile) (pad-profile-start profile) (pad-profile-select profile)))
