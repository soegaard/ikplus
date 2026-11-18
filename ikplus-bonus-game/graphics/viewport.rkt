#lang racket

;;; Graphics / Viewport
;; Calculates centered logical-image scaling for the game and taller title panels.
(require "geometry.rkt")
(provide viewport)

; viewport : any/c any/c [any/c] -> (values real? real? real?)
;   Returns scale and centered X/Y offsets, allowing fractional fit for taller title panels.
(define (viewport width height [content-height scene-height])
  (define fit (min (/ width scene-width) (/ height content-height)))
  (define scale
    (if (and (> content-height scene-height) (< fit 1)) fit
        (max 1 (inexact->exact (floor fit)))))
  (values scale
          (/ (- width (* scale scene-width)) 2)
          (/ (- height (* scale content-height)) 2)))
