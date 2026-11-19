#lang racket/base

;;; Scenery / Foam
;; Foam byte updates and prepared indexed background data.

;; Retail IK+ water foam/sparkle bytes at $18F44..$1918E.
;; Data-table displacements and byte mask equations are exact. Replacing
;; bitplane zero is reproduced on the CPU as palette-index lookups in a tiny
;; GPU-resident 16x200 color LUT. Offset selection uses the supplied master
;; byte and live water phases; standalone captures use the local call count
;; as the master byte.

(require racket/file racket/runtime-path racket/vector "water.rkt")

(provide make-foam-world
         foam-step!
         foam-current-patches
         foam-pixel-index
         (struct-out foam-world)
         (struct-out foam-patch))

;;; Retail Lookup Tables
;; These immutable vectors preserve all 64/32/64 words from the retail foam tables,
;; including repeated values and their original order. Each word is a nonnegative
;; byte displacement within the framebuffer, not a pixel coordinate or an (x,y) pair.
;;
;; A screen row has four 40-byte bitplanes, so +160 advances one row and +1 advances
;; eight pixels within a plane. After adding/subtracting a displacement at its anchor,
;; y = address quotient 160 and x = 8*(address remainder 160). All resulting addresses
;; lie in plane 0. For example, top offset 320 moves two rows down at $32BA and two
;; rows up at the mirrored anchor $3DED.
;;
;; A zero foam mask triggers reselection. new-foam-position combines the master byte
;; and water state, then keeps its low six bits (top/bottom) or five bits (middle)
;; as the vector index. The selected displacement is used starting with the next call.
;; Table addresses below refer to the retail image loaded at $600 (SHA-1
;; 87e53039e2330e6fc626e9938555745be88e71e6); painting anchors are framebuffer-relative.
;; The offline extraction reference is assets/retail_foam_tables.json;
;; the game does not load that file.

;; Each stream paints both anchors, giving eight patches from four selected offsets.

; top-offsets : (vectorof exact-nonnegative-integer?)
;   Sixty-four words at $18E04 for streams 0..3, added at $32BA and subtracted at $3DED.
(define top-offsets
  '#(0 1 320 321 480 481 800 801
     960 961 1120 1121 1280 1281 1440 1441
     1600 1601 1760 1761 1920 1921 2080 2081
     2240 2241 322 323 482 483 802 803
     1122 1123 1442 1443 1762 1763 1922 1923
     2082 2083 2242 2243 2402 2403 2562 2563
     2882 2883 644 645 804 805 964 965
     1124 1125 1284 1285 1444 1445 1444 1125))

; middle-offsets : (vectorof exact-nonnegative-integer?)
;   Thirty-two words at $18E84 for streams 4..5, added at the right-bank anchor $30D6.
(define middle-offsets
  '#(2566 2567 2886 2887 3046 3047 3366 3367
     1610 1611 1770 1771 1930 1931 2090 2091
     1930 1931 1932 1933 2092 2093 2252 2253
     2412 2413 1776 1777 1936 1937 1776 1777))

; bottom-offsets : (vectorof exact-nonnegative-integer?)
;   Sixty-four words at $18EC4 for streams 6..7, added at the left-bank anchor $30C0.
(define bottom-offsets
  '#(2080 2081 2080 2081 1922 1923 2242 2243
     2562 2563 2882 2883 3202 3203 3522 3523
     2402 2403 3362 3363 1764 1765 2084 2085
     2404 2405 2724 2725 3044 3045 3364 3365
     1286 1287 1446 1447 1606 1607 1766 1767
     1766 1767 1926 1927 2246 2247 2566 2567
     2726 2727 2886 2887 3046 3047 3206 3207
     1928 1929 2088 2089 2248 2249 2408 2409))

;;; Indexed Backdrop

; background-indices-path : path?
;   Anchors the background indices path to this module, independent of the process working
;   directory.
(define-runtime-path background-indices-path "../assets/retail_foam_background_indices.bin")

