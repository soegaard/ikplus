#lang racket/base

;;; Fight / Palette Indices
;; Named extra palette indices used by fighter composition.

(require "../christmas/hats.rkt")

(provide blue-gi-index blue-belt-index local-ink-index
         hat-first-index palette-width)

;; 0..15 are the original scanline palette.

; blue-gi-index : exact-integer?
;   Extra palette entry keeping the human blue fighter's clothing independent of scenery colors.
(define blue-gi-index 16)

; blue-belt-index : exact-integer?
;   Extra palette entry for the third human player's score-dependent belt color.
(define blue-belt-index 17)

; local-ink-index : exact-integer?
;   Extra palette entry for light-colored local multiplayer messages.
(define local-ink-index 18)

; hat-first-index : exact-integer?
;   First extra palette entry reserved for Santa-hat artwork.
(define hat-first-index 19)

; palette-width : number?
;   Entries per scanline palette, including original colors and all local cosmetic extensions.
(define palette-width (+ hat-first-index (vector-length hat-rgb12)))
