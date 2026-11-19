#lang racket/base

;;; Bomb Bonus / Cached Scene Composition

;; Composes the bomb turn using the shared fight painter for the actor, messages and explosions, then
;; adds intact bombs, floor marks, fuses and spinning fragments. Model publication determines
;; fighter/blast visibility; repainting only consumes that state.
;;
;; The renderer owns reusable 320-by-200 index/RGBA buffers, a scanline palette and a cached CPU/GPU
;; image. A cache key includes session revision, HUD and cosmetic inputs; belt or context changes
;; refresh the corresponding resources. Bomb silhouettes use opaque black pixels, while fragment/fuse
;; and blast colors follow their distinct original palette roles.
;;
;; make-bomb-renderer allocates the cache. bomb-renderer-image! returns a matching image or composes
;; and uploads a new one. bomb-renderer-close! releases the cached Skia image and clears its key and
;; owning GPU context.

(require skia skia/gpu
         "bank.rkt" "contact.rkt" "session.rkt"
         "../../fight/composite.rkt" "../../fight/state.rkt"
         "../../fight/bank.rkt" "../common/projectile.rkt"
         "../../graphics/shadows.rkt")

(provide make-bomb-renderer bomb-renderer-image! bomb-renderer-close!)

(struct bomb-renderer (indices rgba [palette #:mutable] [belts #:mutable]
                               [key #:mutable] [context #:mutable] [image #:mutable])
  #:transparent)
;; indices : bytes?
;;   Reusable 320-by-200 buffer of palette indices for scene composition.
;; rgba : bytes?
;;   Reusable RGBA bytes produced from the composed palette-index buffer.
;; palette : (or/c #f bytes?)
;;   Cached bomb-scene RGBA palette, or #f before the first composition.
;; belts : (or/c #f (listof exact-nonnegative-integer?))
;;   Belt colors used to build the cached palette, or #f before initialization.
;; key : (or/c #f list?)
;;   Inputs identifying the cached frame, including session revision, HUD and cosmetic options.
;; context : (or/c #f gpu-context?)
;;   GPU context owning the cached image, or #f for a CPU image or empty cache.
;; image : (or/c #f image?)
;;   Cached Skia image of the composed frame, or #f when no image is allocated.

; make-bomb-renderer : -> bomb-renderer?
;   Allocates reusable index and RGBA buffers with an empty image and palette cache.
(define (make-bomb-renderer)
  (bomb-renderer (make-bytes (* 320 200)) (make-bytes (* 320 200 4))
                 #f #f #f #f #f))

; bomb-renderer-close! : bomb-renderer? -> void?
;   Releases the cached Skia image and clears its frame key and GPU context.
(define (bomb-renderer-close! r)
  (when (bomb-renderer-image r)
    (skia-close! (bomb-renderer-image r))
    (set-bomb-renderer-image! r #f))
  (set-bomb-renderer-key! r #f)
  (set-bomb-renderer-context! r #f))

; make-display : bomb-session? fight-hud? exact-nonnegative-integer? -> fight-display?
;   Adapts the published bomb actor, blasts and turn message to the shared fight compositor's display
;   model.
(define (make-display s hud round)
  (define slot (bomb-session-participant s))
  (define body
    (fight-body slot (bomb-session-published-x s) (bomb-session-published-facing s)
                (bomb-session-published-pose s) 0 0 0 0 0 0 0 #f 0))
  (define blasts
    (for/list ([blast (in-list (bomb-session-blasts s))])
      (fight-prop 2 (bomb-blast-x blast) 0 (bomb-blast-pose blast)
                  0 0 0 0 0 0 0 #f 0)))
  (define phase (bomb-session-phase s))
  (define message (case phase [(intro) #x20] [(success) #x15] [else #f]))
  (fight-display
   ;; $C852 draws the fighter before $C86E paints the two parent blasts.
   (fight-picture (bomb-session-revision s) (cons body blasts)
                  message (if (eq? phase 'success) #x50 0)
                  '(0 1 2) (and message (speaker-view 16 #x46 '()))
                  #f round 0)
   (struct-copy fight-hud hud
     [phase 'bonus] [master (bomb-session-master s)]
     [round round] [time 0] [points '(0 0 0)]
     [humans (for/list ([i (in-range 3)]) (if (= i slot) 1 0))]
     [markers '(0 0 0)])))

; put! : bytes? exact-integer? exact-integer? byte? -> void?
;   Writes a palette index at a logical screen coordinate, ignoring pixels outside the display.
(define (put! dest x y index)
  (when (and (<= 0 x 319) (<= 0 y 199))
    (bytes-set! dest (+ x (* y 320)) index)))

; blit-monochrome! : bytes? bytes? exact-integer? exact-integer? exact-nonnegative-integer? -> void?
;   Draws nonzero pixels from a 16-pixel-wide silhouette as palette index zero.
(define (blit-monochrome! dest pixels x y height)
  (for* ([dy (in-range height)] [dx (in-range 16)]
                                #:when (positive? (bytes-ref pixels (+ (* dy 16) dx))))
    (put! dest (+ x dx) (+ y dy) 0)))

; blit-fuse! : bytes? bytes? exact-integer? exact-integer? -> void?
;   Copies nontransparent pixels from a 16-by-13 fuse frame into the scene.
(define (blit-fuse! dest pixels x y)
  (for* ([dy (in-range 13)] [dx (in-range 16)])
    (define value (bytes-ref pixels (+ (* dy 16) dx)))
    (when (positive? value) (put! dest (+ x dx) (+ y dy) value))))

; paint-objects! : bytes? bomb-session? -> void?
;   Composes intact bombs, their floor shadows and fuses, or spinning fragments over the shared
;   scenery.
(define (paint-objects! dest s)
  (define bank (bomb-session-bank s))
  (for ([slot (in-vector (bomb-session-slots s))])
    (define drawing (bomb-slot-drawing slot))
    (when drawing
      (define x (bomb-drawing-x drawing))
      (define y (bomb-drawing-y drawing))
      (case (bomb-slot-state slot)
        [(1 2 3 4)
         (define b (bomb-slot-motion slot))
         (for ([run (in-list (bomb-floor-shadow-runs
                              (arithmetic-shift (ball-x b) -8)
                              (arithmetic-shift (ball-y b) -8)))])
           (define sx (car run))
           (define sy (cadr run))
           (for ([dx (in-range (caddr run))])
             (define pos (+ sx dx (* 320 sy)))
             (bytes-set! dest pos (bitwise-ior 1 (bytes-ref dest pos)))))
         (blit-monochrome! dest (bomb-body bank) x y 10)
         (blit-fuse! dest (bomb-fuse bank (bomb-slot-fuse slot)) x (- y 8))]
        [(6)
         (blit-monochrome! dest
                           (bomb-fragment bank (bomb-drawing-kind drawing)
                                          (bomb-drawing-phase drawing))
                           x y 9)]))))

; bomb-renderer-image! : bomb-renderer? bomb-session? fight-hud? exact-nonnegative-integer? boolean?
;     [(or/c #f gpu-context?)] [#:hats (or/c #f (vectorof (or/c #f hat-patch?)))] -> image?
;   Reuses a matching cached frame or recomposes the bomb scene, updates belt colors and uploads it
;   when a GPU context is supplied.
(define (bomb-renderer-image! r s hud round paused? [context #f] #:hats [hats #f])
  (define key (list (bomb-session-participant s) (bomb-session-revision s) hud round paused? hats))
  (unless (and (eq? context (bomb-renderer-context r))
               (equal? key (bomb-renderer-key r)))
    (define bank (bomb-session-fight-bank s))
    (define belts (fight-hud-belts hud))
    (unless (equal? belts (bomb-renderer-belts r))
      (set-bomb-renderer-palette! r (make-fight-palette bank belts #:bomb? #t))
      (set-bomb-renderer-belts! r belts))
    (define pixels (bomb-renderer-indices r))
    (compose-fight-indices! bank (make-display s hud round) pixels
                            #:paused? paused? #:bonus-shadows? #t #:hats hats)
    (paint-objects! pixels s)
    (fight-indices->rgba! pixels (bomb-renderer-palette r) (bomb-renderer-rgba r))
    (define next
      (if context
          (with-skia ([im (rgba-bytes->image 320 200 (bomb-renderer-rgba r)
                                             #:premultiplied? #t)])
            (gpu-upload-image context im #:budgeted? #f))
          (rgba-bytes->image 320 200 (bomb-renderer-rgba r) #:premultiplied? #t)))
    (bomb-renderer-close! r)
    (set-bomb-renderer-key! r key)
    (set-bomb-renderer-context! r context)
    (set-bomb-renderer-image! r next))
  (bomb-renderer-image r))
