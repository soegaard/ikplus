#lang racket/base

;;; Christmas / Pose-Relative Hat Pixels

;; Defines the pure hat geometry shared by indexed fighter composition and Skia decoration drawing. A
;; hat-patch stores a cropped rectangle relative to the unmirrored 80-pixel fighter canvas and a
;; row-major byte string of ink indices.
;;
;; Ink zero is transparent; inks 1..4 select red, dark red, white and trim shading from hat-rgb12.
;; Mirroring must reflect the placement across the full fighter width as well as reverse the patch
;; pixels, rather than reflecting only the cropped hat rectangle.
;;
;; hat-draw-origin computes the screen origin for normal or mirrored placement. paint-hat! visits
;; each opaque pixel through a supplied writer, allowing different renderers to share placement and
;; transparency without depending on Skia or modifying collision masks.

(provide (struct-out hat-patch) hat-rgb12 hat-draw-origin paint-hat!)

;; Inks 1..4 are red, dark red, white and trim shadow. Ink 0 is transparent.

; hat-rgb12 : (vectorof (integer-in 0 #xfff))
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

; hat-draw-origin : hat-patch? exact-integer? exact-integer? boolean? -> (values exact-integer?
;     exact-integer?)
;   Converts a pose-relative hat offset to screen coordinates, reflecting it across the fighter's
;   80-pixel width when mirrored.
(define (hat-draw-origin patch body-x body-y mirrored?)
  (define x (hat-patch-x patch))
  (values (+ body-x (if mirrored? (- 80 x (hat-patch-width patch)) x))
          (+ body-y (hat-patch-y patch))))

; paint-hat! : hat-patch? exact-integer? exact-integer? boolean? (-> exact-integer? exact-integer?
;     (integer-in 1 4) any/c) -> void?
;   Sends each opaque hat pixel to the supplied writer, applying the fighter's screen position and
;   mirroring.
(define (paint-hat! patch body-x body-y mirrored? put!)
  (define w (hat-patch-width patch))
  (define-values (x0 y0) (hat-draw-origin patch body-x body-y mirrored?))
  (for* ([dy (in-range (hat-patch-height patch))] [dx (in-range w)])
    (define ink (bytes-ref (hat-patch-inks patch) (+ (* dy w) dx)))
    (when (positive? ink)
      (put! (+ x0 (if mirrored? (- (sub1 w) dx) dx)) (+ y0 dy) ink))))
