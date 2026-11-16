#lang racket/base

;; IK+ retail Amiga's continually animated sea, reconstructed from
;; $18A1E, $18C7E, $18CE2 and $18DC2.  Fixed 50 Hz simulation; the phase
;; table advances on every second tick, like the original $18C54 branch.
;; Rendering is a sequence of 21 sun-row and 18 shoreline atlas copies.

(require json racket/runtime-path racket/vector)

(provide make-water-world
         water-step!
         water-reflection-frame
         water-shore-frame
         water-shore-position
         water-shore-mask
         water-sun-x
         water-sun-y
         (struct-out water-world))

(define-runtime-path water-tables-path "assets/retail_water_tables.json")

(define tables
  (call-with-input-file water-tables-path read-json))

(define (table-vector key)
  (list->vector (hash-ref tables key)))

(define initial-phases (table-vector 'initial_phases))
(define phase-deltas (table-vector 'phase_delta))
(define phase-levels (table-vector 'phase_level))
(define low-masks (table-vector 'mask_low))
(define high-masks (table-vector 'mask_high))
(define row-variants
  (list->vector (map list->vector (hash-ref tables 'row_variants))))
(define shore-offsets (table-vector 'shore_offsets))
(define shore-sources (table-vector 'shore_mask_sources))
(define reseed-deltas (table-vector 'reseed_deltas))
(define water-sun-x 128)
(define water-sun-y 78)

;; counter: original $1884E, era: $1884F, seed-shift: $1884D.
(struct water-world (tick phases frames low high counter era seed-shift)
  #:mutable #:transparent)

(define (make-water-world)
  (water-world 0 (vector-copy initial-phases)
               (make-vector 21 0)
               (make-vector 21 0)
               (make-vector 21 0)
               0 0 0))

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

(define (water-reflection-frame state row)
  (vector-ref (water-world-frames state) row))

(define (water-shore-frame state point)
  ;; $18D9E stores a byte index into concatenated 21+21 mask arrays.
  ;; Both mask families use the same row's tile selection, but different
  ;; actual masks (baked into the appropriate shoreline atlas cell).
  (define source (vector-ref shore-sources point))
  (vector-ref (water-world-frames state) (if (< source 21) source (- source 21))))

(define (water-shore-mask state point)
  ;; The additional $18F44 foam writes preserve the moving shoreline's
  ;; bitplane 1/2 values, so they need to read the same actual mask byte.
  (define source (vector-ref shore-sources point))
  (if (< source 21)
      (vector-ref (water-world-low state) source)
      (vector-ref (water-world-high state) (- source 21))))

(define (water-shore-position point)
  ;; 40 bytes per bitplane, 4 planes = 160 bytes per screen scanline.
  ;; Every location is in bitplane 0, so the remainder encodes x/8.
  (define offset (vector-ref shore-offsets point))
  (values (* 8 (modulo offset 160)) (quotient offset 160)))

(module+ test
  (require rackunit)
  (define first (make-water-world))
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
