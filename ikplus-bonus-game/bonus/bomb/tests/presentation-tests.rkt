#lang racket/base

;;; Bomb Bonus / Pixels, Palette and Layering

;; Checks the final bomb image using a fresh turn, a minimal fight HUD and the original fighter/bomb
;; banks. Pixel assertions operate on RGBA output at logical 320-pixel screen width.
;;
;; The tests verify opaque black bomb bodies, floor marks, red blast colors above the floor,
;; explosion overlap over the fighter and the third human's independent blue clothing. A backend
;; comparison checks native-size raster and Metal output for equality when GPU rendering is
;; available.
;;
;; Run with raco test using the game's Skia collections. These are rendering checks rather than
;; contact-mask or object-motion tests.

(require rackunit skia skia/gpu "../bank.rkt" "../session.rkt" "../render.rkt"
         (submod "../session.rkt" test-support)
         "../../../fight/bank.rkt" "../../../fight/state.rkt")

; bank : fight-bank?
;   Original fighter artwork and palettes used by the bomb-scene compositor fixtures.
(define bank (load-fight-bank))

; session : bomb-session?
;   Fresh bomb turn whose published geometry is rendered by the pixel-level checks.
(define session (make-bomb-session (load-bomb-bank) bank))
(for ([_ (in-range 185)]) (bomb-step! session 15))

; hud : fight-hud?
;   Minimal bonus HUD with a white human player, zero scores and neutral belt colors.
(define hud
  (fight-hud 'bonus 0 1 1 0 '(1 0 0) '(0 0 0) '(0 0 0) '(0 0 0)
             '(#x888 #x888)))

; pixel : bytes? (integer-in 0 319) (integer-in 0 199) -> bytes?
;   Extracts the four RGBA bytes at a logical pixel in a 320-pixel-wide test image.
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

(test-case "The bomb palette keeps red blast pixels above the dark floor marks"
  (define s (make-bomb-session (load-bomb-bank) bank))
  ;; A bomb's floor mark crosses black grout while a nearby blast is visible.
  (for ([_ (in-range 580)]) (bomb-step! s 15))
  (define renderer (make-bomb-renderer))
  (dynamic-wind
   void
   (lambda ()
     (define rgba (image->rgba-bytes (bomb-renderer-image! renderer s hud 1 #f)))
     (check-equal? (pixel rgba 101 192) (bytes 0 0 0 255))
     (check-equal? (pixel rgba 111 174) (bytes 238 0 0 255)))
   (lambda () (bomb-renderer-close! renderer))))

(test-case "A central blast covers overlapping fighter pixels"
  (define s (make-bomb-session (load-bomb-bank) bank))
  (set-bomb-session-phase! s 'play)
  (define renderer (make-bomb-renderer))
  (define bare
    (image->rgba-bytes (bomb-renderer-image! renderer s hud 1 #f)))
  (set-bomb-session-blasts! s (list (bomb-blast 120 #x4d)))
  ;; The renderer caches by revision, as a real foreground publication does.
  (set-bomb-session-revision! s 1)
  (define with-blast
    (image->rgba-bytes (bomb-renderer-image! renderer s hud 1 #f)))
  (check-not-equal? (pixel bare 250 176) (pixel with-blast 250 176))
  (check-equal? (pixel with-blast 250 176) (bytes 204 204 0 255))
  (bomb-renderer-close! renderer))

(test-case "A blue bomb player keeps the blue gi while the blast keeps its original colours"
  (define s (make-bomb-session (load-bomb-bank) bank #:participant 2))
  (define r (make-bomb-renderer))
  (define local-hud (struct-copy fight-hud hud [belts '(#x888 #x888 #x0f0)]))
  (set-bomb-session-phase! s 'play)
  (define bare (image->rgba-bytes (bomb-renderer-image! r s local-hud 6 #f)))
  (define (count-color image color)
    (for/sum ([i (in-range (* 320 115 4) (bytes-length image) 4)]
              #:when (bytes=? (subbytes image i (+ i 4)) color))
      1))
  (check-true (positive? (count-color bare (bytes 0 0 255 255))))
  (check-true (positive? (count-color bare (bytes 0 255 0 255))))
  (set-bomb-session-blasts! s (list (bomb-blast 120 #x4d)))
  (set-bomb-session-revision! s 1)
  (define blast (image->rgba-bytes (bomb-renderer-image! r s local-hud 6 #f)))
  (check-equal? (pixel blast 250 176) (bytes 204 204 0 255))
  (bomb-renderer-close! r))

(when (getenv "IKPLUS_TEST_METAL")
  (test-case "Bomb raster and Metal output agree at native size"
    (define renderer (make-bomb-renderer))
    (define gpu (make-gpu-context #:backend 'metal))
    (define expected
      (with-skia ([surface (make-surface 320 200)])
        (canvas-clear! (surface-canvas surface) "#456789")
        (draw-image-rect! (surface-canvas surface)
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
            (draw-image-rect! (surface-canvas surface)
                              (bomb-renderer-image! renderer session hud 1 #f gpu)
                              0 0 320 200 #:sampling 'nearest)
            (check-true (bytes=? (gpu-surface->rgba-bytes surface) expected))))))
     (lambda () (bomb-renderer-close! renderer) (gpu-context-close! gpu)))))
