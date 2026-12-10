#lang racket/base

;;; Campaign / Bonus HUD and Fighter Presentation

;; Checks that fight-to-bonus transitions preserve the original fighter placement, participant
;; colors, score HUD and messages. Campaign fixtures enter real bonus phases and compose their
;; displays into logical palette-index buffers.
;;
;; Coverage masks supply independent expected body placement. Tests compare white/red intro poses,
;; verify success-overlay cleanup before the next fight, and check that knockdown poses and newly
;; earned belt colors invalidate the cached overlay. A native-size raster/Metal comparison validates
;; the same red intro through both Skia paths.
;;
;; Run with raco test using the game renderer collections. The tests inspect visible pixels rather
;; than advancing a native window.

(require json racket/format racket/runtime-path rackunit skia skia/gpu
         "fixtures.rkt" "../session.rkt"
         "../../fight/composite.rkt" "../../fight/render.rkt"
         "../../fight/state.rkt" "../../bonus/ball/world.rkt")

; indices : fight-display? -> bytes?
;   Composes a fight presentation into a fresh 320-by-200 palette-index buffer.
(define (indices frame)
  (compose-fight-indices! bank frame (make-bytes (* 320 200))))

; at : bytes? (integer-in 0 319) (integer-in 0 199) -> byte?
;   Reads the palette index at a screen coordinate in a 320-pixel-wide buffer.
(define (at pixels x y) (bytes-ref pixels (+ (* y 320) x)))

; masks-file : path?
;   Packaged fighter coverage used to verify bonus body placement in presentation tests.
(define-runtime-path masks-file "../../assets/provisional_collision_masks.json")

