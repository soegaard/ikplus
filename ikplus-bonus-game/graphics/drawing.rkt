#lang racket

;;; Graphics / Floor-Shadow Drawing Primitives

;; Bridges the pure shadow-run geometry to Skia and preserves the original fixed-point convention
;; used for object shadows. Visible projectile sprites may retain a half-pixel X carry, but floor
;; marks use only the integer byte at $C1EA/$C21E.
;;
;; raw-fixed-integer extracts that unsigned byte from an 8.8 value. draw-shadow-runs consumes a list
;; of (x y width) spans and a caller-supplied paint, drawing each as an exact one-pixel-high
;; rectangle in logical screen coordinates.
;;
;; Integer spans keep the same mask pixels on the CPU scene and the 320-by-200 GPU scene. These
;; helpers neither calculate collision coverage nor advance projectile motion.

(require (except-in skia make-font))
(provide raw-fixed-integer draw-shadow-runs)

; raw-fixed-integer : exact-integer? -> byte?
;   Bonus-object shadows consume the integer byte only ($C1EA/$C21E): their horizontal position
;   intentionally ignores the visible sprite's half-pixel fraction.
(define (raw-fixed-integer fixed)
  ;; Bonus-object shadows consume the integer byte only ($C1EA/$C21E): their
  ;; horizontal position intentionally ignores the visible sprite's half-pixel
  ;; fraction.
  (bitwise-and (arithmetic-shift fixed -8) #xff))

; draw-shadow-runs : canvas? (listof (list/c exact-integer? exact-integer? exact-positive-integer?))
;     paint? -> void?
;   Each run is an exact one-pixel-high span from the retail one-bit mask.
(define (draw-shadow-runs canvas runs paint)
  ;; Each run is an exact one-pixel-high span from the retail one-bit mask.
  ;; Keeping the output as integer rects preserves nearest-neighbour pixels on
  ;; both the permanent CPU scene and the 320x200 GPU scene.
  (for ([run (in-list runs)])
    (draw-rect! canvas (first run) (second run) (third run) 1 paint)))
