#lang racket/base

;;; Christmas / Decoration Atlases and Drawing

;; Builds and draws seasonal snow, Santa hats, tree lights and ball replacements. Static trim, pose
;; hats, snow stamps and four bulb phases share a small decoration atlas, reducing work during
;; repeated scene paints.
;;
;; A christmas-renderer owns decoded christmas-art plus CPU images and optional GPU uploads. Uploads
;; are cached per GPU context and replaced when the context changes. Hat patches also remain
;; available to the indexed fight compositor. Snow positions come from the independent weather model
;; and may be filtered through an optional title-background occupancy query.
;;
;; make-christmas-renderer prepares assets; christmas-bauble-image selects a CPU/GPU ornament atlas.
;; draw-christmas-hat!, draw-christmas-tree! and draw-christmas-snow! paint current decoration.
;; christmas-renderer-hats exposes pure patches. The GPU-only and full close operations release
;; images in the appropriate context lifecycle.

(require racket/match skia skia/gpu
         "assets.rkt" "hats.rkt" "state.rkt")

(provide make-christmas-renderer christmas-renderer-hats
         christmas-renderer-close-gpu! christmas-renderer-close!
         christmas-bauble-image draw-christmas-hat! draw-christmas-tree! draw-christmas-snow!)

(struct holiday-images (decorations baubles) #:transparent)
;; decorations : image?
;;   Skia atlas containing snow ledges, light wires, pose hats, snow stamps and twinkling bulbs.
;; baubles : image?
;;   Skia atlas replacing the bonus balls with Christmas ornaments.
(struct christmas-renderer (art cpu [gpu #:mutable] [context #:mutable]))
;; art : christmas-art?
;;   Decoded hat placements, tree-light strands and snow-ledge specification.
;; cpu : holiday-images?
;;   Raster images retained as the source for drawing and GPU uploads.
;; gpu : (or/c #f holiday-images?)
;;   Uploaded decoration and bauble images, or #f before a GPU context is used.
;; context : (or/c #f gpu-context?)
;;   GPU context owning the uploaded images; a context change invalidates that cache.

;; One small texture holds the static scenery trim, hat patches and stamps.

; hat-columns : exact-integer?
;   Number of pose-hat cells placed across the decoration atlas.
(define hat-columns 16)

; sheet-width : exact-positive-integer?
;   Decoration atlas width in pixels, covering sixteen hat cells.
(define sheet-width (* hat-columns hat-cell-size))

; hats-y : exact-integer?
;   First atlas row reserved for hats, below the 320-by-200 scenery overlay.
(define hats-y 200)

; stamps-y : exact-nonnegative-integer?
;   First atlas row containing the small snowfall stamps, after the six rows of hat cells.
(define stamps-y (+ hats-y (* 6 hat-cell-size)))

; bulbs-y : exact-nonnegative-integer?
;   First atlas row containing the four tree-light phases.
(define bulbs-y (+ stamps-y 2))

; tree-left : exact-integer?
;   Screen X of the rectangle containing the animated tree bulbs.
(define tree-left 227)

; tree-top : exact-integer?
;   Screen Y of the rectangle containing the animated tree bulbs.
(define tree-top 16)

; tree-width : exact-positive-integer?
;   Pixel width of one light-phase rectangle, extending from the tree's left edge to the screen edge.
(define tree-width (- 320 tree-left))

; tree-height : exact-integer?
;   Pixel height of one light-phase rectangle.
(define tree-height 75)

; sheet-height : exact-positive-integer?
;   Total atlas height through the final bulb-animation row.
(define sheet-height (+ bulbs-y tree-height))

; hat-source : (integer-in 0 95) -> (values exact-nonnegative-integer? exact-nonnegative-integer?)
;   Returns the atlas X and Y coordinates of the requested fighter pose's hat cell.
(define (hat-source pose)
  (values (* (modulo pose hat-columns) hat-cell-size)
          (+ hats-y (* (quotient pose hat-columns) hat-cell-size))))

; hues : (hash/c symbol? (integer-in 0 3))
;   Maps the four bulb color names to palette indices.
(define hues '#hash((red . 0) (amber . 1) (green . 2) (white . 3)))

; dim-light-colours : (vectorof (integer-in 0 #xfff))
;   Twelve-bit RGB colors used while a bulb's twinkle group is dim.
(define dim-light-colours '#(#xb25 #xb74 #x297 #x99a))

; bright-light-colours : (vectorof (integer-in 0 #xfff))
;   Twelve-bit RGB colors used while a bulb's twinkle group is bright.
(define bright-light-colours '#(#xf45 #xfda #x7fd #xfff))

; snow-src : (list/c exact-nonnegative-integer? exact-nonnegative-integer? exact-positive-integer?
;     exact-positive-integer?)
;   Atlas rectangle for the one-pixel distant snow stamp.
(define snow-src (list 0 stamps-y 1 1))

; near-snow-src : (list/c exact-nonnegative-integer? exact-nonnegative-integer?
;     exact-positive-integer? exact-positive-integer?)
;   Atlas rectangle for the two-by-two foreground snow stamp.
(define near-snow-src (list 1 stamps-y 2 2))

; make-decorations : christmas-art? -> image?
;   Builds a transparent RGBA atlas from the snow ledges, wires, positioned hats and four bulb phases.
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

; make-christmas-renderer : [christmas-art?] -> christmas-renderer?
;   Builds decoration images and loads the validated bauble atlas, cleaning up allocated images on
;   failure.
(define (make-christmas-renderer [art (load-christmas-art)])
  (define decorations (make-decorations art))
  (with-handlers ([exn:fail? (lambda (e) (skia-close! decorations) (raise e))])
    (define baubles (image-from-file christmas-bauble-path))
    (unless (and (= (image-width baubles) 144) (= (image-height baubles) 88))
      (skia-close! baubles)
      (error 'make-christmas-renderer "expected a 144x88 bauble atlas"))
    (christmas-renderer art (holiday-images decorations baubles) #f #f)))

; christmas-renderer-hats : christmas-renderer? -> (vectorof (or/c #f hat-patch?))
;   Returns the pose-indexed hat patches for use by fighter compositing.
(define (christmas-renderer-hats renderer)
  (christmas-art-hats (christmas-renderer-art renderer)))

; close-images! : holiday-images? -> void?
;   Releases both Skia images in a holiday image set.
(define (close-images! images)
  (skia-close! (holiday-images-baubles images))
  (skia-close! (holiday-images-decorations images)))

; christmas-renderer-close-gpu! : christmas-renderer? -> void?
;   Releases uploaded images and clears their owning-context reference.
(define (christmas-renderer-close-gpu! renderer)
  (when (christmas-renderer-gpu renderer)
    (close-images! (christmas-renderer-gpu renderer))
    (set-christmas-renderer-gpu! renderer #f)
    (set-christmas-renderer-context! renderer #f)))

; christmas-renderer-close! : christmas-renderer? -> void?
;   Releases both uploaded and raster Christmas images.
(define (christmas-renderer-close! renderer)
  (christmas-renderer-close-gpu! renderer)
  (close-images! (christmas-renderer-cpu renderer)))

; images-for : christmas-renderer? (or/c #f gpu-context?) -> holiday-images?
;   Returns raster images or lazily uploads them to the requested GPU context, replacing an obsolete
;   upload cache.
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

; christmas-bauble-image : christmas-renderer? [(or/c #f gpu-context?)] -> image?
;   Returns the ornament atlas suitable for the requested raster or GPU context.
(define (christmas-bauble-image renderer [context #f])
  (holiday-images-baubles (images-for renderer context)))

; draw-christmas-hat! : canvas? christmas-renderer? (integer-in 0 95) exact-integer? exact-integer?
;     boolean? [(or/c #f gpu-context?)] -> void?
;   Draws the requested pose's hat at the fighter's position, mirroring its pixels and skipping
;   hatless poses.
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
          (draw-image-subrect! canvas im sx sy w h 0 0 w h #:sampling 'nearest))
        (draw-image-subrect! canvas im sx sy w h dx dy w h #:sampling 'nearest))))

; draw-christmas-tree! : canvas? christmas-renderer? exact-nonnegative-integer? [(or/c #f
;     gpu-context?)] -> void?
;   Draws static snow ledges and wires, then overlays the current twinkling bulb phase.
(define (draw-christmas-tree! canvas renderer tick [context #f])
  (define im (holiday-images-decorations (images-for renderer context)))
  (draw-image-subrect! canvas im 0 0 320 200 0 0 320 200 #:sampling 'nearest)
  (define phase (christmas-light-phase tick))
  (draw-image-subrect! canvas im (* phase tree-width) bulbs-y tree-width tree-height
                       tree-left tree-top tree-width tree-height #:sampling 'nearest))

; draw-christmas-snow! : canvas? christmas-renderer? exact-nonnegative-integer? [(or/c #f
;     gpu-context?)] [#:background? (or/c #f (-> exact-integer? exact-integer? boolean?))] -> void?
;   Draws the deterministic flakes that pass the optional background mask or the default courtyard
;   bounds.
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
    (draw-atlas! canvas (holiday-images-decorations (images-for renderer context))
                 transforms sources #:sampling 'nearest)))
