#lang racket/base

;;; High Scores / Table and Border Pixel Tests

;; Renders reproducible browser and initials-entry views over the original courtyard to check text,
;; cursor colors, moving-logo patterns and fighter overlap. Fixtures can move blue across the table
;; to expose layer-order differences.
;;
;; The images use the same logical assets and composition path as the application. Pixel comparisons
;; check raster versus Metal at native size and reuse the shared renderer across a scene change,
;; covering cache/resource behavior as well as colors. IKPLUS_TOP50_PREVIEWS optionally retains PNGs
;; for visual comparison.
;;
;; Run with raco test using the game Skia collections. The suite renders model snapshots without
;; driving a live campaign or modifying saved scores.

(require rackunit racket/class racket/runtime-path skia skia/bitmap skia/gpu
         "../bank.rkt" "../composite.rkt" "../render.rkt" "../session.rkt" "../table.rkt"
         "../../attract/session.rkt" "../../attract/scenes.rkt"
         "../../fight/bank.rkt" "../../fight/composite.rkt"
         "../../fight/render.rkt" "../../fight/session.rkt" "../../fight/state.rkt")

; assets : highscore-bank?
;   Original Top-50 fonts, border sprites and initial score data.
(define assets (load-highscore-bank))

; bank : fight-bank?
;   Original fighter data used to animate and compose the high-score presentation.
(define bank (load-fight-bank))

; defaults : (vectorof score-row?)
;   Original Top-50 table used as the baseline for qualification, entry or persistence checks.
(define defaults (make-default-highscore-table assets))

; stage : path?
;   Courtyard PNG beneath the high-score presentation fixtures.
(define-runtime-path stage "../../assets/game_background.png")

