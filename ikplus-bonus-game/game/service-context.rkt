#lang racket/base

;;; Game / Service Context
;; Published master byte, original mode and border-gate context.

(provide (struct-out service-context))

;; The master byte is the value *after* the owner's 50 Hz increment.
(struct service-context (master mode border-enabled?) #:transparent)
;; Fields are listed in constructor order.
;; master: Master retained by the service context record.
;; mode: Mode retained by the service context record.
;; border-enabled?: Whether border enabled; updated only when the owning model changes it.
