#lang racket

;;; Graphics / Original Bitmap Text

;; Draws application text with the extracted 8-by-8 Amiga glyph atlas, avoiding platform font
;; substitution or antialiasing. The supported alphabet includes case-normalized letters, digits,
;; space and the small punctuation set explicitly listed in retail-character-index.
;;
;; Each character maps to one cell in a sixteen-column atlas and advances exactly eight logical
;; pixels. Unsupported characters raise an error rather than silently producing a different glyph.
;; Atlas rectangles are sampled with nearest filtering.
;;
;; retail-character-index exposes the character-to-cell mapping. draw-retail-text builds the
;; positioned atlas draw for a string, with an optional paint supplied by the caller for effects such
;; as tinting.

(require (except-in skia make-font))
(provide retail-character-index draw-retail-text)

; retail-character-index : char? -> (integer-in 0 45)
;   Returns the retail atlas cell for a supported character; raises for unsupported glyphs.
(define (retail-character-index char)
  (define code (char->integer (char-upcase char)))
  (cond [(<= 48 code 57) (- code 48)]
        [(<= 65 code 90) (- code 48)]
        [(char=? char #\space) 10]
        [(char=? char #\+) 11]
        [(char=? char #\:) 13]
        [(char=? char #\?) 15]
        [(char=? char #\-) 44]
        [(char=? char #\/) 45]
        [else (error 'draw-retail-text "unsupported retail glyph: ~s" char)]))

; draw-retail-text : canvas? image? string? real? real? [#:paint (or/c #f paint?)] -> void?
;   Draws one 8x8 atlas cell per character with nearest sampling and optional paint.
(define (draw-retail-text canvas font-atlas str x y #:paint [paint #f])
  ;; One 8x8 atlas tile per character. No antialiasing or font substitution.
  (define glyphs (map retail-character-index (string->list str)))
  (draw-atlas! canvas font-atlas
               (for/list ([code (in-list glyphs)] [i (in-naturals)])
                 (make-atlas-transform (+ x (* 8 i)) y))
               (for/list ([code (in-list glyphs)])
                 (list (* 8 (remainder code 16))
                       (* 8 (quotient code 16)) 8 8))
               #:sampling 'nearest #:paint paint))
