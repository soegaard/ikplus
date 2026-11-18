#lang racket/base

;;; App / State Link
;; Expands lexical state aliases into the owning component’s getter and setter calls.
(require (for-syntax racket/base syntax/transformer))
(provide define-state-link)

;; A component's state remains private. These lexical aliases call the explicitly
;; imported observation/update operations. Local lambda/let bindings still shadow
;; the aliases normally. No global storage or per-tick allocation is introduced.

; define-state-link : syntax
;   Expands the documented helper form while preserving its lexical bindings.
(define-syntax-rule (define-state-link name getter setter)
  (define-syntax name
    (make-variable-like-transformer #'(getter) #'setter)))
