#lang racket/base

;;; Fight / Extended Palette Layout

;; Defines the extra palette slots needed when original fighter graphics share a frame with local
;; multiplayer text and Christmas hats. Keeping their allocation here prevents the body painter and
;; scanline-palette builder from assigning different meanings to the same byte.
;;
;; Indices 0..15 retain the original scene colors. blue-gi-index and blue-belt-index separate the
;; third human's clothing and belt from scenery colors; local-ink-index supplies readable local
;; messages. hat-first-index begins the hat-art color range, whose size comes from
;; christmas/hats.rkt.
;;
;; These exported constants are the module's interface. palette-width gives the total entries per
;; scanline after the extensions, for buffer allocation and RGBA lookup.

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
