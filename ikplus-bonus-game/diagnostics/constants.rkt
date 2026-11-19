#lang racket

;;; Diagnostics / Constants
;; Defines diagnostics sampling limits and displayed projectile variant names.
(require racket/runtime-path)
(provide diagnostics-refresh-ms frame-gap-capacity variant-labels)

; diagnostics-refresh-ms : real?
;   Minimum interval between routine diagnostics text refreshes, in milliseconds.
(define diagnostics-refresh-ms 250.0)

; frame-gap-capacity : exact-integer?
;   Maximum render-completion intervals retained in the bounded timing history.
(define frame-gap-capacity 256)

; variant-labels : vector?
;   Human-readable names for the eight ball sprite variants, in sprite-index order.
(define variant-labels
  '#("Blue / red" "Red / white" "Red / dark" "Blue / yellow"
                  "White / black" "White / gray" "Blue / navy" "Rolling head"))
