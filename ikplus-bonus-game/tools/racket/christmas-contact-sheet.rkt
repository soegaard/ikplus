#lang racket/base

;;; Tools / Racket / Christmas Contact Sheet
;; Draw a reference sheet for seasonal sprite placement.

(require racket/class racket/cmdline racket/file racket/format racket/runtime-path
         (prefix-in draw: racket/draw)
         skia skia/bitmap
         "../../christmas/assets.rkt" "../../christmas/render.rkt" "../../fight/bank.rkt")

; original-atlas : path?
;   Anchors the original atlas to this module, independent of the process working directory.
(define-runtime-path original-atlas "../../assets/balls_and_head_atlas.png")

; pose-inks : vector?
;   Holds pose inks for the operations in this module.
(define pose-inks '#(#x000000 #xffbb99 #xdddddd #x999999 #x0e0e10 #xba6746 #xed202b #x747474))

; pose-image : any/c -> any/c
;   Exercises pose image using the explicit fixtures or arguments supplied by this check.
(define (pose-image pose)
  (define rgba (make-bytes (* 80 96 4)))
  (for ([ink (in-bytes (pose-data-pixels pose))] [i (in-range 0 (bytes-length rgba) 4)]
                                                 #:when (positive? ink))
    (define rgb (vector-ref pose-inks ink))
    (for ([j (in-range i (+ i 3))] [shift '(-16 -8 0)])
      (bytes-set! rgba j (bitwise-and #xff (arithmetic-shift rgb shift))))
    (bytes-set! rgba (+ i 3) 255))
  (rgba-bytes->image 80 96 rgba #:premultiplied? #t))

; labelled-png : any/c any/c any/c -> void?
;   Exercises labelled png using the explicit fixtures or arguments supplied by this check.
(define (labelled-png surface labels path)
  (define bitmap (surface->bitmap surface))
  (define dc (new draw:bitmap-dc% [bitmap bitmap]))
  (send dc set-text-foreground (draw:make-color 233 239 249))
  (for ([label (in-list labels)])
    (apply dynamic-send dc 'draw-text label))
  (send dc set-bitmap #f)
  (unless (send bitmap save-file path 'png)
    (error 'christmas-contact-sheet "could not write ~a" path)))

; write-hat-sheet : any/c any/c any/c any/c any/c any/c -> any/c
;   Exercises write hat sheet using the explicit fixtures or arguments supplied by this check.
(define (write-hat-sheet renderer bank start count directory scale)
  (define columns 4)
  (define columns-per-pose 4)
  (define cell-width (+ (* 80 columns-per-pose) 8))
  (define cell-height 118)
  (with-skia ([sheet (make-surface (* scale columns cell-width)
                                   (* scale cell-height (ceiling (/ count columns))))]
              [tile (make-paint #:color "#66696e")])
    (define canvas (surface-canvas sheet))
    (canvas-clear! canvas "#171b24")
    (canvas-scale! canvas scale scale)
    (define labels
      (for/list ([i (in-range count)])
        (define id (+ start i))
        (define x0 (* (modulo i columns) cell-width))
        (define y0 (* (quotient i columns) cell-height))
        (define pose (bank-pose bank id))
        (with-skia ([body (pose-image pose)])
          (for ([column (in-range columns-per-pose)])
            (define mirrored? (>= column 2))
            (define x (+ x0 2 (* column 81)))
            (define y (+ y0 19))
            (draw-rect canvas x y 80 96 tile)
            (if mirrored?
                (with-canvas-state canvas
                  (canvas-translate! canvas (+ x 80) y)
                  (canvas-scale! canvas -1 1)
                  (draw-image-rect canvas body 0 0 80 96 #:sampling 'nearest))
                (draw-image-rect canvas body x y 80 96 #:sampling 'nearest))
            (when (odd? column)
              (draw-christmas-hat! canvas renderer id x y mirrored?))))
        (list (format "$~a  original / Christmas, mirrored pair"
                      (~r id #:base 16 #:min-width 2 #:pad-string "0"))
              (* scale (+ x0 4)) (* scale (+ y0 2)))))
    (labelled-png sheet labels (build-path directory (format "hats-from-~a.png" start)))))

; write-bauble-sheet : any/c any/c -> any/c
;   Exercises write bauble sheet using the explicit fixtures or arguments supplied by this check.
(define (write-bauble-sheet renderer directory)
  (define tile-width 18)
  (define tile-height 12)
  (define scale 4)
  (with-skia ([sheet (make-surface (* scale 2 9 tile-width) (* scale 8 tile-height))]
              [original (image-from-file original-atlas)])
    (define canvas (surface-canvas sheet))
    (canvas-clear! canvas "#494e58")
    (canvas-scale! canvas scale scale)
    (for* ([design (in-range 8)] [phase (in-range 9)] [festive? '(#f #t)])
      (define x (+ phase (if festive? 9 0)))
      (draw-image-subrect canvas (if festive? (christmas-bauble-image renderer) original)
                          (* 16 phase) (* 11 design) 16 11
                          (* x tile-width) (* design tile-height) 16 11 #:sampling 'nearest))
    (save-png sheet (build-path directory "baubles.png") #:exists 'replace)))

(module+ main

  ; scale : any/c
  ;   Defines scale in the representation used by this module.
  (define scale 1)

  ; directory : any/c
  ;   Holds directory for the operations in this module.
  (define directory
    (command-line
     #:once-each [("--double") "Export the hat sheets at double scale" (set! scale 2)]
     #:args (directory) directory))
  (make-directory* directory)

  ; bank : any/c
  ;   Holds bank for the operations in this module.
  (define bank (load-fight-bank))

  ; renderer : any/c
  ;   Holds renderer for the operations in this module.
  (define renderer (make-christmas-renderer))
  (dynamic-wind
   void
   (lambda ()
     (for ([start (in-range 0 96 12)]) (write-hat-sheet renderer bank start 12 directory scale))
     (write-bauble-sheet renderer directory))
   (lambda () (christmas-renderer-close! renderer))))
