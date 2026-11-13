#lang racket/base

;; Retail IK+ water foam/sparkle bytes at $18F44..$1918E.
;; Data-table displacements and byte mask equations are exact. Replacing
;; bitplane zero is reproduced on the CPU as palette-index lookups in a tiny
;; GPU-resident 16x200 color LUT. The unknown retail noise/phase seeds are
;; replaced with a deterministic standalone seed (not a timing claim).

(require json racket/file racket/runtime-path "water-animations.rkt")

(provide make-foam-world
         foam-step!
         foam-current-patches
         foam-pixel-index
         (struct-out foam-world)
         (struct-out foam-patch))

(define-runtime-path tables-path "assets/retail_foam_tables.json")
(define-runtime-path background-indices-path "assets/retail_foam_background_indices.bin")

(define tables (call-with-input-file tables-path read-json))
(define top-offsets (list->vector (hash-ref tables 'offset_table_64_top)))
(define middle-offsets (list->vector (hash-ref tables 'offset_table_32_middle)))
(define bottom-offsets (list->vector (hash-ref tables 'offset_table_64_bottom)))
(define base-indices (file->bytes background-indices-path))
(unless (= (bytes-length base-indices) (* 320 200))
  (error 'foam "invalid original indexed 320x200 backdrop"))

;; The initial signed byte displacements are zero, matching cleared state
;; in $188BE..$188CC. The original $608 noise and seven $18869..$1886F
;; phase seeds are not presently synchronized with the minigame's RNG.
(struct foam-world (tick seed positions render-positions bytes) #:mutable #:transparent)
(struct foam-patch (x y value) #:transparent)
(define phase-seeds '#(17 51 89 131 173 203 227 251))

(define (make-foam-world #:seed [seed #x18F44])
  (foam-world 0 seed (make-vector 8 0) (make-vector 8 0) (make-vector 8 0)))

(define (foam-rand! state)
  (define seed (bitwise-and #x7fffffff
                            (+ (* (foam-world-seed state) 1103515245) 12345)))
  (set-foam-world-seed! state seed)
  (bitwise-and #xff (arithmetic-shift seed -16)))

(define (wave-mask state index)
  (if (< index 21)
      (vector-ref (water-world-low state) index)
      (vector-ref (water-world-high state) (- index 21))))

(define mask-indices
  '#((19 . 41) (17 . 39) (38 . 40) (6 . 32)
     (15 . 16) (16 . 17) (16 . 37) (17 . 40)))

(define (foam-mask-byte water stream)
  (define sites (vector-ref mask-indices stream))
  (define bits (bitwise-xor (wave-mask water (car sites))
                            (wave-mask water (cdr sites))))
  (case stream
    [(1) (bitwise-xor bits #xc3)]
    [(6) (bitwise-and bits #xdf)]
    [else bits]))

(define (rol8 x bits)
  (bitwise-and #xff
               (bitwise-ior (arithmetic-shift x bits)
                            (arithmetic-shift x (- bits 8)))))

(define (new-foam-position state water stream)
  (define n (foam-rand! state))
  (define c (water-world-counter water))
  (define (seed idx) (vector-ref phase-seeds idx))
  (define sample
    (case stream
      [(0 1 2 3) (+ n (seed stream))]
      [(4) (+ (bitwise-xor (rol8 n 3) (seed 5)) (seed 6))]
      [(5) (+ (bitwise-xor (rol8 n 6) (seed 3)) (seed 5))]
      [(6) (+ (- n c) (seed 4))]
      [(7) (+ n c (seed 2))]))
  (define table (cond [(<= stream 3) top-offsets]
                      [(<= stream 5) middle-offsets]
                      [else bottom-offsets]))
  (vector-ref table (bitwise-and (sub1 (vector-length table)) sample)))

(define (foam-step! state water)
  (set-foam-world-tick! state (add1 (foam-world-tick state)))
  (for ([stream (in-range 8)])
    (define value (foam-mask-byte water stream))
    ;; Save the actual byte location BEFORE changing the address on zero.
    (vector-set! (foam-world-render-positions state) stream
                 (vector-ref (foam-world-positions state) stream))
    (vector-set! (foam-world-bytes state) stream value)
    (when (zero? value)
      (vector-set! (foam-world-positions state) stream
                   (new-foam-position state water stream))))
  (void))

(define (byte-patch address value)
  (define x (* 8 (remainder address 160)))
  (define y (quotient address 160))
  (foam-patch x y value))

(define (foam-current-patches state)
  ;; $18F44 writes four bytes at two mirrored locations, then $1906A
  ;; writes two bytes near the right bank and $190FE writes two left-bank
  ;; bytes. The two $70000/$78000 buffers receive identical copies.
  (append
   (for*/list ([stream (in-range 4)] [base (in-list '(#x32ba #x3ded))])
     (define off (vector-ref (foam-world-render-positions state) stream))
     (byte-patch (+ base (* (if (= base #x3ded) -1 1) off))
                 (vector-ref (foam-world-bytes state) stream)))
   (for/list ([stream (in-range 4 6)])
     (byte-patch (+ #x30d6 (vector-ref (foam-world-render-positions state) stream))
                 (vector-ref (foam-world-bytes state) stream)))
   (for/list ([stream (in-range 6 8)])
     (byte-patch (+ #x30c0 (vector-ref (foam-world-render-positions state) stream))
                 (vector-ref (foam-world-bytes state) stream)))))

(define shore-sites
  ;; The shore renderer changes planes 1 and 2 before $18F44 changes plane
  ;; zero. Preserve those masks if a foam byte overlaps an 8-pixel shore cell.
  (let ([map (make-vector (* 320 200) #f)])
    (for ([point (in-range 18)])
      (define-values (x y) (water-shore-position point))
      (for ([dx (in-range 8)])
        (vector-set! map (+ (* 320 y) x dx) (cons point dx))))
    map))

(define (foam-pixel-index water x y bit)
  (define address (+ (* 320 y) x))
  (define backdrop (bytes-ref base-indices address))
  (define shore (vector-ref shore-sites address))
  (define before-foam
    (if shore
        (let* ([mask (water-shore-mask water (car shore))]
               [masked? (not (zero? (bitwise-and mask
                                                 (arithmetic-shift #x80 (- (cdr shore))))))])
          (bitwise-ior (bitwise-and backdrop #x9) (if masked? 6 0)))
        backdrop))
  (bitwise-ior (bitwise-and before-foam #xe) bit))

(module+ test
  (require rackunit)
  (define wave (make-water-world))
  (define a (make-foam-world #:seed 17))
  (define b (make-foam-world #:seed 17))
  (for ([_ (in-range 600)])
    (water-step! wave)
    (foam-step! a wave)
    (foam-step! b wave))
  (check-equal? a b)
  (check-equal? (length (foam-current-patches a)) 12)
  (for ([p (in-list (foam-current-patches a))])
    (check-true (<= 0 (foam-patch-x p) 312))
    (check-true (<= 0 (foam-patch-y p) 199))
    (check-true (<= 0 (foam-patch-value p) 255))
    (for ([dx (in-range 8)])
      (check-true (<= 0 (foam-pixel-index wave (+ (foam-patch-x p) dx)
                                            (foam-patch-y p) 1) 15)))))
