#lang racket/base

;;; Game / Service Context
;; Published master byte, original mode and border-gate context.

(provide (struct-out service-context))

;; The master byte is the value *after* the owner's 50 Hz increment.
(struct service-context (master mode border-enabled?) #:transparent)
;; master : byte?
;;   Master update counter used for original parity and bit-mask timing gates.
;; mode : exact-nonnegative-integer?
;;   Original game-mode code; scenery selection is blocked in ball mode 5 and bomb mode 7.
;; border-enabled? : boolean?
;;   #t while the high-score border is active, preventing new scenery events from starting.
