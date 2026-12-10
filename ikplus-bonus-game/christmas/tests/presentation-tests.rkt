#lang racket/base

;;; Christmas / Cosmetic Pixels and Resource Tests

;; Checks hat placement, ornament artwork, lights and snow through the same painters used by
;; gameplay. Fixtures isolate fighter bodies and compare indexed or RGBA output with seasonal art
;; enabled and disabled.
;;
;; Tests verify reflection across the full fighter canvas, preservation of original floor rows and
;; bomb props, and that opaque hat pixels do not expand collision coverage. A frozen-frame toggle
;; must invalidate its image cache. The combined festive scene is compared on raster and two
;; successive Metal contexts, exercising upload replacement as well as pixel equality.
;;
;; Run with raco test using Skia. No live campaign or audio playback is required.

(require rackunit racket/runtime-path skia skia/gpu
         "../assets.rkt" "../hats.rkt" "../render.rkt"
         "../../fight/bank.rkt" "../../fight/composite.rkt" "../../fight/render.rkt"
         "../../fight/palette-indices.rkt" "../../fight/session.rkt" "../../fight/state.rkt"
         "../../bonus/ball/world.rkt" "../../bonus/ball/shield.rkt"
         "../../bonus/ball/collision.rkt")

; courtyard : path?
;   Original courtyard PNG used as the background for seasonal presentation checks.
(define-runtime-path courtyard "../../assets/game_background.png")

; bank : fight-bank?
;   Original fighter artwork and tables used to compare normal and Christmas presentation.
(define bank (load-fight-bank))

