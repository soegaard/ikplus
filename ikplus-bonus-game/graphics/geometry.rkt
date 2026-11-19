#lang racket

;;; Graphics / Geometry
;; Defines the logical game image dimensions.
(require racket/runtime-path)
(provide scene-width scene-height title-height christmas-title-height)

; scene-width : exact-integer?
;   Native courtyard width in pixels before window scaling.
(define scene-width 320)

; scene-height : exact-integer?
;   Native courtyard height in pixels, including the HUD.
(define scene-height 200)

; title-height : number?
;   Native title height, including sixteen extra rows below the courtyard-sized area.
(define title-height (+ scene-height 16))

; christmas-title-height : number?
;   Title height with twenty additional rows for the Christmas music credit.
(define christmas-title-height (+ title-height 20))
