#lang racket/base

;;; Title / Cached Images and Current Help Overlay

;; Converts the title model's planar pixels and visible palette into a Skia image, then provides the
;; current game's help overlay for the original help-card stage. Model advancement remains entirely
;; in title/model.rkt.
;;
;; A title-renderer owns a reusable 320-by-200 RGBA buffer and cached image tagged with model
;; revision and GPU context. Unchanged revisions reuse the image; context changes require a new
;; resource. The decoded CPU bytes also support checking whether snow may occupy background locations
;; without covering title artwork.
;;
;; make-title-renderer allocates staging state, title-renderer-image! decodes/uploads when needed and
;; can report timing spans, and title-renderer-close! releases the cache.
;; title-renderer-empty-background? supplies the decorative occupancy query. draw-title-help!
;; overlays the application-specific keyboard/controller commands during the original help
;; presentation.

(require skia skia/gpu
         "model.rkt" "planar.rkt")

(provide make-title-renderer title-renderer-image! title-renderer-close!
         title-renderer-empty-background? draw-title-help!)

(struct title-renderer (pixels [revision #:mutable] [context #:mutable] [image #:mutable])
  #:transparent)
;; pixels : bytes?
;;   Reusable 320-by-200 RGBA buffer decoded from the planar title model.
;; revision : (or/c #f exact-nonnegative-integer?)
;;   Model publication revision represented by the cached image, or #f after invalidation.
;; context : (or/c #f gpu-context?)
;;   GPU context owning the cached upload, or #f for a raster image.
;; image : (or/c #f image?)
;;   Cached Skia image for the last decoded title frame, or #f before rendering or after close.

; make-title-renderer : -> title-renderer?
;   Allocates an RGBA staging buffer with no cached image or model revision.
(define (make-title-renderer)
  (title-renderer (make-bytes (* raster-width raster-height 4)) #f #f #f))

; title-renderer-close! : title-renderer? -> void?
;   Releases the cached image and invalidates its context and revision while retaining the staging
;   buffer.
(define (title-renderer-close! cache)
  (when (title-renderer-image cache)
    (skia-close! (title-renderer-image cache))
    (set-title-renderer-image! cache #f))
  (set-title-renderer-context! cache #f)
  (set-title-renderer-revision! cache #f))

; title-renderer-image! : title-renderer? title-state? [(or/c #f gpu-context?)] [#:trace (or/c #f (->
;     symbol? real? real? any/c))] -> image?
;   Reuses an unchanged frame or decodes and uploads a new one, optionally tracing decode, copy and
;   upload durations.
(define (title-renderer-image! cache state [context #f] #:trace [trace #f])
  (define revision (title-frame-revision state))
  (unless (and (eq? context (title-renderer-context cache))
               (equal? revision (title-renderer-revision cache)))
    (define pixels (title-renderer-pixels cache))
    (define (measure name thunk)
      (cond
        [trace
         (define start (current-inexact-milliseconds))
         (begin0 (thunk) (trace name start (current-inexact-milliseconds)))]
        [else (thunk)]))
    (measure 'title-decode (lambda () (title-write-rgba! state pixels)))
    (define (image-from-frame)
      (rgba-bytes->image raster-width raster-height pixels))
    (define next
      (cond
        [context
         (with-skia ([im (measure 'title-image-copy image-from-frame)])
           (measure 'title-upload (lambda () (gpu-upload-image context im #:budgeted? #f))))]
        [else (measure 'title-image-copy image-from-frame)]))
    (title-renderer-close! cache)
    (set-title-renderer-image! cache next)
    (set-title-renderer-context! cache context)
    (set-title-renderer-revision! cache revision))
  (title-renderer-image cache))

;; Check the decoded CPU frame at the few points snow can touch. A margin
;; around the two-pixel stamp keeps flakes out of glyph holes and edges.

; title-renderer-empty-background? : title-renderer? exact-integer? exact-integer? -> boolean?
;   Check the decoded CPU frame at the few points snow can touch.
(define (title-renderer-empty-background? cache x y)
  (and (title-renderer-image cache)
       (<= 2 x (- raster-width 4)) (<= 2 y (- raster-height 4))
       (let ([pixels (title-renderer-pixels cache)])
         (for*/and ([row (in-range (- y 2) (+ y 4))]
                    [col (in-range (- x 2) (+ x 4))])
           (define i (* 4 (+ (* row raster-width) col)))
           (and (zero? (bytes-ref pixels i))
                (zero? (bytes-ref pixels (+ i 1)))
                (zero? (bytes-ref pixels (+ i 2))))))))

; help-sections : (listof (listof string?))
;   Application-specific help headings and keyboard/controller commands shown over the original title
;   help stage.
(define help-sections
  '(("TITLE"
     "LEFT/RIGHT  PLAYER COUNT"
     "ENTER/SPACE/START  PLAY"
     "H TOP 50  B BALLS  O BOMBS")
    ("FIGHT AND BONUSES"
     "ARROWS/D-PAD  MOVE/SHIELD"
     "SPACE/PAD A OR B  FIRE"
     "F6-F10 SPEED   B BELT"
     "T TROUSERS ROUNDS 1-4")
    ("SHORTCUTS"
     "P/START PAUSE   N STEP"
     "R RESTART   ESC BACK/QUIT"
     "M SOUND   F3 MUSIC"
     "F1 DIAGNOSTICS   F FPS")))

; draw-title-help! : canvas? title-state? (-> string? exact-integer? exact-integer? paint? any/c)
;     [#:show? boolean?] -> void?
;   Stage 30 copies the Amiga help bitmap.
(define (draw-title-help! canvas state draw-text #:show? [show? #t])
  ;; Stage 30 copies the Amiga help bitmap. Its palette in slots 8–15
  ;; supplies the fade timing for this card in the following stage.
  (when (>= (title-state-stage state) 30)
    (define light
      (for*/fold ([light 0]) ([word (in-list (list-tail (title-visible-words state) 8))]
                              [shift (in-list '(0 -4 -8))])
        (max light (bitwise-and #xf (arithmetic-shift word shift)))))
    (when (positive? light)
      (with-skia ([black (make-paint #:color 'black)])
        (draw-rect! canvas 80 40 160 120 black))
      (when show?
        (define alpha (* light 17))
        (with-skia ([text-paint (make-paint #:color (rgba 255 255 255 alpha))]
                    [rule (make-paint #:color (rgba 255 204 80 alpha))])
          (draw-rect! canvas 52 40 216 1 rule)
          (draw-rect! canvas 52 159 216 1 rule)
          (for/fold ([y 43]) ([section (in-list help-sections)])
            (define heading (car section))
            (draw-text heading (- 160 (* 4 (string-length heading))) y text-paint)
            (for ([line (in-list (cdr section))] [row (in-naturals 1)])
              (draw-text line 56 (+ y (* 8 row)) text-paint))
            (+ y (* 8 (length section)) 1))))))
  (void))