; hats : (vectorof (or/c #f hat-patch?))
;   Per-pose Santa-hat placements loaded from the packaged Christmas artwork.
(define hats (christmas-art-hats (load-christmas-art)))

; body : (integer-in 0 2) byte? (integer-in 0 1) byte? -> fight-body?
;   Creates a fighter presentation record with the requested slot, position, facing and pose and no
;   special overlays.
(define (body slot x facing pose)
  (fight-body slot x facing pose 0 0 0 0 0 0 0 #f 0))

; frame-with : (listof fight-body?) -> fight-display?
;   Replaces the bodies in a fresh fight frame and removes messages and the speaker for isolated
;   rendering checks.
(define (frame-with bodies)
  (define base (fight-presented-frame (make-fight-session bank)))
  (struct-copy fight-display base
    [picture (struct-copy fight-picture (fight-display-picture base)
               [message #f] [speaker #f] [bodies bodies])]))

; indexed : fight-display? [(or/c #f (vectorof (or/c #f hat-patch?)))] -> bytes?
;   Composes a fight into a fresh 320-by-200 palette-index buffer with optional hats.
(define (indexed frame [costume hats])
  (compose-fight-indices! bank frame (make-bytes (* 320 200)) #:hats costume))

; at : bytes? (integer-in 0 319) (integer-in 0 199) -> byte?
;   Reads one pixel from a row-major 320-pixel-wide index buffer.
(define (at pixels x y) (bytes-ref pixels (+ x (* y 320))))

; ink? : byte? -> boolean?
;   Reports whether a palette index belongs to the reserved hat-color range.
(define (ink? value) (<= hat-first-index value (sub1 palette-width)))

(test-case "The same white trim pixel appears at the full-width mirror coordinate"
  (define normal (indexed (frame-with (list (body 0 50 0 0)))))
  (define mirror (indexed (frame-with (list (body 0 50 1 0)))))
  (check-equal? (at normal 84 141) (+ hat-first-index 2))
  (check-equal? (at mirror 131 141) (+ hat-first-index 2))
  (check-false (ink? (at mirror 84 141)))
  ;; A jumping fighter passes in front of that already painted brim.
  (define nearer (body 1 37 0 #x45))
  (define layers (frame-with (list (body 0 50 0 0) nearer)))
  (check-equal? (at (indexed layers) 84 141) 5))

(test-case "The original floor rows and bomb props survive costume painting"
  (define frame (frame-with (list (body 0 52 1 #x2b) (body 1 33 0 #x2f)
                                  (fight-prop 2 101 1 #x50 0 0 0 0 0 0 0 #f 0))))
  (define off (indexed frame #f))
  (define on (indexed frame))
  (check-not-equal? off on)
  (check-equal? (subbytes off (* 320 192)) (subbytes on (* 320 192)))
  (define explosion (frame-with (list (fight-prop 2 101 1 #x50 0 0 0 0 0 0 0 #f 0))))
  (check-equal? (indexed explosion) (indexed explosion #f)))

(test-case "A ball overlaps an opaque practice hat while missing both contact masks"
  (define defender (make-shield))
  (define placement (held-fighter-placement defender))
  (define top-ball (make-ball #:x 98 #:y 32 #:sprite 1))
  (define atlas
    (with-skia ([im (image-from-file christmas-bauble-path)])
      (image->rgba-bytes im)))
  (define hat (vector-ref hats (fighter-placement-pose placement)))
  (define hat-overlap? #f)
  (paint-hat! hat (fighter-placement-x placement) (fighter-placement-y placement)
              (fighter-placement-mirrored? placement)
              (lambda (x y _)
                (define dx (- x (ball-screen-x top-ball)))
                (define dy (- y (ball-screen-y top-ball)))
                (when (and (<= 0 dx 15) (<= 0 dy 10)
                           (positive? (bytes-ref atlas (+ 3 (* 4 (+ dx (* 144 (+
                                                                               11 dy))))))))
                  (set! hat-overlap? #t))))
  (check-true hat-overlap?)
  (define masks (load-visible-collision-masks))
  (define (collision b) (call-with-values (lambda () (retail-collision-bits b defender
                                                                            masks)) list))
  (check-equal? (collision top-ball) '(0 0))
  (check-true (positive? (car (collision (make-ball #:x 98 #:y 40 #:sprite 1))))))

(test-case "Switching a frozen picture on and off invalidates its image cache"
  (define r (make-fight-renderer bank))
  (define frame (frame-with (list (body 0 73 0 0))))
  (dynamic-wind
   void
   (lambda ()
     (define original (image->rgba-bytes (fight-renderer-image! r frame #t)))
     (define themed (fight-renderer-image! r frame #t #:hats hats))
     (check-not-equal? (image->rgba-bytes themed) original)
     (check-eq? (fight-renderer-image! r frame #t #:hats hats) themed)
     (check-equal? (image->rgba-bytes (fight-renderer-image! r frame #t)) original))
   (lambda () (fight-renderer-close! r))))

; paint : canvas? christmas-renderer? fight-renderer? fight-display? [(or/c #f gpu-context?)] -> void?
;   Draws a fixed festive scene containing tree lights, snow, a mirrored hat and a bauble for
;   raster/GPU comparisons.
(define (paint canvas holiday frame-renderer frame [context #f])
  (with-skia ([background (image-from-file courtyard)])
    (define image (if context (gpu-upload-image context background) background))
    (dynamic-wind
     void
     (lambda ()
       (draw-image-rect! canvas image 0 0 320 200 #:sampling 'nearest)
       (draw-christmas-tree! canvas holiday 151 context)
       (draw-christmas-snow! canvas holiday 151 context)
       (draw-image-rect! canvas (fight-renderer-image! frame-renderer frame #f context #:hats hats)
                         0 0 320 200 #:sampling 'nearest)
       (draw-christmas-hat! canvas holiday 58 130 96 #t context)
       (draw-image-subrect! canvas (christmas-bauble-image holiday context)
                            32 11 16 11 50 132 16 11 #:sampling 'nearest))
     (lambda () (when context (skia-close! image))))))

(when (getenv "IKPLUS_TEST_METAL")
  (test-case "Raster and two successive Metal contexts draw the same holiday pixels"
    (define holiday (make-christmas-renderer))
    (define renderer (make-fight-renderer bank))
    (define frame (frame-with (list (body 2 122 1 #x43) (body 0 51 1 #x15))))
    (define expected
      (with-skia ([s (make-surface 320 200)])
        (paint (surface-canvas s) holiday renderer frame)
        (with-skia ([snap (surface-snapshot s)]) (image->rgba-bytes snap))))
    (dynamic-wind
     void
     (lambda ()
       (for ([i (in-range 2)])
         (define context (make-gpu-context #:backend 'metal))
         (dynamic-wind
          void
          (lambda ()
            (call-with-gpu-context
             context
             (lambda ()
               (with-skia ([s (make-gpu-surface context 320 200)])
                 (paint (surface-canvas s) holiday renderer frame context)
                 (check-true (bytes=? (gpu-surface->rgba-bytes s) expected))))))
          (lambda ()
            (fight-renderer-close! renderer)
            (christmas-renderer-close-gpu! holiday)
            (gpu-context-close! context)))))
     (lambda ()
       (fight-renderer-close! renderer)
       (christmas-renderer-close! holiday)))))
