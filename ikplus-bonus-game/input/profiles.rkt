#lang racket/base

(require racket/list)
(provide (struct-out pad-profile) pad-mask pad-buttons pad-pressed?
         pad-up pad-down pad-left pad-right pad-start pad-back pad-south pad-east pad-guide
         profile-for-device profile-action-mask)

;; Keep physical contributors distinct until after release/scene gating.
(define button-names '#(up down left right south east west north start back guide))
(define (pad-mask . names)
  (for/fold ([mask 0]) ([name (in-list names)])
    (define index (index-of (vector->list button-names) name))
    (unless index (raise-argument-error 'pad-mask "standardized pad button" name))
    (bitwise-ior mask (arithmetic-shift 1 index))))
(define (pad-buttons mask)
  (for/list ([name (in-vector button-names)] [i (in-naturals)] #:when (bitwise-bit-set? mask i))
    name))
(define (pad-pressed? mask buttons) (not (zero? (bitwise-and mask buttons))))

(define pad-up (pad-mask 'up))
(define pad-down (pad-mask 'down))
(define pad-left (pad-mask 'left))
(define pad-right (pad-mask 'right))
(define pad-south (pad-mask 'south))
(define pad-east (pad-mask 'east))
(define pad-start (pad-mask 'start))
(define pad-back (pad-mask 'back))
(define pad-guide (pad-mask 'guide))

(struct pad-profile (name fire start select) #:transparent)
(define standard-profile (pad-profile 'standard (pad-mask 'south 'east) pad-start pad-back))
(define nes30-profile (struct-copy pad-profile standard-profile [name 'nes30]))

(define (profile-for-device name vendor product)
  ;; macOS's Game Controller driver can report Apple's IDs for this pad.
  ;; The name check avoids identifying every Apple mapped device as a NES30.
  (if (and (regexp-match? #px"(?i:\\bNES30\\b)" name)
           (or (and (= vendor #x2dc8) (= product #xab12))
               (and (= vendor #x1235) (= product #xab12))
               (and (= vendor #x05ac) (= product #x0004))))
      nes30-profile
      standard-profile))

(define (profile-action-mask profile)
  (bitwise-ior pad-up pad-down pad-left pad-right
               (pad-profile-fire profile) (pad-profile-start profile) (pad-profile-select profile)))
