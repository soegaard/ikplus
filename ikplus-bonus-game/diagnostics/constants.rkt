#lang racket

;;; Diagnostics / Constants
;; Defines diagnostics sampling limits and displayed projectile variant names.
(require racket/runtime-path)
(provide diagnostics-refresh-ms frame-gap-capacity variant-labels)

; diagnostics-refresh-ms : real?
;   Holds diagnostics refresh ms for the operations in this module.
(define diagnostics-refresh-ms 250.0)

; frame-gap-capacity : exact-integer?
;   Defines frame gap capacity in the representation used by this module.
(define frame-gap-capacity 256)

; variant-labels : vector?
;   Holds variant labels for the operations in this module.
(define variant-labels
  '#("Blue / red" "Red / white" "Red / dark" "Blue / yellow"
                  "White / black" "White / gray" "Blue / navy" "Rolling head"))
