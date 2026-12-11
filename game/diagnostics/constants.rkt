#lang racket

;;; Diagnostics / Sampling and Label Constants

;; Keeps diagnostic sampling limits and projectile labels consistent between the timing collector and
;; optional diagnostics window. These settings affect observation and UI work, not game simulation
;; cadence.
;;
;; diagnostics-refresh-ms is the minimum wall-clock interval between routine label refreshes.
;; frame-gap-capacity bounds the retained render-completion interval history, preventing measurements
;; from growing with play duration. variant-labels maps the eight original ball sprite indices to
;; readable design names in diagnostics.
;;
;; The exported constants are consumed by timing and window code; this module creates no timer,
;; collector or native widget.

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
