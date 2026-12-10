#lang racket/base

;;; Fight / Indexed and Skia Presentation Tests

;; Verifies that immutable fight displays reproduce the original body colors, mirror placement, floor
;; shadows and HUD, including the third human's separate belt palette. Fixtures describe body
;; placement and HUD values, then compose a 320-by-200 palette-index buffer for exact pixel checks.
;;
;; Tests compare original pose pixels and shadow filtering, exercise overlapping painter order and
;; the six visible point cells, and ensure repeated rendering neither mutates simulation nor
;; invalidates an unchanged cached image. The backend comparison checks native-size raster and Metal
;; output for equality where the GPU is available.
;;
;; Run with raco test using the game's Skia collection paths. Unlike model-only tests, this module
;; uses Skia resources to validate the final image path.

(require rackunit skia skia/gpu "../bank.rkt" "../composite.rkt" "../render.rkt"
         "../rules.rkt" "../session.rkt" "../state.rkt")

; bank : fight-bank?
;   Original fighter poses and tables shared by the deterministic fight fixtures.
(define bank (load-fight-bank))

; fixture : (listof (list/c (integer-in 0 2) byte? (integer-in 0 1) byte?)) -> fight-display?
;   Builds a published fight frame with the requested body placements and all hit-feedback fields
;   cleared.
(define (fixture bodies)
  (define s (make-fight-session bank))
  (define base (fight-presented-frame s))
  (define picture (fight-display-picture base))
  (struct-copy fight-display base
    [picture
     (struct-copy fight-picture picture
       [bodies
        (for/list ([spec (in-list bodies)])
          (apply fight-body (append spec '(0 0 0 0 0 0 0 #f 0))))])]))

; paint : fight-display? -> bytes?
;   Composes a fixture frame into a fresh logical-screen palette-index buffer.
(define (paint frame)
  (compose-fight-indices! bank frame (make-bytes (* fight-width fight-height))))

; pixel : bytes? (integer-in 0 319) (integer-in 0 199) -> byte?
;   Reads a palette index at a logical pixel in a 320-pixel-wide composed fixture.
(define (pixel frame x y)
  (bytes-ref frame (+ (* 320 y) x)))

; with-blue-player : fight-display? [(integer-in 0 #xfff)] -> fight-display?
;   Changes a fixture HUD to three humans and assigns the requested belt color to the blue player.
(define (with-blue-player frame [belt #x0f0])
  (struct-copy fight-display frame
    [hud (struct-copy fight-hud (fight-display-hud frame)
           [humans '(1 1 1)] [belts (list #x888 #x888 belt)])]))

(test-case "R66 pose 0 body pixels use full-width mirror and three plane maps"
  ;; Indexed source color on the first opaque bonnet/gi sample in the
  ;; R66 catalog, with a mirrored span origin based on 80 source pixels.
  (for ([slot '(0 1 2)] [expected '(4 5 1)])
    (define x 50)
    (define px (- (* x 2) 32))
    (define front (paint (fixture (list (list slot x 0 0)))))
    (define back (paint (fixture (list (list slot x 1 0)))))
    (check-equal? (pixel front (+ px 13) 152) expected)
    (check-equal? (pixel back (+ px (- 79 13)) 152) expected))
  (define overlap (paint (fixture '((0 50 0 0) (2 50 0 0) (1 50 0 0)))))
  (check-equal? (pixel overlap 81 152) 5 "the last opaque body wins")
  (check-eq? (pose-data-state (bank-pose bank #x57)) 'empty_list)
  (check-eq? (pose-data-state (bank-pose bank #x58)) 'zero_pointer))

(test-case "Blue's belt is local to that body's pixels and follows painter order"
  (define baseline (fixture '((2 50 0 0))))
  (define reference (paint baseline))
  (define frame (with-blue-player baseline))
  (define indices (paint frame))
  (define belt-pos
    (for*/first ([y (in-range 115 192)] [x (in-range 68 148)]
                                        #:when (= 9 (pixel reference x y)))
      (+ x (* y 320))))
  (check-not-false belt-pos)
  (define palette (make-fight-palette bank (fight-hud-belts (fight-display-hud
                                                             frame)) #:bomb? #t))
  (define rgba (fight-indices->rgba! indices palette (make-bytes (* 320 200 4))))
  (define (rgba-at pos) (subbytes rgba (* 4 pos) (* 4 (add1 pos))))
  (check-equal? (rgba-at (+ (* 320 152) 81)) (bytes 0 0 255 255)
                "blue gi survives bomb palette")
  (check-equal? (rgba-at belt-pos) (bytes 0 255 0 255)
                "only player belt pixels use rank colour")
  (check-equal? (pixel (paint (with-blue-player (fixture '((2 50 0 0) (1 50 0 0)))))
                       81 152)
                5 "overlapping red pixels replace blue style")
  (define (marker-at pixels)
    (for*/list ([y (in-range 8)] [x (in-range 208 224)]) (pixel pixels x y)))
  (check-not-equal? (marker-at reference) (marker-at indices)))

(test-case "Combined shadows match the R14 floor-map model"
  ;; Hashes come from applying the source manifest's independent output-to-
  ;; input pixel maps to two sets of the original shadow rows.
  (for ([bodies '(((0 36 0 0) (1 80 1 0) (2 120 1 0))
                  ((0 35 0 0) (1 36 1 0) (2 130 0 58)))]
        [expected '("90c6864ec061e1b7ab652bcf8ac21b23bba9de014da89db33cf51976b52c2ee0"
                    "82df5b3147e5719fb3c106de2962292289f8247a569b1bebc7ca5ca8779b7ea9")])
    (define h (sha256-bytes (subbytes (paint (fixture bodies)) (* 320 192))))
    (define digits "0123456789abcdef")
    (define actual
      (list->string
       (for*/list ([b (in-bytes h)] [n (in-list (list (arithmetic-shift b -4)
                                                      (bitwise-and b 15)))])
         (string-ref digits n))))
    (check-equal? actual expected)))

(test-case "Seven points fill the same six pip cells as six points"
  (define frame (fixture '()))
  (define h (fight-display-hud frame))
  (define (points n)
    (paint (struct-copy fight-display frame [hud (struct-copy fight-hud h [points
                                                                           (list n 0 0)])])))
  (check-equal? (subbytes (points 7) 0 (* 320 8)) (subbytes (points 6) 0 (* 320 8)))
  (check-not-equal? (subbytes (points 5) 0 (* 320 8)) (subbytes (points 6) 0 (* 320 8))))

(test-case "Paint caching is independent from simulation and immutable across repeated paints"
  (define s (make-fight-session bank))
  (define r (make-fight-renderer bank))
  (define snapshot (fight-presented-frame s))
  (define diagnostics (fight-session-diagnostics s))
  (define im (fight-renderer-image! r snapshot #f))
  (check-eq? im (fight-renderer-image! r (fight-presented-frame s) #f))
  (check-equal? diagnostics (fight-session-diagnostics s))
  (check-equal? snapshot (fight-presented-frame s))
  (fight-renderer-close! r))

(when (getenv "IKPLUS_TEST_METAL")
  (test-case "Raster and Metal paint identical native-size fight pixels"
    (define base (with-blue-player (fixture '((2 115 1 #x27) (1 83 1 #x14) (0 53 0
                                                                              #x45)))))
    (define frame
      (struct-copy fight-display base
        [picture (struct-copy fight-picture (fight-display-picture base)
                   [message (local-result '(1 2))]
                   [aux-id 'local-belts])]))
    (define r (make-fight-renderer bank))
    (define gpu (make-gpu-context #:backend 'metal))
    (define (draw canvas im)
      (canvas-clear! canvas "#777777")
      (draw-image-rect! canvas im 0 0 320 200 #:sampling 'nearest))
    (define expected
      (with-skia ([s (make-surface 320 200)])
        (draw (surface-canvas s) (fight-renderer-image! r frame #f))
        (with-skia ([snap (surface-snapshot s)])
          (image->rgba-bytes snap))))
    (fight-renderer-close! r)
    (dynamic-wind
     void
     (lambda ()
       (call-with-gpu-context
        gpu
        (lambda ()
          (with-skia ([s (make-gpu-surface gpu 320 200)])
            (draw (surface-canvas s) (fight-renderer-image! r frame #f gpu))
            (check-equal? (gpu-surface->rgba-bytes s) expected)
            (fight-renderer-close! r)))))
     (lambda () (fight-renderer-close! r) (gpu-context-close! gpu)))))
