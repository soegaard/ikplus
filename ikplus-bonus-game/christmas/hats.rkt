#lang racket/base

;;; Christmas / Hats
;; Pure hat patch placement, mirroring and palette inks.

(provide (struct-out hat-patch) hat-rgb12 hat-draw-origin paint-hat!)

;; Inks 1..4 are red, dark red, white and trim shadow. Ink 0 is transparent.

; hat-rgb12 : vector?
;   Holds hat rgb12 for the operations in this module.
(define hat-rgb12 '#(#xd12 #x813 #xfff #xabc))
(struct hat-patch (x y width height inks) #:transparent)
;; x : exact-integer?
;;   X in the coordinate system of this record’s producer.
;; y : exact-integer?
;;   Y in the coordinate system of this record’s producer.
;; width : exact-integer?
;;   Width in the coordinate system of this record’s producer.
;; height : exact-integer?
;;   Height in the coordinate system of this record’s producer.
;; inks : bytes?
;;   Inks retained by the hat patch record.

; hat-draw-origin : any/c any/c any/c boolean? -> (values number? number?)
;   Returns hat draw origin for the supplied state or lookup arguments.
(define (hat-draw-origin patch body-x body-y mirrored?)
  (define x (hat-patch-x patch))
  (values (+ body-x (if mirrored? (- 80 x (hat-patch-width patch)) x))
          (+ body-y (hat-patch-y patch))))

; paint-hat! : any/c any/c any/c boolean? any/c -> void?
;   Paints hat in the supplied mutable state.
(define (paint-hat! patch body-x body-y mirrored? put!)
  (define w (hat-patch-width patch))
  (define-values (x0 y0) (hat-draw-origin patch body-x body-y mirrored?))
  (for* ([dy (in-range (hat-patch-height patch))] [dx (in-range w)])
    (define ink (bytes-ref (hat-patch-inks patch) (+ (* dy w) dx)))
    (when (positive? ink)
      (put! (+ x0 (if mirrored? (- (sub1 w) dx) dx)) (+ y0 dy) ink))))
