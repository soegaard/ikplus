#lang racket/base

;;; Game / Service Context
;; Published master byte, original mode and border-gate context.

(provide (struct-out service-context))

;; The master byte is the value *after* the owner's 50 Hz increment.
(struct service-context (master mode border-enabled?) #:transparent)
;; master : byte?
;;   Master retained by the service context record.
;; mode : exact-nonnegative-integer?
;;   Mode retained by the service context record.
;; border-enabled? : boolean?
;;   Whether border enabled.
