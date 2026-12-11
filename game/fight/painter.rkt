#lang racket/base

;;; Fight / Body, Sprite and Shadow Painters

;; Provides low-level indexed painters used to compose fight frames and bonus presentations. It
;; translates original body canvases and auxiliary sprites into a reusable logical-screen buffer,
;; including mirroring, player colors and hit feedback.
;;
;; The overlay is 320 by 200 palette-index bytes. Fighter anchors are byte-wrapped two-pixel
;; coordinates converted with 2*x-32; body art occupies an 80-by-96 canvas. Original indices coexist
;; with local blue-player and hat entries. Fighter shadow masks are combined in the eight-row floor
;; strip before the original width filter is applied, preserving overlaps between bodies.
;;
;; make-fight-painters! clears the overlay and returns pixel, sprite, body and shadow-filter
;; procedures bound to its buffers and bank. paint-fight-body! uses those procedures to draw a
;; published body or prop plus its score marker, knockdown marks and impact burst. Exported geometry
;; and index constants keep the compositor consistent with these painters.

(require "bank.rkt" "../game/number.rkt" "palette-indices.rkt" "state.rkt"
         "../christmas/hats.rkt")

(provide fight-width fight-height transparent-index floor-top blue-gi-index blue-belt-index
         make-fight-painters! paint-fight-body!)

; fight-width : exact-integer?
;   Width of the logical fighter/HUD overlay in pixels.
(define fight-width 320)

; fight-height : exact-integer?
;   Height of the logical fighter/HUD overlay in pixels.
(define fight-height 200)

