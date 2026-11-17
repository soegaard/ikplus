#lang racket/base

(require "../christmas/hats.rkt")

(provide blue-gi-index blue-belt-index local-ink-index
         hat-first-index palette-width)

;; 0..15 are the original scanline palette.
(define blue-gi-index 16)
(define blue-belt-index 17)
(define local-ink-index 18)
(define hat-first-index 19)
(define palette-width (+ hat-first-index (vector-length hat-rgb12)))
