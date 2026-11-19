#lang racket/base

;;; Christmas / Hats
;; Pure hat patch placement, mirroring and palette inks.

(provide (struct-out hat-patch) hat-rgb12 hat-draw-origin paint-hat!)

;; Inks 1..4 are red, dark red, white and trim shadow. Ink 0 is transparent.

; hat-rgb12 : vector?
;   Four twelve-bit RGB colors for hat inks 1 through 4: bright red, dark red, white and shading.
(define hat-rgb12 '#(#xd12 #x813 #xfff #xabc))
(struct hat-patch (x y width height inks) #:transparent)
;; x : exact-integer?
;;   Left offset of the cropped hat relative to the fighter's unmirrored 80-pixel-wide artwork.
;; y : exact-integer?
;;   Top offset of the cropped hat relative to the fighter artwork.
;; width : exact-integer?
;;   Number of pixels in each row of the cropped patch.
;; height : exact-integer?
;;   Number of pixel rows in the cropped patch.
;; inks : bytes?
;;   Row-major hat color indices; zero leaves the underlying fighter pixel unchanged.

; hat-draw-origin : any/c any/c any/c boolean? -> (values number? number?)
;   Converts a pose-relative hat offset to screen coordinates, reflecting it across the fighter's
;   80-pixel width when mirrored.
(define (hat-draw-origin patch body-x body-y mirrored?)
  (define x (hat-patch-x patch))
  (values (+ body-x (if mirrored? (- 80 x (hat-patch-width patch)) x))
          (+ body-y (hat-patch-y patch))))

; paint-hat! : any/c any/c any/c boolean? any/c -> void?
;   Sends each opaque hat pixel to the supplied writer, applying the fighter's screen position and
;   mirroring.
(define (paint-hat! patch body-x body-y mirrored? put!)
  (define w (hat-patch-width patch))
  (define-values (x0 y0) (hat-draw-origin patch body-x body-y mirrored?))
  (for* ([dy (in-range (hat-patch-height patch))] [dx (in-range w)])
    (define ink (bytes-ref (hat-patch-inks patch) (+ (* dy w) dx)))
    (when (positive? ink)
      (put! (+ x0 (if mirrored? (- (sub1 w) dx) dx)) (+ y0 dy) ink))))
