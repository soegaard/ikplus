#lang racket/base

;;; High Scores / Table and Moving Border Composition

;; Draws the Top 50 over the shared fighter/HUD presentation using original bitmap glyphs and colored
;; IK+ logos. The output is a logical 320-by-200 palette-index overlay for the existing fight
;; renderer.
;;
;; A highscore-view supplies up to six visible score rows, their first rank, optional flashing
;; initials cell, fighter frame and border clock. BCD hundreds are formatted with trailing zeros, and
;; belt labels come from the fight score tables. Twelve logos circulate around the table using the
;; eight original color patterns. Blue's overlap flag controls whether that fighter appears behind or
;; over the text.
;;
;; compose-highscore-indices! is the exported painter. It combines these layers in the selected order
;; without advancing the browser, editor or border time.

(require "bank.rkt" "session.rkt" "table.rkt"
         "../fight/bank.rkt" "../fight/composite.rkt" "../fight/hud.rkt"
         "../fight/painter.rkt" "../fight/score.rkt" "../fight/state.rkt")

(provide compose-highscore-indices!)

; draw-table! : fight-bank? highscore-bank? highscore-view? (-> exact-integer? exact-integer? byte?
;     void?) -> void?
;   Paints headings and up to six score rows, replacing the active initials cell with its flashing
;   selection glyph.
(define (draw-table! bank assets view put!)
  (define font (bank-bytes bank 'scene_font))
  (define (cell! code index color)
    (draw-glyph! put! font 5 code (* 8 (remainder index 40)) (* 8 (quotient index 40))
                 color #:outline? #t))
  (define (number! n digits cell)
    (for/fold ([leading? #t]) ([shift (in-range (* 4 (sub1 digits)) -1 -4)] [i (in-naturals)])
      (define code (bitwise-and (arithmetic-shift n (- shift)) 15))
      (define blank? (and leading? (zero? code) (positive? shift)))
      (cell! (if blank? #x10 code) (+ cell i) 9)
      blank?))
  (for ([byte (in-bytes (highscore-bank-headings assets) 0 27)] [i (in-naturals #x28a)]
                                                                #:unless (= byte #x40))
    (cell! (- byte #x30) i 4))
  (define cursor-line (highscore-view-cursor-line view))
  (for ([row (in-list (highscore-view-rows view))] [line (in-naturals)])
    (define index (+ (highscore-view-first-row view) line 1))
    (define cell (+ #x2b1 (* 40 line)))
    (define bcd-rank (+ (* 16 (quotient index 10)) (remainder index 10)))
    (number! bcd-rank 2 (add1 cell))
    (cond
      [(eqv? line cursor-line)
       (define start (integer-bytes->integer (highscore-bank-initials-cells assets) #f #t
                                             (* line 2) (* (add1 line) 2)))
       (define selected (highscore-view-position view))
       (for ([byte (in-bytes (highscore-view-accepted view))] [i (in-naturals)])
         (cond [(= i selected) (cell! (highscore-view-glyph view) (+ start i)
                                      (highscore-view-color view))]
               [else (cell! byte (+ start i) (if (< i selected) 4 9))]))]
      [else
       (for ([byte (in-bytes (score-row-initials row))] [i (in-naturals 7)])
         (cell! byte (+ cell i) 9))])
    (define total (arithmetic-shift (score-row-score row) 8))
    (for ([byte (in-bytes (belt-name bank total))] [i (in-naturals 12)])
      (cell! (- byte #x30) (+ cell i) 9))
    (number! total 6 (+ cell 21))))

; draw-border! : highscore-bank? exact-nonnegative-integer? (-> exact-integer? exact-integer? byte?
;     void?) -> void?
;   Paints twelve moving IK+ logos around the table using the original eight color patterns.
(define (draw-border! assets ticks put!)
  (define phase (modulo (* ticks 2) 64))
  (define pattern (modulo (- (quotient ticks 32)) 8))
  (define half (quotient phase 2))
  (define border (highscore-bank-border assets))
  (define (piece! index raw-x y)
    ;; The pixel-X blitter starts 32 pixels left of its incoming coordinate.
    (define x (- raw-x 32))
    (define start (* 48 (modulo (+ pattern index) 8)))
    (for* ([row (in-range 3)] [column (in-range 16)])
      (define color (bytes-ref border (+ start (* row 16) column)))
      (unless (zero? color) (put! (+ x column) (+ y row) color))))
  (for ([i (in-range 4)]) (piece! i (+ 80 phase (* 64 i)) 120))
  (for ([i (in-range 2)]) (piece! (+ 4 i) 336 (+ 120 half (* 32 i))))
  (for ([i (in-range 4)]) (piece! (+ 6 i) (- 336 phase (* 64 i)) 184))
  (for ([i (in-range 2)]) (piece! (+ 10 i) 80 (- 184 half (* 32 i)))))

; compose-highscore-indices! : fight-bank? highscore-bank? highscore-view? bytes? [#:paused? boolean?]
;     [#:hats (or/c #f (vectorof (or/c #f hat-patch?)))] -> bytes?
;   Composes fighters, table, HUD and moving border into an index buffer, respecting the chosen
;   blue-fighter overlap order.
(define (compose-highscore-indices! bank assets view dest #:paused? [paused? #f] #:hats [hats #f])
  (define frame (highscore-view-frame view))
  (define ticks (highscore-view-border-ticks view))
  (cond
    [(highscore-view-rows view)
     (define-values (put! sprite! body! filter-shadows!)
       (make-fight-painters! bank frame dest #:hats hats))
     (define bodies (fight-picture-bodies (fight-display-picture frame)))
     (define (draw-slot! slot)
       (define body (for/first ([body (in-list bodies)] #:when (= (fight-body-slot body)
                                                                  slot)) body))
       (paint-fight-body! bank body body! sprite!))
     (draw-slot! 1)
     (draw-slot! 0)
     (cond [(highscore-view-blue-over? view)
            (draw-table! bank assets view put!)
            (draw-slot! 2)
            (filter-shadows!)]
           [else
            (draw-slot! 2)
            (filter-shadows!)
            (draw-table! bank assets view put!)])
     (draw-fight-hud! bank frame put! sprite! paused?)
     (when ticks (draw-border! assets ticks put!))]
    [else
     (compose-fight-indices! bank frame dest #:paused? paused? #:hats hats)
     (when ticks
       (draw-border! assets ticks (lambda (x y value) (bytes-set! dest (+ x (* y 320)) value))))])
  dest)