; browser-view : -> highscore-view?
;   Produces a reproducible all-computer score-browser frame after eighty updates.
(define (browser-view)
  (define fight (make-fight-session bank #:humans '(0 0 0)))
  (define s (make-highscore-browser defaults fight))
  (for ([_ (in-range 80)]) (highscore-step! s #x0f))
  (highscore-presented-view s))

; initials-view : -> highscore-view?
;   Produces a candidate-entry frame after confirming the first initial and moving the second
;   selection.
(define (initials-view)
  (define s (make-highscore-entry defaults (make-fight-session bank) "new" 0 #x8900))
  (for ([_ (in-range 205)]) (highscore-step! s #x0f))
  (highscore-step! s #x1f)
  (for ([_ (in-range 10)]) (highscore-step! s #x07))
  (highscore-presented-view s))

; put-blue-over-table : highscore-view? -> highscore-view?
;   Moves the blue fighter across the table area so drawing-order behavior is visible in pixel
;   comparisons.
(define (put-blue-over-table view)
  (define frame (highscore-view-frame view))
  (define picture (fight-display-picture frame))
  (define bodies
    (for/list ([body (in-list (fight-picture-bodies picture))])
      (if (= (fight-body-slot body) 2)
          (struct-copy fight-body body [x 76] [facing 0] [pose 0])
          body)))
  (struct-copy highscore-view view
    [frame (struct-copy fight-display frame
             [picture (struct-copy fight-picture picture [bodies bodies])])]))

(test-case
  "Both original overlap orders and the six-row high-score layout compose at logical resolution"
  (define v (put-blue-over-table (browser-view)))
  (define under (compose-highscore-indices! bank assets (struct-copy highscore-view v
                                                          [blue-over? #f])
                                            (make-bytes (* 320 200))))
  (define over (compose-highscore-indices! bank assets (struct-copy highscore-view v
                                                         [blue-over? #t])
                                           (make-bytes (* 320 200))))
  (check-equal? (length (highscore-view-rows v)) 6)
  (define differences
    (for*/list ([y (in-range 200)] [x (in-range 320)]
                                   #:do [(define index (+ x (* y 320)))]
                                   #:unless (= (bytes-ref under index) (bytes-ref over index)))
      (cons x y)))
  (check-true (pair? differences))
  (for ([xy (in-list differences)])
    (check-true (<= 80 (car xy) 287))
    (check-true (<= 128 (cdr xy) 180))
    (check-not-false (memv (bytes-ref under (+ (car xy) (* (cdr xy) 320))) '(4 9 15))))
  (check-not-false
   (for*/or ([y (in-range 120 176)] [x (in-range 2 62)])
     (memv (bytes-ref under (+ x (* y 320))) '(4 6 12)))))

(test-case
  "Initials cursor and animated border use the extracted art, with no writes after they clear"
  (define v (initials-view))
  (define scratch (make-bytes (* 320 200)))
  (define without-border
    (compose-highscore-indices! bank assets (struct-copy highscore-view v [border-ticks
                                                                           #f]) scratch))
  (define comparison (bytes-copy without-border))
  (for ([ticks (in-list '(0 1 31 32 64 96 128 160 192 224 255))])
    (compose-highscore-indices! bank assets (struct-copy highscore-view v [border-ticks
                                                                           ticks]) scratch)
    (check-not-equal? scratch comparison)
    (compose-highscore-indices! bank assets (struct-copy highscore-view v [border-ticks
                                                                           #f]) scratch)
    (check-equal? scratch comparison))
  (define selected-y (+ 136 (* 8 (highscore-view-cursor-line v))))
  (check-true
   (for*/or ([y (in-range selected-y (+ selected-y 5))] [x (in-range 136 144)])
     (= (bytes-ref comparison (+ x (* y 320))) (highscore-view-color v)))))

; paint : canvas? image? image? -> void?
;   Draws the courtyard and transparent score-screen image at native resolution with nearest sampling.
(define (paint canvas background image)
  (draw-image-rect! canvas background 0 0 320 200 #:sampling 'nearest)
  (draw-image-rect! canvas image 0 0 320 200 #:sampling 'nearest))

(when (equal? (getenv "IKPLUS_TEST_METAL") "1")
  (test-case "Raster and Metal produce identical score-screen pixels and survive a scene change"
    (define attract (make-attract-session #x1988))
    (attract-activate! attract #:demo? #t)
    (define demo (make-attract-fight attract bank 2 #f))
    (for ([_ (in-range 300)]) (attract-fight-step! attract demo))
    (define demo-frame (fight-presented-frame demo))
    (check-eq?
     (for/or ([_ (in-range 2200)])
       (define-values (_ transition) (attract-fight-step! attract demo))
       transition)
     'begin-score-browser)
    (define inherited (make-attract-browser attract (capture-attract-score attract
                                                                           demo) defaults))
    (for ([_ (in-range 80)]) (attract-browser-step! attract inherited #f))
    (define r (make-fight-renderer bank))
    (define context (make-gpu-context #:backend 'metal))
    (dynamic-wind
     void
     (lambda ()
       (with-skia ([background (image-from-file stage)]
                   [raster (make-surface 320 200)])
         (define (check-render draw)
           (paint (surface-canvas raster) background (draw #f))
           (define expected
             (with-skia ([snap (surface-snapshot raster)]) (image->rgba-bytes snap)))
           (fight-renderer-close! r)
           (call-with-gpu-context
            context
            (lambda ()
              (with-skia ([gpu (make-gpu-surface context 320 200)]
                          [gpu-background (gpu-upload-image context background
                                                            #:budgeted? #f)])
                (paint (surface-canvas gpu) gpu-background (draw context))
                (check-equal? (gpu-surface->rgba-bytes gpu) expected)
                (fight-renderer-close! r)))))
         (check-render (lambda (context) (fight-renderer-image! r demo-frame #f context)))
         (for ([view (in-list (list (highscore-presented-view inherited) (browser-view)
                                    (initials-view)))])
           (check-render (lambda (context) (highscore-renderer-image! r assets
                                                                      view #f context))))
         (define fight (fight-presented-frame (make-fight-session bank)))
         (paint (surface-canvas raster) background (fight-renderer-image! r fight #f))))
     (lambda () (fight-renderer-close! r) (gpu-context-close! context)))))

;; The PNGs use the same logical raster and assets as the application.

; preview-directory : (or/c #f string?)
;   Optional directory from IKPLUS_TOP50_PREVIEWS for retaining rendered comparison images.
(define preview-directory (getenv "IKPLUS_TOP50_PREVIEWS"))
(when preview-directory
  (define r (make-fight-renderer bank))
  (define browse (put-blue-over-table (browser-view)))
  (with-skia ([background (image-from-file stage)] [surface (make-surface 320 200)])
    (for ([file (in-list '("initials.png" "top50-fighter-under.png" "top50-fighter-over.png"))]
          [view (in-list (list (initials-view)
                               (struct-copy highscore-view browse [blue-over? #f])
                               (struct-copy highscore-view browse [blue-over? #t])))])
      (paint (surface-canvas surface) background (highscore-renderer-image! r assets view #f))
      (unless (send (surface->bitmap surface) save-file (build-path preview-directory file) 'png)
        (error 'top50-preview "could not write ~a" file))))
  (fight-renderer-close! r))
