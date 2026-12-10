#lang racket

;;; Scenery / Shared Courtyard Painters

;; Composes the courtyard background, water, foam, leaves, creatures and optional Christmas trim for
;; gameplay and reference export. make-scenery-painter receives explicit model, art and theme queries
;; and returns drawing procedures; it imports no application module.
;;
;; Live models and immutable capture records share screen placements and atlas rectangles. Water
;; contributes twenty-one reflection rows and eighteen shore sites; foam uses scanline-dependent
;; palette lookup after low-bit replacement. Position-specific creature/periscope masking is already
;; baked into atlas art. Landed leaf parts omit pixels erased by crawlers. Capture site numbers are
;; separate diagnostic overlays.
;;
;; draw-courtyard! paints the complete ordered scenery. draw-water-effects, draw-periscope-views,
;; draw-ambient-views and draw-leaf-parts also serve exporters, ensuring captured and live sprites use
;; the same blit rules. These painters read animation state; scheduler/service modules alone advance
;; it.

(require racket/list
         (except-in skia make-font)
         "../christmas/render.rkt"
         "background.rkt"
         "ambient.rkt"
         "foam.rkt"
         "water.rkt"
         "session.rkt")
(require "../graphics/font.rkt"
         "../graphics/assets.rkt"
         "../graphics/geometry.rkt"
         "../diagnostics/captures/config.rkt")

(provide make-scenery-painter
         (struct-out scenery-painter))

