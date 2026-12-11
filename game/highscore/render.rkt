#lang racket/base

;;; High Scores / Shared Renderer Cache Adapter

;; Presents a highscore-view through the fight renderer's reusable index/RGBA buffers and CPU/GPU
;; image cache. Sharing that renderer avoids a second resource owner for the same logical foreground
;; and scanline palettes.
;;
;; The cache key represents visible table/cursor/border data, fighter presentation and cosmetic
;; inputs. For a paused HUD it retains only the master-counter bits that affect blinking, so
;; unrelated counter changes do not force recomposition.
;;
;; highscore-renderer-image! is the exported entry point. It supplies compose-highscore-indices! to
;; the shared renderer and returns the cached or newly composed image; the caller retains
;; responsibility for the fight renderer's lifetime.

(require "composite.rkt" "session.rkt" "../fight/render.rkt" "../fight/state.rkt")

(provide highscore-renderer-image!)

; highscore-renderer-image! : fight-renderer? highscore-bank? highscore-view? boolean? [(or/c #f
;     gpu-context?)] [#:hats (or/c #f (vectorof (or/c #f hat-patch?)))] -> image?
;   Composes and caches the score-screen image, retaining only the master-tick bits needed for paused
;   HUD blinking.
(define (highscore-renderer-image! renderer assets view paused? [context #f] #:hats [hats #f])
  (define frame (highscore-view-frame view))
  (define hud (fight-display-hud frame))
  (define key
    (list paused? hats
          (struct-copy highscore-view view
            [frame (struct-copy fight-display frame
                     [hud (struct-copy fight-hud hud
                            [master (if paused?
                                        (bitwise-and
                                         (fight-hud-master hud) 16)
                                        0)])])])))
  (fight-renderer-compose! renderer key (fight-hud-belts hud)
                           (lambda (bank pixels)
                             (compose-highscore-indices! bank assets view pixels
                                                         #:paused? paused? #:hats hats))
                           context))
