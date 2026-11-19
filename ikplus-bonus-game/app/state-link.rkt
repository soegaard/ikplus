#lang racket/base

;;; Application / Lexical State Access Aliases

;; Provides the syntax used by application units to refer to state owned by another unit without
;; sharing a global variable. The owning unit exports explicit getter/setter procedures through its
;; signature.
;;
;; define-state-link binds a lexical identifier to a variable-like transformer: reading the
;; identifier calls the getter, and set! calls the setter. Ordinary lambda/let bindings can shadow
;; the alias normally. The expansion adds neither storage nor a per-tick wrapper allocation.
;;
;; Consumers use the exported macro to make stateful code readable while the signatures in
;; interfaces.rkt still show which component controls each value and which operations cross unit
;; boundaries.

(require (for-syntax racket/base syntax/transformer))
(provide define-state-link)

;; A component's state remains private. These lexical aliases call the explicitly
;; imported observation/update operations. Local lambda/let bindings still shadow
;; the aliases normally. No global storage or per-tick allocation is introduced.

; define-state-link : syntax
;   Defines a lexical variable alias whose reads call getter and whose set! forms call setter; local
;   bindings can shadow it normally.
(define-syntax-rule (define-state-link name getter setter)
  (define-syntax name
    (make-variable-like-transformer #'(getter) #'setter)))
