#lang racket/base

;;; Scenery / Reflection and Shoreline Waves

;; Reconstructs the continually animated water from $18A1E, $18C7E, $18CE2 and $18DC2. It derives
;; both sun-reflection artwork variants and shoreline mask bytes from the same live phases, allowing
;; foam to reuse exactly those masks.
;;
;; water-world owns twenty-one five-bit row phases, current variants/low/high masks and byte
;; counters. Embedded tables map phase to level to row variant. On even master ticks, phases advance
;; modulo 32 and masks are published; a wrapping update counter then perturbs phases for subsequent
;; visits using the era-dependent reseed table. Shore sites are original row-interleaved planar byte
;; offsets, not pixel pairs.
;;
;; make-water-world initializes the tables. water-step! accepts the scene master byte or uses its
;; local service count. Reflection/shore accessors expose current variants, positions and masks
;; without advancing them; water-sun-x/y identify the reflection origin. The retained JSON tables are
;; offline validation references only.

(require racket/vector)

(provide make-water-world
         water-step!
         water-reflection-frame
         water-shore-frame
         water-shore-position
         water-shore-mask
         water-sun-x
         water-sun-y
         (struct-out water-world))

;;; Retail Lookup Tables
;; These immutable vectors contain the values consumed by the water routines.
;; The original byte/word widths are documented below; Racket stores the decoded integers.
;; Addresses refer to the retail image loaded at $600 (SHA-1
;; 87e53039e2330e6fc626e9938555745be88e71e6). The Python graphics tools retain the
;; extraction in assets/retail_water_tables.json and check these literals against it.
;;
;; Reflection row r = 0..20 corresponds to screen y = 78+r. The lookup chain is:
;;   phase[r] (0..31) -> phase-levels (0..11) -> row-variants[r] (0..8).
;; The resulting variant selects both mask bytes and a 64-pixel-wide atlas tile.
;; The nine 16-byte reflection patterns at $18BB2 are already baked into that atlas;
;; those graphics bytes are needed by the Python tools, not by this state model.

;; InitializeWaterTables copies only the first 21 of the 26 stored seed bytes.
;; Each world copies this vector before advancing its own phases.

