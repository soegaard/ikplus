#lang racket/base

(require racket/match skia skia/gpu
         "assets.rkt" "hats.rkt" "state.rkt")

(provide make-christmas-renderer christmas-renderer-hats
         christmas-renderer-close-gpu! christmas-renderer-close!
         christmas-bauble-image draw-christmas-hat! draw-christmas-tree! draw-christmas-snow!)

(struct holiday-images (decorations baubles) #:transparent)
(struct christmas-renderer (art cpu [gpu #:mutable] [context #:mutable]))

;; One small texture holds the static scenery trim, hat patches and stamps.
(define hat-columns 16)
(define sheet-width (* hat-columns hat-cell-size))
(define hats-y 200)
(define stamps-y (+ hats-y (* 6 hat-cell-size)))
(define bulbs-y (+ stamps-y 2))
(define tree-left 227)
(define tree-top 16)
(define tree-width (- 320 tree-left))
(define tree-height 75)
(define sheet-height (+ bulbs-y tree-height))

(define (hat-source pose)
  (values (* (modulo pose hat-columns) hat-cell-size)
          (+ hats-y (* (quotient pose hat-columns) hat-cell-size))))

(define hues '#hash((red . 0) (amber . 1) (green . 2) (white . 3)))
(define dim-light-colours '#(#xb25 #xb74 #x297 #x99a))
(define bright-light-colours '#(#xf45 #xfda #x7fd #xfff))
(define snow-src (list 0 stamps-y 1 1))
(define near-snow-src (list 1 stamps-y 2 2))

(define (make-decorations art)
  (define bytes (make-bytes (* sheet-width sheet-height 4)))
  (define (put! x y rgb)
    (define i (* 4 (+ x (* y sheet-width))))
    (for ([j (in-range i (+ i 3))] [shift '(-8 -4 0)])
      (bytes-set! bytes j (* 17 (bitwise-and #xf (arithmetic-shift rgb shift)))))
    (bytes-set! bytes (+ i 3) 255))

  (for ([cap (in-list (christmas-art-caps art))])
    (match-define (list x y width) cap)
    (for ([dx (in-range width)])
      (put! (+ x dx) y (if (or (zero? dx) (= dx (sub1 width))) #x8ab #xdee)))
    (for ([dx (in-range 1 (sub1 width))] #:when (not (zero? (modulo dx 4))))
      (put! (+ x dx) (add1 y) #x8ab)))
  (for ([strand (in-list (christmas-art-strands art))])
    (for ([left (in-list strand)] [right (in-list (cdr strand))])
      (define x0 (tree-light-x left))
      (define y0 (tree-light-y left))
      (define dx (- (tree-light-x right) x0))
      (define dy (- (tree-light-y right) y0))
      (for ([i (in-range dx)])
        (put! (+ x0 i) (+ y0 (round (/ (* dy i) dx))) #x232))))
  (for ([patch (in-vector (christmas-art-hats art))] [pose (in-naturals)] #:when patch)
    (define-values (x y) (hat-source pose))
    (paint-hat! patch (- x (hat-patch-x patch)) (- y (hat-patch-y patch)) #f
                (lambda (px py ink) (put! px py (vector-ref hat-rgb12 (sub1 ink))))))

  (put! 0 stamps-y #x9bc)
  (put! 1 stamps-y #xeff)
  (put! 2 (add1 stamps-y) #xbde)
  ;; Bake four versions of the same tree lights into the texture, so
  ;; painting them is one cropped blit with no per-bulb allocation.
  (for* ([phase (in-range 4)]
         [strand (in-list (christmas-art-strands art))]
         [light (in-list strand)])
    (define x (+ (* phase tree-width) (- (tree-light-x light) tree-left 1)))
    (define y (+ bulbs-y (- (tree-light-y light) tree-top)))
    (define hue (hash-ref hues (tree-light-hue light)))
    (define bright? (<= (modulo (- (tree-light-group light) phase) 4) 1))
    (define colour (vector-ref (if bright? bright-light-colours dim-light-colours) hue))
    (put! (add1 x) y #x222)
    (put! x (add1 y) #x222)
    (put! (add1 x) (add1 y) (if bright? #xffe colour))
    (put! (+ x 2) (add1 y) #x222)
    (put! x (+ y 2) #x222)
    (put! (add1 x) (+ y 2) colour)
    (put! (+ x 2) (+ y 2) #x232)
    (put! (add1 x) (+ y 3) (vector-ref dim-light-colours hue)))
  (rgba-bytes->image sheet-width sheet-height bytes #:premultiplied? #t))

(define (make-christmas-renderer [art (load-christmas-art)])
  (define decorations (make-decorations art))
  (with-handlers ([exn:fail? (lambda (e) (skia-close! decorations) (raise e))])
    (define baubles (image-from-file christmas-bauble-path))
    (unless (and (= (image-width baubles) 144) (= (image-height baubles) 88))
      (skia-close! baubles)
      (error 'make-christmas-renderer "expected a 144x88 bauble atlas"))
    (christmas-renderer art (holiday-images decorations baubles) #f #f)))

(define (christmas-renderer-hats renderer)
  (christmas-art-hats (christmas-renderer-art renderer)))

(define (close-images! images)
  (skia-close! (holiday-images-baubles images))
  (skia-close! (holiday-images-decorations images)))

(define (christmas-renderer-close-gpu! renderer)
  (when (christmas-renderer-gpu renderer)
    (close-images! (christmas-renderer-gpu renderer))
    (set-christmas-renderer-gpu! renderer #f)
    (set-christmas-renderer-context! renderer #f)))

(define (christmas-renderer-close! renderer)
  (christmas-renderer-close-gpu! renderer)
  (close-images! (christmas-renderer-cpu renderer)))

(define (images-for renderer context)
  (define cpu (christmas-renderer-cpu renderer))
  (cond
    [(not context) cpu]
    [else
     (unless (eq? context (christmas-renderer-context renderer))
       (christmas-renderer-close-gpu! renderer)
       (define decorations (gpu-upload-image context (holiday-images-decorations cpu)))
       (with-handlers ([exn:fail? (lambda (e) (skia-close! decorations) (raise e))])
         (define baubles (gpu-upload-image context (holiday-images-baubles cpu)))
         (set-christmas-renderer-gpu! renderer (holiday-images decorations baubles))
         (set-christmas-renderer-context! renderer context)))
     (christmas-renderer-gpu renderer)]))

(define (christmas-bauble-image renderer [context #f])
  (holiday-images-baubles (images-for renderer context)))

(define (draw-christmas-hat! canvas renderer pose x y mirrored? [context #f])
  (define patch (vector-ref (christmas-renderer-hats renderer) pose))
  (when patch
    (define im (holiday-images-decorations (images-for renderer context)))
    (define-values (sx sy) (hat-source pose))
    (define-values (dx dy) (hat-draw-origin patch x y mirrored?))
    (define w (hat-patch-width patch))
    (define h (hat-patch-height patch))
    (if mirrored?
        (with-canvas-state canvas
          (canvas-translate! canvas (+ dx w) dy)
          (canvas-scale! canvas -1 1)
          (draw-image-subrect canvas im sx sy w h 0 0 w h #:sampling 'nearest))
        (draw-image-subrect canvas im sx sy w h dx dy w h #:sampling 'nearest))))

(define (draw-christmas-tree! canvas renderer tick [context #f])
  (define im (holiday-images-decorations (images-for renderer context)))
  (draw-image-subrect canvas im 0 0 320 200 0 0 320 200 #:sampling 'nearest)
  (define phase (christmas-light-phase tick))
  (draw-image-subrect canvas im (* phase tree-width) bulbs-y tree-width tree-height
                      tree-left tree-top tree-width tree-height #:sampling 'nearest))

(define (draw-christmas-snow! canvas renderer tick [context #f] #:background? [background? #f])
  (define-values (transforms sources)
    (for/fold ([transforms '()] [sources '()]) ([flake (in-list (christmas-snowfall tick))])
      (define x (snow-pixel-x flake))
      (define y (snow-pixel-y flake))
      (cond
        [(if background? (background? x y) (<= 16 y 190))
         (values (cons (make-atlas-transform x y) transforms)
                 (cons (if (snow-pixel-near? flake) near-snow-src snow-src) sources))]
        [else (values transforms sources)])))
  (unless (null? transforms)
    (draw-atlas canvas (holiday-images-decorations (images-for renderer context))
                transforms sources #:sampling 'nearest)))
