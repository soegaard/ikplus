#lang racket

;;; Graphics / Geometry
;; Defines the logical game image dimensions.
(require racket/runtime-path)
(provide scene-width scene-height title-height christmas-title-height)

; scene-width : exact-integer?
;   Defines scene width in the representation used by this module.
(define scene-width 320)

; scene-height : exact-integer?
;   Defines scene height in the representation used by this module.
(define scene-height 200)

; title-height : number?
;   Holds title height for the operations in this module.
(define title-height (+ scene-height 16))

; christmas-title-height : number?
;   Holds christmas title height for the operations in this module.
(define christmas-title-height (+ title-height 20))