; transparent-index : exact-integer?
;   Palette-index sentinel marking untouched pixels that reveal the scenery underneath.
(define transparent-index #xff)

; floor-top : exact-integer?
;   First screen row of the eight-row floor strip receiving fighter shadows.
(define floor-top 192)
;; Extra indices carry the blue player's colours through the same painter
;; order as the retail colours. A later draw replaces the entire index.

; body-indices : vector?
;   Per-fighter mappings from the eight body colors to the original 16-color scene palette.
(define body-indices '#(#(0 2 4 6 8 10 12 14)
                        #(0 2 5 7 8 10 13 15)
                        #(0 2 1 3 8 10 9 11)))

; blue-human-indices : vector?
;   Body-color mapping giving a human blue fighter separate gi and belt palette entries.
(define blue-human-indices (vector 0 2 blue-gi-index 3 8 10 blue-belt-index 11))

; coarse->pixel : exact-integer? -> exact-integer?
;   Wraps a fighter anchor to a byte, doubles it and subtracts the original 32-pixel screen offset.
(define (coarse->pixel x) (- (* 2 (u8 x)) 32))

; make-fight-painters! : fight-bank? fight-display? bytes? [#:bonus-shadows? boolean?] [#:hats (or/c
;     #f (vectorof (or/c #f hat-patch?)))] -> (values (-> exact-integer? exact-integer? byte? void?)
;     (-> symbol? exact-integer? exact-integer? void?) (->* ((integer-in 0 2) byte? exact-integer?
;     (integer-in 0 1)) (boolean?) void?) (-> void?))
;   Initializes the overlay and returns painters for pixels, sprites, bodies and the original
;   floor-shadow filter.
(define (make-fight-painters! bank frame dest #:bonus-shadows? [bonus-shadows? #f]
                              #:hats [hats #f])
  (bytes-fill! dest transparent-index)
  ;; The HUD replaces its own cells. The clean scene's upper band is black.
  (for ([i (in-range (* fight-width 16))]) (bytes-set! dest i 0))
  ;; The campaign bonus supplies its own backdrop and shadows.
  (define hud (fight-display-hud frame))
  (define bonus? (eq? (fight-hud-phase hud) 'bonus))
  (define blue-human? (positive? (list-ref (fight-hud-humans hud) 2)))
  (define floor (bank-bytes bank 'floor))
  (define floor-start (* floor-top fight-width))
  (for ([pixel (in-bytes floor)] [i (in-naturals floor-start)]
                                 #:unless (and bonus? (not bonus-shadows?)))
    (bytes-set! dest i (bitwise-and pixel 14)))
  (define (put! x y index)
    (when (and (<= 0 x 319) (<= 0 y 199)) (bytes-set! dest (+ x (* y fight-width)) index)))
  (define (put-shadow! x y)
    (when (<= 0 x 319)
      (define i (+ x (* y fight-width)))
      (bytes-set! dest i (bitwise-ior 1 (bytes-ref dest i)))))
  (define (blit! src stride x y bounds mirror? mapping)
    (define x0 (car bounds))
    (define x1 (caddr bounds))
    (for* ([sy (in-range (cadr bounds) (cadddr bounds))] [sx (in-range x0 x1)])
      (define value (bytes-ref src (+ (* sy stride) sx)))
      (unless (zero? value)
        (put! (+ x (if mirror? (- (sub1 stride) sx) sx)) (+ y sy)
              (if mapping (vector-ref mapping value) value)))))
  (define (sprite! name x y)
    (define sprite (hash-ref (bank-sprites bank) name))
    (define w (sprite-data-width sprite))
    (blit! (sprite-data-pixels sprite) w x y (list 0 0 w (sprite-data-height sprite)) #f #f))
  (define (body! slot pose x facing [player? #t])
    (define p (bank-pose bank pose))
    (define mirrored? (positive? facing))
    (define origin (coarse->pixel x))
    (when (eq? (pose-data-state p) 'drawn)
      (blit! (pose-data-pixels p) 80 origin 96 (pose-data-bounds p) mirrored?
             (if (and player? blue-human? (= slot 2))
                 blue-human-indices
                 (vector-ref body-indices slot)))
      (define hat (and hats player? (vector-ref hats pose)))
      (when hat
        (paint-hat! hat origin 96 mirrored?
                    (lambda (px py ink) (put! px py (+ hat-first-index (sub1 ink)))))))
    (unless (or (and bonus? (not bonus-shadows?))
                (eq? (pose-data-state p) 'zero_pointer))
      (define bank-bytes* (bank-bytes bank 'shadows))
      (for* ([row (in-range 8)] [col (in-range 10)])
        (define bits (bytes-ref bank-bytes* (+ (* pose 80) (* row 10) col)))
        (unless (zero? bits)
          (for ([bit (in-range 8)] #:when (bitwise-bit-set? bits (- 7 bit)))
            (define local-x (+ (* col 8) bit))
            (put-shadow! (+ origin (if mirrored? (- 79 local-x) local-x)) (+ floor-top row)))))))
  (define (filter-shadows!)
    ;; Each original edge-filter chain only writes plane zero. Filter the
    ;; combined shadow data once, retaining the backdrop's other plane bits.
    (for ([widths (in-list (bank-shadow-filter-widths bank))]
          [i (in-range floor-start (* 200 fight-width) fight-width)]
          #:unless (and bonus? (not bonus-shadows?)))
      (define (copy-bit! x from)
        (define pos (+ i x))
        (bytes-set! dest pos (bitwise-ior (bitwise-and (bytes-ref dest pos) 14)
                                          (bitwise-and (bytes-ref dest (+ i from)) 1))))
      (for ([width (in-list widths)])
        (for ([x (in-range (sub1 width))]) (copy-bit! x (add1 x)))
        (for ([x (in-range 319 (- 320 width) -1)]) (copy-bit! x (sub1 x))))))
  (values put! sprite! body! filter-shadows!))

; paint-fight-body! : fight-bank? fight-body? (->* ((integer-in 0 2) byte? exact-integer? (integer-in
;     0 1)) (boolean?) void?) (-> symbol? exact-integer? exact-integer? void?) -> void?
;   Draws a body or prop together with any active award marker, knockdown marks and impact burst.
(define (paint-fight-body! bank f body! sprite!)
  (define pose (fight-body-pose f))
  (define x (fight-body-x f))
  (define facing (fight-body-facing f))
  (body! (fight-body-slot f) pose x facing (not (fight-prop? f)))
  (when (<= #x24 pose #x2f)
    (when (positive? (fight-body-award-ticks f))
      (sprite! (string->symbol (format "award-~a-~a" (fight-body-award-slot f)
                                       (fight-body-award-id f)))
               (coarse->pixel (fight-body-award-x f)) (fight-body-award-y f)))
    (when (and (positive? (fight-body-hit-ticks f)) (memv pose '(#x27 #x2b #x2f)))
      (define side (+ (quotient (- pose #x27) 4) (* 3 facing)))
      (sprite! (string->symbol (format "mark-~a-~a" side (fight-body-mark-phase f)))
               (coarse->pixel (+ x (s16 (bank-u16 bank 'mark-position (+ #x918e (* side 2))))))
               (bank-u16 bank 'mark-position (+ #x919a (* side 2)))))
    (when (and (fight-body-burst? f) (<= #x28 pose #x2a))
      (sprite! (string->symbol (format "burst-~a" (- pose #x28)))
               (coarse->pixel (fight-body-burst-x f)) 131))))
