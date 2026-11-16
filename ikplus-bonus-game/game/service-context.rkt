#lang racket/base

(provide (struct-out service-context))

;; The master byte is the value *after* the owner's 50 Hz increment.
(struct service-context (master mode border-enabled?) #:transparent)
