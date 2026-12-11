#lang racket/base

;;; Title / Bitplane Storage and Pixel Conversion

;; Provides byte-level operations for the Amiga-style title screen. Four one-bit planes are
;; interleaved within each 320-pixel row: forty bytes per plane, 160 bytes per screen row and 200
;; rows total. Bits at corresponding positions form a four-bit palette index.
;;
;; Big-endian word access and explicit byte/word wrapping preserve original address arithmetic.
;; Precomputed bit-reversal tables support mirrored masks. RGBA conversion expands each source byte
;; into separate palette-index nibbles and combines the four planes, with an optional row callback
;; for copper-derived colors.
;;
;; planar-offset locates data. planar-rect-copy!/fill! operate on byte-aligned rectangles, and
;; planar-promote! moves occupied pixels into the upper palette half. write-planar-rgba! writes
;; caller-owned output bytes. Exported dimensions and numeric/bit helpers keep panel, puzzle,
;; particle and replica code consistent.

(provide raster-width raster-height raster-bytes plane-row-bytes screen-row-bytes
         u8 u16 s8 s16 be16 be32 be16-set! planar-offset reverse-byte reverse-word
         planar-rect-copy! planar-rect-fill! planar-promote! write-planar-rgba!)

; raster-width : exact-integer?
;   Native title screen width in pixels.
(define raster-width 320)

; raster-height : exact-integer?
;   Native title screen height in pixels before extra application credit rows.
(define raster-height 200)

; plane-row-bytes : exact-integer?
;   Bytes needed for one 320-pixel row in a single bitplane.
(define plane-row-bytes 40)

; screen-row-bytes : exact-integer?
;   Bytes for all four bitplanes of one screen row, stored consecutively.
(define screen-row-bytes 160)

; raster-bytes : exact-positive-integer?
;   Total bytes in the row-interleaved four-plane title screen.
(define raster-bytes (* screen-row-bytes raster-height))

