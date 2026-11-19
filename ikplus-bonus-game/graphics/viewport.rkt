#lang racket

;;; Graphics / Centered Logical Viewport

;; Computes how a logical scene fits within the available window size. Both game and title content
;; share scene-width, while the caller may supply the taller title or seasonal-credit height.
;;
;; viewport returns three values: scale, centered X offset and centered Y offset. It normally uses
;; the largest whole-number scale that fits, with a minimum of one for the courtyard. Taller title
;; content may shrink fractionally when the available height cannot fit even a one-times image, so
;; added controls/credits remain reachable.
;;
;; The result is geometry only; the presenter chooses nearest sampling and handles display-backing
;; coordinates when drawing, and pointer handlers invert the same placement.

(require "geometry.rkt")
(provide viewport)

; viewport : (and/c real? (>=/c 0)) (and/c real? (>=/c 0)) [(and/c real? (>/c 0))] -> (values real?
;     real? real?)
;   Returns scale and centered X/Y offsets, allowing fractional fit for taller title panels.
(define (viewport width height [content-height scene-height])
  (define fit (min (/ width scene-width) (/ height content-height)))
  (define scale
    (if (and (> content-height scene-height) (< fit 1)) fit
        (max 1 (inexact->exact (floor fit)))))
  (values scale
          (/ (- width (* scale scene-width)) 2)
          (/ (- height (* scale content-height)) 2)))
