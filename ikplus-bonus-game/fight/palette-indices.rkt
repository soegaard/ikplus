#lang racket/base

;;; Fight / Palette Indices
;; Named extra palette indices used by fighter composition.

(require "../christmas/hats.rkt")

(provide blue-gi-index blue-belt-index local-ink-index
         hat-first-index palette-width)

;; 0..15 are the original scanline palette.

; blue-gi-index : exact-integer?
;   Defines blue gi index in the representation used by this module.
(define blue-gi-index 16)

; blue-belt-index : exact-integer?
;   Defines blue belt index in the representation used by this module.
(define blue-belt-index 17)

; local-ink-index : exact-integer?
;   Defines local ink index in the representation used by this module.
(define local-ink-index 18)

; hat-first-index : exact-integer?
;   Defines hat first index in the representation used by this module.
(define hat-first-index 19)

; palette-width : number?
;   Holds palette width for the operations in this module.
(define palette-width (+ hat-first-index (vector-length hat-rgb12)))
