#lang racket/base

;;; Highscore / Render
;; Present high-score composition with the shared fighter renderer.

(require "composite.rkt" "session.rkt" "../fight/render.rkt" "../fight/state.rkt")

(provide highscore-renderer-image!)

; highscore-renderer-image! : any/c any/c any/c boolean? [any/c] [#:hats any/c] -> any/c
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