(struct scenery-painter
        (draw-ambient-location-numbers draw-ambient-views
                                       draw-courtyard!
                                       draw-leaf-parts
                                       draw-periscope-location-numbers
                                       draw-periscope-views
                                       draw-water-effects)
  #:transparent)
;; draw-ambient-location-numbers : (-> canvas? image? (listof ambient-view?) void?)
;;   Labels capture sprites with their original scenery-site indices.
;; draw-ambient-views : (-> canvas? art-set? (listof ambient-view?) void?)
;;   Original sprite masks/colors are prebaked in the atlas.
;; draw-courtyard! : (->* (canvas? art-set? (or/c #f gpu-context?) (or/c #f christmas-renderer?))
;;     (#:animate? boolean?) void?)
;;   Composes the courtyard, water, scenery visitors and optional Christmas decorations in drawing
;;   order.
;; draw-leaf-parts : (-> canvas? image? (listof (list/c exact-integer? exact-integer?
;;     exact-nonnegative-integer? exact-nonnegative-integer? exact-positive-integer?
;;     exact-positive-integer?)) void?)
;;   Draws the surviving leaf fragments from their destination coordinates and atlas rectangles.
;; draw-periscope-location-numbers : (-> canvas? image? (listof periscope-view?) void?)
;;   Only the diagnostic annotates the eight locations / script IDs.
;; draw-periscope-views : (-> canvas? image? (listof periscope-view?) void?)
;;   One common blit path for live GPU/raster rendering and the frame exporter.
;; draw-water-effects : (->* (canvas? art-set?) ((or/c #f captured-periscope-frame?
;;     captured-ambient-frame?) #:shore? boolean? #:reflection? boolean?) void?)
;;   Draws the eighteen shoreline patches and twenty-one reflection rows from live or captured wave
;;   phases.

; make-scenery-painter : #:ambient-panel-order-ref (-> (listof symbol?)) #:ambient-showcase-state-ref
;     (-> (or/c #f ambient-showcase?)) #:ambient-state-ref (-> ambient-world?) #:background-state-ref
;     (-> background-world?) #:christmas-tick (-> exact-nonnegative-integer?) #:foam-state-ref (->
;     foam-world?) #:periscope-showcase-state-ref (-> (or/c #f periscope-showcase?))
;     #:scenery-state-ref (-> scenery-world?) #:water-state-ref (-> water-world?) -> scenery-painter?
;   Builds scenery painters that query current models and artwork on each draw.
(define (make-scenery-painter #:ambient-panel-order-ref ambient-panel-order-ref
                              #:ambient-showcase-state-ref ambient-showcase-state-ref
                              #:ambient-state-ref ambient-state-ref
                              #:background-state-ref background-state-ref
                              #:christmas-tick christmas-tick
                              #:foam-state-ref foam-state-ref
                              #:periscope-showcase-state-ref periscope-showcase-state-ref
                              #:scenery-state-ref scenery-state-ref
                              #:water-state-ref water-state-ref)

  ; draw-periscope-views : canvas? image? (listof periscope-view?) -> void?
  ;   One common blit path for live GPU/raster rendering and the frame exporter.
  (define (draw-periscope-views canvas effects views)
    ;; One common blit path for live GPU/raster rendering and the frame
    ;; exporter. Source atlas rows are 30 masked cells per retail location.
    (unless (null? views)
      (define (masked-rect slot height)
        (list (* 16 (modulo slot 20)) (+ 200 (* 9 (quotient slot 20))) 16 height))
      (draw-atlas! canvas
                   effects
                   (for*/list ([p (in-list views)]
                               [wake? (in-list '(#f #t))])
                     (make-atlas-transform (- (periscope-view-x p) 32)
                                           (+ (periscope-view-y p) (if wake? 7 0))))
                   (for*/list ([p (in-list views)]
                               [wake? (in-list '(#f #t))])
                     (define base (* (periscope-view-location-index p) 30))
                     (define pose (periscope-view-frame p))
                     (if wake?
                         (masked-rect (+ base 23 (periscope-view-wake p)) 4)
                         (masked-rect (+ base (if (= pose #xfe) 22 pose)) (if (= pose #xfe) 1 9))))
                   #:sampling 'nearest)))

  ; draw-periscope-location-numbers : canvas? image? (listof periscope-view?) -> void?
  ;   Only the diagnostic annotates the eight locations / script IDs.
  (define (draw-periscope-location-numbers canvas font views)
    ;; Only the diagnostic annotates the eight locations / script IDs.
    (for ([p (in-list views)])
      (draw-retail-text canvas
                        font
                        (number->string (periscope-view-location-index p))
                        (- (periscope-view-x p) 32)
                        (- (periscope-view-y p) 12))))

  ; draw-leaf-parts : canvas? image? (listof (list/c exact-integer? exact-integer?
  ;     exact-nonnegative-integer? exact-nonnegative-integer? exact-positive-integer?
  ;     exact-positive-integer?)) -> void?
  ;   Draws the surviving leaf fragments from their destination coordinates and atlas rectangles.
  (define (draw-leaf-parts canvas effects parts)
    (unless (null? parts)
      (draw-atlas! canvas
                   effects
                   (for/list ([part (in-list parts)])
                     (make-atlas-transform (first part) (second part)))
                   (for/list ([part (in-list parts)])
                     (drop part 2))
                   #:sampling 'nearest)))

  ; draw-background-effects : canvas? art-set? -> void?
  ;   Draws falling and surviving grounded leaves, periscopes with wakes, and the optional diagnostic
  ;   worm.
  (define (draw-background-effects canvas art)
    (define effects (art-set-effects art))
    (define leaf-parts
      (append (for/list ([leaf (in-list (background-world-flying (background-state-ref)))])
                (list (- (flying-leaf-x leaf) 32)
                      (inexact->exact (round (flying-leaf-y leaf)))
                      128
                      162
                      16
                      2))
              (append* (for/list ([leaf (in-list (scenery-visible-grounded (scenery-state-ref)))])
                         (grounded-leaf-visible-parts leaf)))))
    ;; Source cell is two 16-pixel rows. Landed leaves retain the exact
    ;; missing-pixel mask left behind by the crawler's retail eraser.
    (draw-leaf-parts canvas effects leaf-parts)
    (define periscope-frame (background-periscope-frame (background-state-ref)))
    (define views
      (cond
        [(periscope-showcase-state-ref) (periscope-showcase-views (periscope-showcase-state-ref))]
        [periscope-frame
         (let ([destination (background-periscope-position (background-state-ref))])
           (list (periscope-view (background-periscope-location-index (background-state-ref))
                                 (car destination)
                                 (cdr destination)
                                 periscope-frame
                                 (background-periscope-wake-frame (background-state-ref)))))]
        [else '()]))
    (draw-periscope-views canvas effects views)
    (when (periscope-showcase-state-ref)
      (draw-periscope-location-numbers canvas (art-set-font art) views))
    (when (background-world-worm-x (background-state-ref))
      ;; A temporary pixel-sized caterpillar until its retail artwork is
      ;; positively identified. It clears leaves behind it as it moves left.
      (define wx (inexact->exact (round (background-world-worm-x (background-state-ref)))))
      (define step (quotient (background-world-worm-age (background-state-ref)) 5))
      (with-skia ([shade (make-paint #:color "#4A2410" #:style 'fill)]
                  [body (make-paint #:color "#CCAA66" #:style 'fill)]
                  [eye (make-paint #:color "#151515" #:style 'fill)])
                 (for ([i (in-range 9)])
                   (define xx (+ wx (* i 2)))
                   (define yy (- 179 (if (< (modulo (+ step i) 8) 4) 2 0)))
                   (draw-rect! canvas xx (add1 yy) 3 3 shade)
                   (draw-rect! canvas xx yy 2 2 body))
                 (draw-rect! canvas (add1 wx) 176 1 1 eye))))

  ; draw-ambient-views : canvas? art-set? (listof ambient-view?) -> void?
  ;   Original sprite masks/colors are prebaked in the atlas.
  (define (draw-ambient-views canvas art views)
    ;; Original sprite masks/colors are prebaked in the atlas. The spider's
    ;; descending silk is different: the original blitter retains one pixel
    ;; per previous top row instead of redrawing only its current 7x16 cell.
    ;; Replay those vertical pixels from the exact scanline Copper LUT.
    (define silk-pixels
      (append* (for/list ([view (in-list views)])
                 (define thread (ambient-spider-thread view))
                 (if thread
                     (for/list ([y (in-range (second thread) (third thread))])
                       (list (first thread) y (fourth thread)))
                     '()))))
    (unless (null? silk-pixels)
      (draw-atlas! canvas
                   (art-set-foam art)
                   (for/list ([pixel (in-list silk-pixels)])
                     (make-atlas-transform (first pixel) (second pixel)))
                   (for/list ([pixel (in-list silk-pixels)])
                     (list (third pixel) (second pixel) 1 1))
                   #:sampling 'nearest))
    (unless (null? views)
      (draw-atlas! canvas
                   (art-set-ambient art)
                   (for/list ([view (in-list views)])
                     (make-atlas-transform (ambient-view-x view) (ambient-view-y view)))
                   (for/list ([view (in-list views)])
                     (ambient-source-rect view))
                   #:sampling 'nearest)))

  ; draw-retail-ambient : canvas? art-set? -> void?
  ;   Draws either the active creature or all creatures in the selected capture panels.
  (define (draw-retail-ambient canvas art)
    (define views
      (if (ambient-showcase-state-ref)
          (append* (for/list ([panel (in-list (ambient-panel-order-ref))])
                     (ambient-showcase-views (ambient-showcase-state-ref) panel)))
          (let ([view (ambient-current-view (ambient-state-ref))])
            (if view
                (list view)
                '()))))
    (draw-ambient-views canvas art views))

  ; draw-ambient-location-numbers : canvas? image? (listof ambient-view?) -> void?
  ;   Labels capture sprites with their original scenery-site indices.
  (define (draw-ambient-location-numbers canvas font views)
    (for ([view (in-list views)])
      (draw-retail-text canvas
                        font
                        (number->string (ambient-view-location view))
                        (+ 14 (ambient-view-x view))
                        (- (ambient-view-y view) 9))))

  ; recorded-water-reflection : (or/c captured-periscope-frame? captured-ambient-frame?) -> (vectorof
  ;     (integer-in 0 8))
  ;   Reads the saved reflection-row frames from either supported capture record type.
  (define (recorded-water-reflection frame)
    (if (captured-periscope-frame? frame)
        (captured-periscope-frame-reflection frame)
        (captured-ambient-frame-reflection frame)))

  ; recorded-water-shore : (or/c captured-periscope-frame? captured-ambient-frame?) -> (vectorof
  ;     (integer-in 0 8))
  ;   Reads the saved shoreline frames from either supported capture record type.
  (define (recorded-water-shore frame)
    (if (captured-periscope-frame? frame)
        (captured-periscope-frame-shore frame)
        (captured-ambient-frame-shore frame)))

  ; draw-water-effects : canvas? art-set? [(or/c #f captured-periscope-frame?
  ;     captured-ambient-frame?)] [#:shore? boolean?] [#:reflection? boolean?] -> void?
  ;   Draws the eighteen shoreline patches and twenty-one reflection rows from live or captured wave
  ;   phases.
  (define (draw-water-effects canvas
                              art
                              [recorded-frame #f]
                              #:shore? [shore? #t]
                              #:reflection? [reflection? #t])
    (define water (art-set-water art))
    ;; $18DC2 executes first: eighteen independent 8x1 shoreline tiles.
    ;; The tile family (low/high bit mask) is already baked into the atlas.
    (when shore?
      (draw-atlas! canvas
                   water
                   (for/list ([point (in-range 18)])
                     (define-values (x y) (water-shore-position point))
                     (make-atlas-transform x y))
                   (for/list ([point (in-range 18)])
                     (list (* 8
                              (if recorded-frame
                                  (vector-ref (recorded-water-shore recorded-frame) point)
                                  (water-shore-frame (water-state-ref) point)))
                           (+ 21 point)
                           8
                           1))
                   #:sampling 'nearest))
    ;; $18CE2 is an animated reflection of the sun: 21 independently
    ;; selected 64-pixel-wide rows, not a single scrolling bitmap.
    (when reflection?
      (draw-atlas! canvas
                   water
                   (for/list ([row (in-range 21)])
                     (make-atlas-transform water-sun-x (+ water-sun-y row)))
                   (for/list ([row (in-range 21)])
                     (list (* 64
                              (if recorded-frame
                                  (vector-ref (recorded-water-reflection recorded-frame) row)
                                  (water-reflection-frame (water-state-ref) row)))
                           row
                           64
                           1))
                   #:sampling 'nearest)))

  ; draw-foam-effects : canvas? art-set? -> void?
  ;   Retail $18F44 alters the least-significant bitplane byte at twelve moving water addresses.
  (define (draw-foam-effects canvas art)
    ;; Retail $18F44 alters the least-significant bitplane byte at twelve
    ;; moving water addresses. A 16x200 palette-LUT texture supplies exact
    ;; raster colors for those bits while leaving the shoreline's two moving
    ;; bitplanes intact. This is a single batched GPU atlas draw, not 96
    ;; uploads or on-the-fly shader compilation.
    (define points
      (for*/list ([p (in-list (foam-current-patches (foam-state-ref)))]
                  [dx (in-range 8)])
        (define x (+ (foam-patch-x p) dx))
        (define y (foam-patch-y p))
        (define bit
          (if (zero? (bitwise-and (foam-patch-value p) (arithmetic-shift #x80 (- dx)))) 0 1))
        (list x y (foam-pixel-index (water-state-ref) x y bit))))
    (draw-atlas! canvas
                 (art-set-foam art)
                 (for/list ([point (in-list points)])
                   (make-atlas-transform (first point) (second point)))
                 (for/list ([point (in-list points)])
                   (list (third point) (second point) 1 1))
                 #:sampling 'nearest))

  ; draw-courtyard! : canvas? art-set? (or/c #f gpu-context?) (or/c #f christmas-renderer?)
  ;     [#:animate? boolean?] -> void?
  ;   Composes the courtyard, water, scenery visitors and optional Christmas decorations in drawing
  ;   order.
  (define (draw-courtyard! canvas art context holiday #:animate? [animate? #t])
    (define tick (and holiday (christmas-tick)))
    (draw-image-rect! canvas (art-set-background art) 0 0 scene-width scene-height
                      #:sampling 'nearest)
    (when animate?
      (draw-water-effects canvas art #f #:reflection? #f)
      (draw-foam-effects canvas art)
      (draw-water-effects canvas art #f #:shore? #f))
    (when holiday
      (draw-christmas-tree! canvas holiday tick context))
    (when animate?
      (draw-background-effects canvas art)
      (draw-retail-ambient canvas art))
    (when holiday
      (draw-christmas-snow! canvas holiday tick context)))
  (scenery-painter draw-ambient-location-numbers
                   draw-ambient-views
                   draw-courtyard!
                   draw-leaf-parts
                   draw-periscope-location-numbers
                   draw-periscope-views
                   draw-water-effects))