; u8 : exact-integer? -> byte?
;   Wraps an integer to its low eight bits.
(define (u8 n) (bitwise-and n #xff))

; u16 : exact-integer? -> (integer-in 0 #xffff)
;   Wraps an integer to its low sixteen bits.
(define (u16 n) (bitwise-and n #xffff))

; s8 : exact-integer? -> (integer-in -128 127)
;   Interprets the low eight bits as a signed two's-complement integer.
(define (s8 n) (- (bitwise-xor (u8 n) #x80) #x80))

; s16 : exact-integer? -> (integer-in -32768 32767)
;   Interprets the low sixteen bits as a signed two's-complement integer.
(define (s16 n) (- (bitwise-xor (u16 n) #x8000) #x8000))

; be16 : bytes? exact-nonnegative-integer? -> (integer-in 0 #xffff)
;   Reads an unsigned big-endian sixteen-bit word from a byte offset.
(define (be16 data i)
  (bitwise-ior (arithmetic-shift (bytes-ref data i) 8) (bytes-ref data (add1 i))))

; be32 : bytes? exact-nonnegative-integer? -> (integer-in 0 #xffffffff)
;   Reads an unsigned big-endian thirty-two-bit value from a byte offset.
(define (be32 data i)
  (bitwise-ior (arithmetic-shift (be16 data i) 16) (be16 data (+ i 2))))

; be16-set! : bytes? exact-nonnegative-integer? exact-integer? -> void?
;   Writes the low 16 bits of an integer as two big-endian bytes at the specified offset.
(define (be16-set! data i n)
  (bytes-set! data i (u8 (arithmetic-shift n -8)))
  (bytes-set! data (add1 i) (u8 n)))

; planar-offset : exact-nonnegative-integer? (integer-in 0 3) exact-nonnegative-integer? ->
;     exact-nonnegative-integer?
;   Computes a byte address from screen row, bitplane index and horizontal byte column.
(define (planar-offset y plane x-byte)
  (+ (* y screen-row-bytes) (* plane plane-row-bytes) x-byte))

; reversed-bytes : bytes?
;   Lookup table mapping each byte to the same eight bits in reverse order.
(define reversed-bytes
  (list->bytes
   (for/list ([byte (in-range 256)])
     (for/fold ([result 0]) ([bit (in-range 8)])
       (+ (* result 2) (if (bitwise-bit-set? byte bit) 1 0))))))

; reverse-byte : byte? -> byte?
;   Reverses the order of the eight bits in a byte.
(define (reverse-byte n) (bytes-ref reversed-bytes n))

; reverse-word : (integer-in 0 #xffff) -> (integer-in 0 #xffff)
;   Reverses all sixteen bits of a word for horizontal mask reflection.
(define (reverse-word n)
  (bitwise-ior (arithmetic-shift (reverse-byte (u8 n)) 8)
               (reverse-byte (arithmetic-shift n -8))))

; planar-rect-copy! : bytes? exact-nonnegative-integer? exact-nonnegative-integer? bytes?
;     exact-nonnegative-integer? exact-nonnegative-integer? exact-nonnegative-integer?
;     exact-nonnegative-integer? [#:masked? boolean?] -> void?
;   Copies a byte-aligned rectangle across four bitplanes, optionally preserving destination pixels
;   where all source planes are zero.
(define (planar-rect-copy! dst dx dy src sx sy width height #:masked? [masked? #f])
  (cond
    [masked?
     (for* ([y (in-range height)] [x (in-range width)])
       (define si (planar-offset (+ sy y) 0 (+ sx x)))
       (define di (planar-offset (+ dy y) 0 (+ dx x)))
       (define p0 (bytes-ref src si))
       (define p1 (bytes-ref src (+ si 40)))
       (define p2 (bytes-ref src (+ si 80)))
       (define p3 (bytes-ref src (+ si 120)))
       (define keep (bitwise-xor #xff (bitwise-ior p0 p1 p2 p3)))
       (for ([plane (in-range 4)])
         (define at (+ di (* plane 40)))
         (bytes-set! dst at
                     (bitwise-ior (bitwise-and keep (bytes-ref dst at))
                                  (bytes-ref src (+ si (* plane 40)))))))]
    [else
     (for* ([y (in-range height)] [plane (in-range 4)])
       (define from (planar-offset (+ sy y) plane sx))
       (bytes-copy! dst (planar-offset (+ dy y) plane dx) src from (+ from width)))]))

; planar-rect-fill! : bytes? exact-nonnegative-integer? exact-nonnegative-integer?
;     exact-nonnegative-integer? bytes? [(listof (integer-in 0 3))] -> void?
;   Writes the supplied byte pattern on each requested row and plane of a rectangular area.
(define (planar-rect-fill! dst x y rows pattern [planes '(0 1 2 3)])
  (for* ([row (in-range y (+ y rows))] [plane (in-list planes)])
    (bytes-copy! dst (planar-offset row plane x) pattern)))

; planar-promote! : bytes? exact-nonnegative-integer? exact-nonnegative-integer?
;     exact-nonnegative-integer? exact-nonnegative-integer? -> void?
;   Sets bitplane 3 wherever any plane is set, moving nonzero pixels into the upper palette half.
(define (planar-promote! dst x y width height)
  (for* ([row (in-range y (+ y height))] [column (in-range x (+ x width))])
    (define i (planar-offset row 0 column))
    (bytes-set! dst (+ i 120)
                (bitwise-ior (bytes-ref dst i) (bytes-ref dst (+ i 40))
                             (bytes-ref dst (+ i 80)) (bytes-ref dst (+ i 120))))))

;; Each byte contributes one bit to each of eight packed palette nibbles.

; expanded-bytes : (vectorof (integer-in 0 #xffffffff))
;   Lookup table spreading eight mask bits into separate four-bit palette-index positions.
(define expanded-bytes
  (for/vector ([byte (in-range 256)])
    (for/fold ([packed 0]) ([i (in-range 8)])
      (if (bitwise-bit-set? byte i)
          (bitwise-ior packed (arithmetic-shift 1 (* i 4)))
          packed))))

; write-planar-rgba! : bytes? bytes? bytes? [(-> (integer-in 0 199) any/c)] -> void?
;   Expands four interleaved bitplanes into RGBA pixels, allowing a callback to change the palette
;   before each row.
(define (write-planar-rgba! dst screen colors [begin-row! void])
  (unless (= (bytes-length dst) (* raster-width raster-height 4))
    (raise-argument-error 'write-planar-rgba! "256000-byte RGBA buffer" dst))
  (for ([y (in-range raster-height)])
    (begin-row! y)
    (define row (* y screen-row-bytes))
    (define target (* y raster-width 4))
    (for ([i (in-range row (+ row 40))]
          [out (in-range target (+ target (* raster-width 4)) 32)])
      (define packed
        (bitwise-ior (vector-ref expanded-bytes (bytes-ref screen i))
                     (arithmetic-shift (vector-ref expanded-bytes (bytes-ref screen (+ i 40))) 1)
                     (arithmetic-shift (vector-ref expanded-bytes (bytes-ref screen (+ i 80))) 2)
                     (arithmetic-shift (vector-ref expanded-bytes (bytes-ref screen (+ i 120))) 3)))
      (for ([shift (in-range 28 -1 -4)] [dest (in-range out (+ out 32) 4)])
        (define at (* 4 (bitwise-and #xf (arithmetic-shift packed (- shift)))))
        (bytes-copy! dst dest colors at (+ at 4))))))
