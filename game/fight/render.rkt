#lang racket/base

;;; Fight / Cached Skia Foreground Images

;; Turns published fight displays into Skia images for CPU or GPU presentation, caching compositions
;; so repainting does not advance the game or repeat pixel work unnecessarily.
;;
;; A fight-renderer owns reusable 320-by-200 index and RGBA buffers, the current scanline palette and
;; a cached image. Its cache key includes the visible presentation and cosmetic inputs; the GPU
;; context is tracked separately because an image belongs to the context that created it. Belt
;; changes rebuild the palette, while changed pictures invoke the indexed compositor.
;;
;; make-fight-renderer allocates the buffers. fight-renderer-image! derives the key from a fight
;; display; fight-renderer-compose! supports callers supplying a key and painter directly. Both
;; return a matching cached or newly composed image. fight-renderer-close! releases the image and
;; clears its key/context when presentation ends or changes backend.

(require skia skia/gpu "composite.rkt" "state.rkt")

(provide make-fight-renderer fight-renderer-image! fight-renderer-compose! fight-renderer-close!)

(struct fight-renderer
  (bank indices rgba [palette #:mutable] [belts #:mutable]
        [key #:mutable] [context #:mutable] [image #:mutable]))
;; bank : fight-bank?
;;   Validated original poses, sprites, fonts and palettes used for composition.
;; indices : bytes?
;;   Reusable 320-by-200 palette-index overlay buffer.
;; rgba : bytes?
;;   Reusable RGBA bytes converted from the overlay and per-row palettes.
;; palette : (or/c #f bytes?)
;;   Cached scanline RGBA palettes, or #f before the first composition.
;; belts : (or/c #f (listof exact-nonnegative-integer?))
;;   Belt colors used to build the cached palette, or #f before initialization.
;; key : (or/c #f list?)
;;   Inputs identifying the cached composed frame, or #f when invalidated.
;; context : (or/c #f gpu-context?)
;;   GPU context owning the cached image, or #f for CPU rendering or an empty cache.
;; image : (or/c #f image?)
;;   Cached composed Skia image, or #f when no image has been allocated.

; make-fight-renderer : fight-bank? -> fight-renderer?
;   Allocates reusable overlay buffers and an empty palette/image cache for the supplied fight bank.
(define (make-fight-renderer bank)
  (define size (* fight-width fight-height))
  (fight-renderer bank (make-bytes size) (make-bytes (* 4 size))
                  #f #f #f #f #f))

; fight-renderer-close! : fight-renderer? -> void?
;   Releases the cached Skia image and clears its frame key and GPU context.
(define (fight-renderer-close! renderer)
  (when (fight-renderer-image renderer)
    (skia-close! (fight-renderer-image renderer))
    (set-fight-renderer-image! renderer #f))
  (set-fight-renderer-key! renderer #f)
  (set-fight-renderer-context! renderer #f))

; fight-renderer-image! : fight-renderer? fight-display? boolean? [(or/c #f gpu-context?)] [#:hats
;     (or/c #f (vectorof (or/c #f hat-patch?)))] -> image?
;   Builds a cache key from the visible fight state, pause blink phase and hats, then returns the
;   composed image.
(define (fight-renderer-image! renderer frame paused? [context #f] #:hats [hats #f])
  (define hud (fight-display-hud frame))
  (define display-paused? (or paused? (eq? (fight-hud-phase hud) 'pause)))
  (define key
    (list (fight-display-picture frame) (struct-copy fight-hud hud
                                          [master (if (and display-paused?
                                                           (bitwise-bit-set?
                                                            (fight-hud-master hud) 4))
                                                      16 0)])
          display-paused? hats))
  (fight-renderer-compose! renderer key (fight-hud-belts hud)
                           (lambda (bank pixels)
                             (compose-fight-indices! bank frame pixels
                                                     #:paused? display-paused? #:hats hats))
                           context))

; fight-renderer-compose! : fight-renderer? any/c (listof (integer-in 0 #xfff)) (-> fight-bank? bytes?
;     any/c) (or/c #f gpu-context?) -> image?
;   Reuses a matching image or invokes the painter, refreshes belt colors and creates a CPU or GPU
;   image from the result.
(define (fight-renderer-compose! renderer key belts paint! context)
  (unless (and (eq? context (fight-renderer-context renderer))
               (equal? key (fight-renderer-key renderer)))
    (define bank (fight-renderer-bank renderer))
    (unless (equal? belts (fight-renderer-belts renderer))
      (set-fight-renderer-palette! renderer (make-fight-palette bank belts))
      (set-fight-renderer-belts! renderer belts))
    (define pixels (fight-renderer-indices renderer))
    (define rgba (fight-renderer-rgba renderer))
    (paint! bank pixels)
    (fight-indices->rgba! pixels (fight-renderer-palette renderer) rgba)
    (define next
      (if context
          (with-skia ([im (rgba-bytes->image fight-width fight-height rgba #:premultiplied? #t)])
            (gpu-upload-image context im #:budgeted? #f))
          (rgba-bytes->image fight-width fight-height rgba #:premultiplied? #t)))
    (fight-renderer-close! renderer)
    (set-fight-renderer-key! renderer key)
    (set-fight-renderer-context! renderer context)
    (set-fight-renderer-image! renderer next))
  (fight-renderer-image renderer))