; base-indices : bytes?
;   Holds base indices for the operations in this module.
(define base-indices (file->bytes background-indices-path))
(unless (= (bytes-length base-indices) (* 320 200))
  (error 'foam "invalid original indexed 320x200 backdrop"))

;; Foam uses the supplied master byte and live water phases. The last two
;; initial displacement words are 32, as written by InitializeWaterTables.
(struct foam-world (tick seed positions render-positions bytes) #:mutable #:transparent)
;; tick : exact-integer?
;;   Tick in this model’s service ticks.
;; seed : exact-integer?
;;   Seed retained by the foam world record.
;; positions : (vectorof exact-integer?)
;;   Positions retained by the foam world record.
;; render-positions : (vectorof exact-integer?)
;;   Render positions retained by the foam world record.
;; bytes : (vectorof exact-nonnegative-integer?)
;;   Bytes retained by the foam world record.
(struct foam-patch (x y value) #:transparent)
;; x : exact-integer?
;;   X in the coordinate system of this record’s producer.
;; y : exact-integer?
;;   Y in the coordinate system of this record’s producer.
;; value : exact-integer?
;;   Value retained by the foam patch record.

; make-foam-world : [#:seed exact-integer?] -> foam-world?
;   Foam uses the supplied master byte and live water phases.
(define (make-foam-world #:seed [seed #x18F44])
  (define positions (make-vector 8 0))
  (vector-set! positions 6 32)
  (vector-set! positions 7 32)
  (foam-world 0 seed positions (vector-copy positions) (make-vector 8 0)))

; wave-mask : any/c any/c -> any/c
;   Returns wave mask for the supplied state or lookup arguments.
(define (wave-mask state index)
  (if (< index 21)
      (vector-ref (water-world-low state) index)
      (vector-ref (water-world-high state) (- index 21))))

;; Each pair selects from low rows 0..20 followed by high rows 0..20 at indices 21..41.
;; The resulting byte replaces plane 0, with bit 7 at the patch's leftmost pixel.

; mask-indices : (vectorof (cons/c (integer-in 0 41) (integer-in 0 41)))
;   Pairs of wave-byte indices XORed to form streams 0..7 in $18F44..$1918E.
(define mask-indices
  '#((19 . 41) (17 . 39) (38 . 40) (6 . 32)
               (15 . 16) (16 . 17) (16 . 37) (17 . 40)))

; foam-mask-byte : any/c any/c -> any/c
;   Returns foam mask byte for the supplied state or lookup arguments.
(define (foam-mask-byte water stream)
  (define sites (vector-ref mask-indices stream))
  (define bits (bitwise-xor (wave-mask water (car sites))
                            (wave-mask water (cdr sites))))
  (case stream
    [(1) (bitwise-xor bits #xc3)]
    [(6) (bitwise-and bits #xdf)]
    [else bits]))

; rol8 : any/c any/c -> exact-integer?
;   Returns rol8 for the supplied state or lookup arguments.
(define (rol8 x bits)
  (bitwise-and #xff
               (bitwise-ior (arithmetic-shift x bits)
                            (arithmetic-shift x (- bits 8)))))

; new-foam-position : any/c any/c any/c any/c -> any/c
;   Returns new foam position for the supplied state or lookup arguments.
(define (new-foam-position state water stream master)
  (define n (bitwise-and master #xff))
  (define c (water-world-counter water))
  (define (phase idx) (vector-ref (water-world-phases water) idx))
  (define sample
    (case stream
      [(0 1 2 3) (+ n (phase stream))]
      [(4) (+ (bitwise-xor (rol8 n 3) (phase 5)) (phase 6))]
      [(5) (+ (bitwise-xor (rol8 n 6) (phase 3)) (phase 5))]
      [(6) (+ (- n c) (phase 4))]
      [(7) (+ n c (phase 2))]))
  (define table (cond [(<= stream 3) top-offsets]
                      [(<= stream 5) middle-offsets]
                      [else bottom-offsets]))
  (vector-ref table (bitwise-and (sub1 (vector-length table)) sample)))

; foam-step! : any/c any/c [any/c] -> void?
;   Applies foam step to the supplied mutable state.
(define (foam-step! state water [master #f])
  (set-foam-world-tick! state (add1 (foam-world-tick state)))
  (define supplied-master (or master (bitwise-and (foam-world-tick state) #xff)))
  (for ([stream (in-range 8)])
    (define value (foam-mask-byte water stream))
    ;; Save the actual byte location BEFORE changing the address on zero.
    (vector-set! (foam-world-render-positions state) stream
                 (vector-ref (foam-world-positions state) stream))
    (vector-set! (foam-world-bytes state) stream value)
    (when (zero? value)
      (vector-set! (foam-world-positions state) stream
                   (new-foam-position state water stream supplied-master))))
  (void))

; byte-patch : any/c any/c -> foam-patch?
;   Returns byte patch for the supplied state or lookup arguments.
(define (byte-patch address value)
  (define x (* 8 (remainder address 160)))
  (define y (quotient address 160))
  (foam-patch x y value))

; foam-current-patches : any/c -> list?
;   $18F44 writes four bytes at two mirrored locations, then $1906A writes two bytes near the right
;   bank and $190FE writes two left-bank bytes.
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

; shore-sites : any/c
;   Holds shore sites for the operations in this module.
(define shore-sites
  ;; The shore renderer changes planes 1 and 2 before $18F44 changes plane
  ;; zero. Preserve those masks if a foam byte overlaps an 8-pixel shore cell.
  (let ([map (make-vector (* 320 200) #f)])
    (for ([point (in-range 18)])
      (define-values (x y) (water-shore-position point))
      (for ([dx (in-range 8)])
        (vector-set! map (+ (* 320 y) x dx) (cons point dx))))
    map))

; foam-pixel-index : any/c any/c any/c any/c -> exact-integer?
;   Returns foam pixel index for the supplied state or lookup arguments.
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

  ; wave : any/c
  ;   Holds wave for the operations in this module.
  (define wave (make-water-world))

  ; a : any/c
  ;   Holds a for the operations in this module.
  (define a (make-foam-world #:seed 17))

  ; b : any/c
  ;   Holds b for the operations in this module.
  (define b (make-foam-world #:seed 17))
  (check-equal? (vector->list (foam-world-positions a)) '(0 0 0 0 0 0 32 32))

  ; original-seed : any/c
  ;   Holds original seed for the operations in this module.
  (define original-seed (foam-world-seed a))
  (for ([_ (in-range 600)])
    (water-step! wave)
    (foam-step! a wave)
    (foam-step! b wave))
  (check-equal? a b)
  (check-equal? (foam-world-seed a) original-seed "foam consumes no random samples")
  (check-equal? (length (foam-current-patches a)) 12)
  (for ([p (in-list (foam-current-patches a))])
    (check-true (<= 0 (foam-patch-x p) 312))
    (check-true (<= 0 (foam-patch-y p) 199))
    (check-true (<= 0 (foam-patch-value p) 255))
    (for ([dx (in-range 8)])
      (check-true (<= 0 (foam-pixel-index wave (+ (foam-patch-x p) dx)
                                          (foam-patch-y p) 1) 15)))))
