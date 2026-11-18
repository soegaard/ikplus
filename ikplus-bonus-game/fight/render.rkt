#lang racket/base

;;; Fight / Render
;; Cache composed fighter images and present raster/GPU resources.

(require skia skia/gpu "composite.rkt" "state.rkt")

(provide make-fight-renderer fight-renderer-image! fight-renderer-compose! fight-renderer-close!)

(struct fight-renderer
  (bank indices rgba [palette #:mutable] [belts #:mutable]
        [key #:mutable] [context #:mutable] [image #:mutable]))
;; bank : fight-bank?
;;   Bank retained by the fight renderer record.
;; indices : bytes?
;;   Indices retained by the fight renderer record.
;; rgba : bytes?
;;   Rgba retained by the fight renderer record.
;; palette : (or/c #f bytes?)
;;   Palette retained by the fight renderer record.
;; belts : (or/c #f (listof exact-nonnegative-integer?))
;;   Belts retained by the fight renderer record.
;; key : (or/c #f list?)
;;   Key retained by the fight renderer record.
;; context : (or/c #f gpu-context?)
;;   Context retained by the fight renderer record.
;; image : (or/c #f image?)
;;   Image retained by the fight renderer record.

; make-fight-renderer : any/c -> fight-renderer?
;   Creates fight renderer for the supplied arguments.
(define (make-fight-renderer bank)
  (define size (* fight-width fight-height))
  (fight-renderer bank (make-bytes size) (make-bytes (* 4 size))
                  #f #f #f #f #f))

; fight-renderer-close! : any/c -> any/c
;   Applies fight renderer close to the supplied mutable state.
(define (fight-renderer-close! renderer)
  (when (fight-renderer-image renderer)
    (skia-close! (fight-renderer-image renderer))
    (set-fight-renderer-image! renderer #f))
  (set-fight-renderer-key! renderer #f)
  (set-fight-renderer-context! renderer #f))

; fight-renderer-image! : any/c any/c boolean? [any/c] [#:hats any/c] -> any/c
;   Applies fight renderer image to the supplied mutable state.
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
;   Applies fight renderer compose to the supplied mutable state.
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
