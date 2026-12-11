#lang racket/base

;;; Fight / Indexed Frame Composition

;; Combines a published fight display with original artwork to produce the logical 320-by-200
;; foreground overlay. Drawing remains independent of the window and of simulation advancement so the
;; same display can be composed repeatedly.
;;
;; The destination is one palette-index byte per pixel, with a sentinel for untouched scenery. A
;; separate RGBA palette varies by scanline to reproduce the original raster colors; extra indices
;; distinguish the third human's clothing, local text and Christmas hats. Body order, message
;; placement and the combined floor-shadow filter are applied before belt messages and the HUD.
;;
;; compose-fight-indices! fills the overlay from a fight-display. make-fight-palette builds the
;; scanline palettes from the bank and current belts. fight-indices->rgba! converts the overlay
;; through those palettes, making sentinel pixels transparent for composition over scenery.

(require "bank.rkt" "hud.rkt" "painter.rkt" "palette-indices.rkt" "state.rkt"
         "../christmas/hats.rkt")

(provide compose-fight-indices! fight-indices->rgba! make-fight-palette
         fight-width fight-height transparent-index)

; compose-fight-indices! : fight-bank? fight-display? bytes? [#:paused? boolean?] [#:bonus-shadows?
;     boolean?] [#:hats (or/c #f (vectorof (or/c #f hat-patch?)))] -> bytes?
;   Builds the palette-index overlay in drawing order: bodies, scene message, shadow filter, belt
;   message and HUD.
(define (compose-fight-indices! bank frame dest #:paused? [paused? #f]
                                #:bonus-shadows? [bonus-shadows? #f] #:hats [hats #f])
  (define-values (put! sprite! body! filter-shadows!)
    (make-fight-painters! bank frame dest #:bonus-shadows? bonus-shadows? #:hats hats))
  (define picture (fight-display-picture frame))
  (for ([f (in-list (fight-picture-bodies picture))])
    (paint-fight-body! bank f body! sprite!))
  (draw-scene-message! bank picture put! sprite! (lambda (pose x) (body! 0 pose x 0)))
  (filter-shadows!)
  (draw-belt-message! bank frame put!)
  (draw-fight-hud! bank frame put! sprite! paused?)
  dest)

; make-fight-palette : fight-bank? (listof (integer-in 0 #xfff)) [#:bomb? boolean?] -> bytes?
;   Builds per-scanline RGBA palettes with score-derived belts, floor-shadow colors and local
;   player/cosmetic extensions.
(define (make-fight-palette bank belts #:bomb? [bomb? #f])
  (define colors (bank-bytes bank 'palette))
  (define blue-belt (and (pair? (cddr belts)) (caddr belts)))
  (define rgba (make-bytes (* fight-height palette-width 4) 255))
  (define (retail-color y index)
    (define pos (* 2 (+ (* y 16) index)))
    (integer-bytes->integer colors #f #t pos (+ pos 2)))
  (for* ([y (in-range fight-height)] [index (in-range palette-width)])
    (define i (+ (* y palette-width) index))
    (define rgb12
      (cond [(and (>= y 115) (= index 12)) (car belts)]
            [(and (>= y 115) (= index 13)) (cadr belts)]
            [(and (>= y 192) (= index 15)) #x333]
            [(= index blue-belt-index) (if (and (>= y 115) blue-belt) blue-belt (retail-color y 9))]
            [(= index blue-gi-index) (retail-color y 1)]
            [(= index local-ink-index) #xeee]
            [(>= index hat-first-index) (vector-ref hat-rgb12 (- index hat-first-index))]
            ;; Bomb mode changes lower COLOR01 at $C5CC. The separate
            ;; Copper write at $E64 clears it again for the floor.
            [(and bomb? (= index 1) (<= 115 y) (< y floor-top)) #xe00]
            [else (retail-color y index)]))
    (for ([component (in-range 3)] [shift '(-8 -4 0)])
      (bytes-set! rgba (+ (* 4 i) component)
                  (* 17 (bitwise-and (arithmetic-shift rgb12 shift) 15)))))
  rgba)

; fight-indices->rgba! : bytes? bytes? bytes? -> bytes?
;   Converts indexed pixels through their scanline palette, writing transparent RGBA for the
;   untouched-pixel sentinel.
(define (fight-indices->rgba! pixels palette rgba)
  (for ([y (in-range fight-height)])
    (define start (* y fight-width))
    (define palette-start (* y palette-width 4))
    (for ([i (in-range start (+ start fight-width))])
      (define color (bytes-ref pixels i))
      (define to (* 4 i))
      (cond [(= color transparent-index)
             (bytes-set! rgba to 0)
             (bytes-set! rgba (+ to 1) 0)
             (bytes-set! rgba (+ to 2) 0)
             (bytes-set! rgba (+ to 3) 0)]
            [else
             (define from (+ palette-start (* 4 color)))
             (bytes-copy! rgba to palette from (+ from 4))])))
  rgba)
