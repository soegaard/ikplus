#lang racket/base

;;; Graphics / Glyph Pixels and Viewport Tests

;; Compares the retail text painter with exact cells from the packaged glyph atlas. Rendering
;; fixtures use Skia at logical size and nearest sampling, so a mapping or source-rectangle error
;; appears as a pixel mismatch.
;;
;; Additional checks reject unsupported characters and verify viewport behavior for the taller title
;; content, including its fractional fit path. These tests cover the reusable drawing/geometry
;; boundary rather than a particular scene's layout.
;;
;; Run with raco test using the Skia collection. No game session, controller or native application
;; window is needed.

(require rackunit racket/runtime-path skia "../font.rkt" "../viewport.rkt")

; font-path : path?
;   Original HUD atlas whose pixels are compared with text-renderer output.
(define-runtime-path font-path "../../assets/font/font_atlas_128x32.png")
(test-case "Retail text uses exact atlas tiles with nearest sampling"
  (with-skia ([atlas (image-from-file font-path)] [surface (make-surface 80 8)])
    (define canvas (surface-canvas surface))
    (canvas-clear! canvas "#00000000")
    (draw-retail-text canvas atlas "0123456789" 0 0)
    (with-skia ([snapshot (surface-snapshot surface)])
      (define actual (image->rgba-bytes snapshot))
      (define expected (image->rgba-bytes atlas))
      (for ([y (in-range 8)])
        (check-equal? (subbytes actual (* y 80 4) (* (add1 y) 80 4))
                      (subbytes expected (* y 128 4) (+ (* y 128 4) (* 80 4))))))))
(test-case "Glyph rejection and title-height viewport behavior are preserved"
  (check-equal? (retail-character-index #\a) (retail-character-index #\A))
  (check-exn exn:fail? (lambda () (retail-character-index #\@)))
  (check-equal? (call-with-values (lambda () (viewport 640 480)) list) '(2 0 40))
  (check-equal? (call-with-values (lambda () (viewport 320 200 256)) list)
                '(25/32 35 0)))
