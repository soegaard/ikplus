#lang racket/base

(require rackunit skia skia/gpu "../bank.rkt" "../session.rkt" "../render.rkt"
         "../../fight/bank.rkt" "../../fight/state.rkt")

(define bank (load-fight-bank))
(define session (make-bomb-session (load-bomb-bank) bank))
(for ([_ (in-range 185)]) (bomb-step! session 15))
(define hud
  (fight-hud 'bonus 0 1 1 0 '(1 0 0) '(0 0 0) '(0 0 0) '(0 0 0)
             '(#x888 #x888)))

(define (pixel data x y)
  (define start (* 4 (+ x (* 320 y))))
  (subbytes data start (+ start 4)))

(test-case "Bomb body is opaque black and a resting parent has a floor mark"
  (define renderer (make-bomb-renderer))
  (define image (bomb-renderer-image! renderer session hud 1 #f))
  (define rgba (image->rgba-bytes image))
  (check-equal? (pixel rgba 132 182) (bytes 0 0 0 255))
  (check-equal? (pixel rgba 132 193) (bytes 51 51 51 255))
  (check-equal? (pixel rgba 319 50) (bytes 0 0 0 0))
  (check-eq? image (bomb-renderer-image! renderer session hud 1 #f))
  (bomb-renderer-close! renderer))

(when (getenv "IKPLUS_TEST_METAL")
  (test-case "Bomb raster and Metal output agree at native size"
    (define renderer (make-bomb-renderer))
    (define gpu (make-gpu-context #:backend 'metal))
    (define expected
      (with-skia ([surface (make-surface 320 200)])
        (canvas-clear! (surface-canvas surface) "#456789")
        (draw-image-rect (surface-canvas surface)
                         (bomb-renderer-image! renderer session hud 1 #f)
                         0 0 320 200 #:sampling 'nearest)
        (with-skia ([snap (surface-snapshot surface)])
          (image->rgba-bytes snap))))
    (dynamic-wind
      void
      (lambda ()
        (call-with-gpu-context
         gpu
         (lambda ()
           (with-skia ([surface (make-gpu-surface gpu 320 200)])
             (canvas-clear! (surface-canvas surface) "#456789")
             (draw-image-rect (surface-canvas surface)
                              (bomb-renderer-image! renderer session hud 1 #f gpu)
                              0 0 320 200 #:sampling 'nearest)
             (check-true (bytes=? (gpu-surface->rgba-bytes surface) expected))))))
      (lambda () (bomb-renderer-close! renderer) (gpu-context-close! gpu)))))
