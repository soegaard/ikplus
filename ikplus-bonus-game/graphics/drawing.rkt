#lang racket

;;; Graphics / Drawing
;; Draws indexed floor-shadow runs and converts raw fixed-point coordinates.
(require (except-in skia make-font))
(provide raw-fixed-integer draw-shadow-runs)

; raw-fixed-integer : any/c -> exact-integer?
;   Bonus-object shadows consume the integer byte only ($C1EA/$C21E): their horizontal position
;   intentionally ignores the visible sprite's half-pixel fraction.
(define (raw-fixed-integer fixed)
  ;; Bonus-object shadows consume the integer byte only ($C1EA/$C21E): their
  ;; horizontal position intentionally ignores the visible sprite's half-pixel
  ;; fraction.
  (bitwise-and (arithmetic-shift fixed -8) #xff))

; draw-shadow-runs : any/c any/c any/c -> void?
;   Each run is an exact one-pixel-high span from the retail one-bit mask.
(define (draw-shadow-runs canvas runs paint)
  ;; Each run is an exact one-pixel-high span from the retail one-bit mask.
  ;; Keeping the output as integer rects preserves nearest-neighbour pixels on
  ;; both the permanent CPU scene and the 320x200 GPU scene.
  (for ([run (in-list runs)])
    (draw-rect canvas (first run) (second run) (third run) 1 paint)))
