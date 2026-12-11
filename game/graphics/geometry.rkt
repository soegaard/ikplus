#lang racket

;;; Graphics / Logical Image Dimensions

;; Defines the logical pixel dimensions shared by scene composition, viewport fitting and pointer
;; conversion. These sizes describe game artwork before window or display-backing scaling.
;;
;; scene-width and scene-height describe the 320-by-200 courtyard, including its HUD. title-height
;; includes sixteen additional rows below that area for application title controls.
;; christmas-title-height adds twenty more rows for the seasonal music credit.
;;
;; The exported constants are the interface. Keeping them together lets presentation fit the complete
;; selected content height without changing the original courtyard coordinate system.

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