; initial-phases : (vectorof (integer-in 0 31))
;   Twenty-one starting phases from $18A04, in reflection-row order.
(define initial-phases
  '#(0 9 20 30 6 15 22 29 4 10 16 22 27 0 4 9 13 17 21 25 28))

;; $18A40 initializes every step byte to 31, which acts as -1 modulo 32.

; phase-deltas : (vectorof (integer-in 0 31))
;   Twenty-one phase additions applied on even master ticks, then reduced modulo 32.
(define phase-deltas
  '#(31 31 31 31 31 31 31 31 31 31 31 31 31 31 31 31 31 31 31 31 31))

; phase-levels : (vectorof (integer-in 0 11))
;   Thirty-two bytes at $18A60 mapping each phase to a column in row-variants.
(define phase-levels
  '#(6 7 8 9 10 10 11 11 11 11 11 10 10 9 8 7
     5 4 3 2 1 0 0 0 0 0 0 1 1 2 3 4))

;; A mask covers eight horizontal pixels; bit 7 is the leftmost pixel.
;; Low-bit runs therefore grow from the right: variant 3 is #x07 = #b00000111.

; low-masks : (vectorof byte?)
;   Nine bytes at $18A80: variant n selects a run of n low bits, from zero to eight.
(define low-masks '#(#x00 #x01 #x03 #x07 #x0f #x1f #x3f #x7f #xff))

;; These are bit reversals of low-masks: variant 3 is #xe0 = #b11100000.

; high-masks : (vectorof byte?)
;   Nine bytes at $18A89: variant n selects a run of n high bits, from zero to eight.
(define high-masks '#(#x00 #x80 #xc0 #xe0 #xf0 #xf8 #xfc #xfe #xff))

;; Each inner vector is one complete row; columns are levels 0..11 from left to right.
;; The original stores a 22nd row outside the water loop's indexed range; it is omitted here.
;; A variant is an atlas index, corresponding to an original reflection-record offset of 16*n.

; row-variants : (vectorof (vectorof (integer-in 0 8)))
;   Twenty-one rows of twelve bytes at $18AAA, indexed by reflection row and phase level.
(define row-variants
  '#(#(0 0 0 0 0 0 0 0 1 1 1 1)
     #(0 0 0 0 0 0 0 1 1 1 1 1)
     #(0 0 0 0 0 0 1 1 1 1 1 2)
     #(0 0 0 0 0 1 1 1 1 2 2 2)
     #(0 0 0 0 1 1 1 1 2 2 2 2)
     #(0 0 0 0 1 1 1 2 2 2 2 3)
     #(0 0 0 0 1 1 1 2 2 2 3 3)
     #(0 0 0 1 1 1 2 2 2 3 3 4)
     #(0 0 0 1 1 2 2 2 3 3 4 4)
     #(0 0 0 1 1 2 2 3 3 3 4 4)
     #(0 0 0 1 1 2 2 3 3 4 4 5)
     #(0 0 1 1 2 2 3 3 4 4 5 5)
     #(0 0 1 1 2 2 3 3 4 4 5 5)
     #(0 0 1 1 2 2 3 4 4 5 5 6)
     #(0 0 1 1 2 2 3 4 4 5 5 6)
     #(0 0 1 1 2 3 3 4 4 5 6 6)
     #(0 0 1 1 2 3 3 4 5 5 6 7)
     #(0 0 1 2 2 3 4 4 5 6 6 7)
     #(0 0 1 2 2 3 4 4 5 6 7 7)
     #(0 0 1 2 2 3 4 5 5 6 7 8)
     #(0 1 1 2 3 3 4 5 6 7 7 8)))

;; The Amiga layout interleaves four 40-byte bitplanes per 320-pixel screen row.
;; Each entry points into plane 0: y = offset quotient 160, x = 8*(offset remainder 160).
;; For example, 14241 = 89*160+1 places site 0 at pixel (8,89); its patch is eight pixels wide.

; shore-offsets : (vectorof exact-nonnegative-integer?)
;   Eighteen framebuffer-relative byte offsets from the longwords at $18D56, in site order.
(define shore-offsets
  '#(14241 14082 13923 13764 13605 13446 13287 13129 12970
     12811 12827 12988 13149 13310 13471 13632 13954 14118))

;; These index the live concatenated mask arrays: 0..20 selects low[row],
;; 21..41 selects high[index-21]. For example, site 10 uses index 23 = high row 2.

; shore-sources : (vectorof (integer-in 0 41))
;   Eighteen word indices at $18D9E, paired by site with shore-offsets.
(define shore-sources
  '#(20 19 18 16 14 13 11 10 8 5 23 24 27 30 33 35 36 38))

;; Index = ((era >> 4) + (row & 3)) & 15. Add the encoded value modulo 32;
;; 31 acts as -1, 28 as -4 and 30 as -2. These are modular additions, not signed bytes.

; reseed-deltas : (vectorof (integer-in 0 31))
;   Sixteen bytes at $19190 added to row phases after every 256 phase updates.
(define reseed-deltas '#(31 1 31 31 2 28 6 30 2 30 1 31 31 1 3 29))

; water-sun-x : exact-integer?
;   Left screen pixel of the sun-reflection artwork.
(define water-sun-x 128)

; water-sun-y : exact-integer?
;   Top screen row of the sun-reflection artwork.
(define water-sun-y 78)

;; counter: original $1884E, era: $1884F, seed-shift: $1884D.
(struct water-world (tick phases frames low high counter era seed-shift)
  #:mutable #:transparent)
;; tick : exact-integer?
;;   Total service calls, used as the master clock when no external byte is supplied.
;; phases : (vectorof exact-integer?)
;;   Twenty-one five-bit row phases advanced and periodically perturbed by the wave service.
;; frames : (vectorof exact-integer?)
;;   Current reflection artwork variant for each row.
;; low : (vectorof exact-nonnegative-integer?)
;;   Current low mask byte for each reflection row, shared with shoreline and foam rendering.
;; high : (vectorof exact-nonnegative-integer?)
;;   Current high mask byte for each reflection row, shared with shoreline and foam rendering.
;; counter : exact-integer?
;;   Wrapped byte counter incremented on even master ticks; wrapping triggers phase perturbation.
;; era : exact-integer?
;;   Wrapped count of water-counter overflows, used to vary the reseeding pattern.
;; seed-shift : exact-integer?
;;   High nibble of era, added to the row index when choosing a reseed delta.

; make-water-world : -> water-world?
;   Copies the retail starting phases and clears the wave counters and published masks.
(define (make-water-world)
  (water-world 0 (vector-copy initial-phases)
               (make-vector 21 0)
               (make-vector 21 0)
               (make-vector 21 0)
               0 0 0))

; water-step! : water-world? [(or/c #f exact-nonnegative-integer?)] -> void?
;   Advances row phases on even master ticks and perturbs them whenever the byte counter wraps.
(define (water-step! state [master #f])
  (define tick (add1 (water-world-tick state)))
  (set-water-world-tick! state tick)
  (when (even? (or master tick))
    (define count (bitwise-and #xff (add1 (water-world-counter state))))
    (set-water-world-counter! state count)
    (for ([row (in-range 21)])
      (define phase
        (bitwise-and 31 (+ (vector-ref (water-world-phases state) row)
                           (vector-ref phase-deltas row))))
      (vector-set! (water-world-phases state) row phase)
      (define level (vector-ref phase-levels phase))
      (define variant (vector-ref (vector-ref row-variants row) level))
      (vector-set! (water-world-frames state) row variant)
      (vector-set! (water-world-low state) row (vector-ref low-masks variant))
      (vector-set! (water-world-high state) row (vector-ref high-masks variant)))
    (when (zero? count)
      ;; $191A0 applies slow, row-dependent phase shifts once every 256
      ;; wave updates; the matching table is extracted from $19190.
      (define era (bitwise-and #xff (add1 (water-world-era state))))
      (define shift (arithmetic-shift era -4))
      (set-water-world-era! state era)
      (set-water-world-seed-shift! state shift)
      (for ([row (in-range 21)])
        (define index (bitwise-and #xf (+ (bitwise-and row 3) shift)))
        (define phase (vector-ref (water-world-phases state) row))
        (vector-set! (water-world-phases state) row
                     (bitwise-and #x1f (+ phase (vector-ref reseed-deltas index)))))))
  (void))

; water-reflection-frame : water-world? (integer-in 0 20) -> (integer-in 0 8)
;   Looks up the currently published artwork variant for one reflection row.
(define (water-reflection-frame state row)
  (vector-ref (water-world-frames state) row))

; water-shore-frame : water-world? (integer-in 0 17) -> (integer-in 0 8)
;   $18D9E stores a byte index into concatenated 21+21 mask arrays.
(define (water-shore-frame state point)
  ;; $18D9E stores a byte index into concatenated 21+21 mask arrays.
  ;; Both mask families use the same row's tile selection, but different
  ;; actual masks (baked into the appropriate shoreline atlas cell).
  (define source (vector-ref shore-sources point))
  (vector-ref (water-world-frames state) (if (< source 21) source (- source 21))))

; water-shore-mask : water-world? (integer-in 0 17) -> byte?
;   The additional $18F44 foam writes preserve the moving shoreline's bitplane 1/2 values, so they
;   need to read the same actual mask byte.
(define (water-shore-mask state point)
  ;; The additional $18F44 foam writes preserve the moving shoreline's
  ;; bitplane 1/2 values, so they need to read the same actual mask byte.
  (define source (vector-ref shore-sources point))
  (if (< source 21)
      (vector-ref (water-world-low state) source)
      (vector-ref (water-world-high state) (- source 21))))

; water-shore-position : (integer-in 0 17) -> (values exact-nonnegative-integer?
;     exact-nonnegative-integer?)
;   40 bytes per bitplane, 4 planes = 160 bytes per screen scanline.
(define (water-shore-position point)
  ;; 40 bytes per bitplane, 4 planes = 160 bytes per screen scanline.
  ;; Every location is in bitplane 0, so the remainder encodes x/8.
  (define offset (vector-ref shore-offsets point))
  (values (* 8 (modulo offset 160)) (quotient offset 160)))

(module+ test
  (require rackunit)

  ; first : water-world?
  ;   Water fixture advanced in separate steps to check even-tick gating and counter overflow.
  (define first (make-water-world))

  ; second : water-world?
  ;   Independent fixture advanced 512 times to check reproducibility against first.
  (define second (make-water-world))
  (check-equal? (water-reflection-frame first 0) 0)
  (check-equal? (call-with-values (lambda () (water-shore-position 0)) list)
                '(8 89))
  (check-equal? (call-with-values (lambda () (water-shore-position 17)) list)
                '(304 88))
  (water-step! first)
  (check-equal? (water-world-counter first) 0)
  (water-step! first)
  (check-equal? (water-world-counter first) 1)
  (check-equal? (vector-ref (water-world-phases first) 0) 31)
  (check-true (<= 0 (water-reflection-frame first 0) 8))
  (for ([_ (in-range 510)]) (water-step! first))
  (check-equal? (water-world-counter first) 0)
  (check-equal? (water-world-era first) 1)
  (for ([_ (in-range 512)]) (water-step! second))
  (check-equal? first second)
  (for ([point (in-range 18)])
    (check-true (<= 0 (water-shore-frame first point) 8))))
