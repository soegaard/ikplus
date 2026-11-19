#lang racket/base

;;; Fight / Render
;; Cache composed fighter images and present raster/GPU resources.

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

; make-fight-renderer : any/c -> fight-renderer?
;   Allocates reusable overlay buffers and an empty palette/image cache for the supplied fight bank.
(define (make-fight-renderer bank)
  (define size (* fight-width fight-height))
  (fight-renderer bank (make-bytes size) (make-bytes (* 4 size))
                  #f #f #f #f #f))

; fight-renderer-close! : any/c -> any/c
;   Releases the cached Skia image and clears its frame key and GPU context.
(define (fight-renderer-close! renderer)
  (when (fight-renderer-image renderer)
    (skia-close! (fight-renderer-image renderer))
    (set-fight-renderer-image! renderer #f))
  (set-fight-renderer-key! renderer #f)
  (set-fight-renderer-context! renderer #f))

; fight-renderer-image! : any/c any/c boolean? [any/c] [#:hats any/c] -> any/c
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

; fight-renderer-compose! : any/c any/c any/c any/c any/c -> any/c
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