; fighter-masks : (hash/c symbol? jsexpr?)
;   Decoded fighter coverage indexed by pose name for rendered-placement comparisons.
(define fighter-masks (hash-ref (call-with-input-file masks-file read-json) 'fighters))

(test-case "Bonus intros use the original white and red pose masks, palette and HUD"
  (for* ([slot '(0 1)] [face '(left right)])
    (define c (make-campaign-session bank masks #:humans (if (= slot 0) '(1 0 0)
                                                             '(0 1 0))))
    (enter-fixture-bonus! c)
    (when (eq? face 'right) (campaign-step! c #(7 7)))
    (define frame (campaign-view c))
    (define before (campaign-diagnostics c))
    (define pixels (indices frame))
    (check-equal? (fight-hud-humans (fight-display-hud frame)) (if (= slot 0) '(1
                                                                                0 0) '(0 1 0)))
    (check-equal? (fight-picture-message (fight-display-picture frame)) #x16)
    ;; R66 pose 58, source pixel (17,46), or pose 35 at (19,46).
    ;; Both carry plane pattern 6, which maps to the selected belt index.
    (define sample-x (if (eq? face 'left) (+ 112 (- 79 17)) (+ 144 19)))
    (check-equal? (at pixels sample-x 142) (+ 12 slot))
    (check-equal? (at pixels 319 199) transparent-index)
    (for* ([y (in-range 8)] [x (in-range 304 320)])
      (check-equal? (at pixels x y) 0 "bonus countdown is blank"))
    (check-equal? before (campaign-diagnostics c))
    (check-equal? frame (campaign-view c))
    ;; Drop the intro message to compare the entire body with the independent
    ;; masks used by the collision service.
    (step! c (campaign-hold c))
    (define body (indices (campaign-view c)))
    (define pose (if (eq? face 'left) 58 35))
    (define key (string->symbol (format "fighter_~a" (~r pose #:min-width 3
                                                         #:pad-string "0"))))
    (define rows (hash-ref (hash-ref fighter-masks key) 'rows))
    (define origin (if (eq? face 'left) 112 144))
    (for ([row (in-list rows)] [y (in-naturals 96)])
      (for ([dx (in-range 80)])
        (check-equal? (not (= (at body (+ origin dx) y) transparent-index))
                      (bitwise-bit-set? row (if (eq? face 'left) dx (- 79 dx))))))))

(test-case "The success overlay clears before the next clean fight frame"
  (define c (make-campaign-session bank masks))
  (enter-fixture-bonus! c)
  (step! c 100)
  (set-world-spawned! (bonus-world c) 64)
  (set-world-stopped?! (bonus-world c) #t)
  (step! c 1)
  (define frame (campaign-view c))
  (check-equal? (fight-picture-message (fight-display-picture frame)) #x15)
  (check-equal? (fight-picture-message-number (fight-display-picture frame)) #x50)
  (check-equal? (totals c) '(#x5000 0 0))
  (define success (indices frame))
  (step! c 100)
  (define clear (indices (campaign-view c)))
  (check-not-equal? (subbytes success (* 320 117) (* 320 138))
                    (subbytes clear (* 320 117) (* 320 138)))
  (check-equal? (subbytes success 0 (* 320 16)) (subbytes clear 0 (* 320 16)))
  (step! c 91)
  (define next (campaign-view c))
  (check-equal? (fight-hud-round (fight-display-hud next)) 4)
  (check-equal? (fight-hud-time (fight-display-hud next)) #x30)
  (check-false (fight-picture-message (fight-display-picture next)))
  (check-equal? (map fight-body-slot (fight-picture-bodies (fight-display-picture
                                                            next))) '(2 1 0)))

(test-case "Reaction pose and newly earned belt appear in the cached raster overlay"
  (define c (make-campaign-session bank masks))
  (enter-fixture-bonus! c)
  (step! c 100)
  (set-fighter-total-score! (fighter-at (campaign-fight c) 0) #x9900)
  (define r (make-fight-renderer bank))
  (define old (fight-renderer-image! r (campaign-view c) #f))
  (put-ball! c 3 (make-ball #:x 90 #:y 53))
  (step! c 1)
  (define changed (fight-renderer-image! r (campaign-view c) #f))
  (check-not-eq? old changed)
  (check-eq? changed (fight-renderer-image! r (campaign-view c) #f))
  (define pix (image->rgba-bytes changed))
  (define belt-offset (* 4 (+ (* 142 320) 174)))
  (check-equal? (subbytes pix belt-offset (+ belt-offset 4)) (bytes 238 238 0 255))
  (clear-balls! c)
  (put-ball! c 3 (make-ball #:x 104 #:y 53))
  (step! c 1)
  (check-true (world-hit? (bonus-world c)))
  (check-not-equal? (map fight-body-pose (fight-picture-bodies (fight-display-picture
                                                                (campaign-view c))))
                    '(58))
  (fight-renderer-close! r))

(when (getenv "IKPLUS_TEST_METAL")
  (test-case "Raster and Metal agree on a red campaign intro at native size"
    (define c (make-campaign-session bank masks #:humans '(0 1 0)))
    (enter-fixture-bonus! c)
    (define r (make-fight-renderer bank))
    (define gpu (make-gpu-context #:backend 'metal))
    (define snapshot (campaign-view c))
    (define (draw! canvas [context #f])
      (canvas-clear! canvas "#456789")
      (draw-image-rect! canvas (fight-renderer-image! r snapshot #f context) 0 0 320 200
                        #:sampling 'nearest))
    (dynamic-wind
     void
     (lambda ()
       (define expect
         (with-skia ([s (make-surface 320 200)])
           (draw! (surface-canvas s))
           (with-skia ([snap (surface-snapshot s)]) (image->rgba-bytes snap))))
       (call-with-gpu-context
        gpu
        (lambda ()
          (with-skia ([s (make-gpu-surface gpu 320 200)])
            (draw! (surface-canvas s) gpu)
            (check-equal? (gpu-surface->rgba-bytes s) expect)
            (fight-renderer-close! r)))))
     (lambda () (fight-renderer-close! r) (gpu-context-close! gpu)))))
