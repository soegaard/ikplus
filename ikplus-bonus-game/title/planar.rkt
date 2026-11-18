#lang racket/base

;;; Title / Planar
;; Original title planar bitmap storage and drawing primitives.

(provide raster-width raster-height raster-bytes plane-row-bytes screen-row-bytes
         u8 u16 s8 s16 be16 be32 be16-set! planar-offset reverse-byte reverse-word
         planar-rect-copy! planar-rect-fill! planar-promote! write-planar-rgba!)

; raster-width : exact-integer?
;   Defines raster width in the representation used by this module.
(define raster-width 320)

; raster-height : exact-integer?
;   Defines raster height in the representation used by this module.
(define raster-height 200)

; plane-row-bytes : exact-integer?
;   Defines plane row bytes in the representation used by this module.
(define plane-row-bytes 40)

; screen-row-bytes : exact-integer?
;   Defines screen row bytes in the representation used by this module.
(define screen-row-bytes 160)

; raster-bytes : number?
;   Holds raster bytes for the operations in this module.
(define raster-bytes (* screen-row-bytes raster-height))

; u8 : any/c -> exact-integer?
;   Returns u8 for the supplied state or lookup arguments.
(define (u8 n) (bitwise-and n #xff))

; u16 : any/c -> exact-integer?
;   Returns u16 for the supplied state or lookup arguments.
(define (u16 n) (bitwise-and n #xffff))

; s8 : any/c -> number?
;   Returns s8 for the supplied state or lookup arguments.
(define (s8 n) (- (bitwise-xor (u8 n) #x80) #x80))

; s16 : any/c -> number?
;   Returns s16 for the supplied state or lookup arguments.
(define (s16 n) (- (bitwise-xor (u16 n) #x8000) #x8000))

; be16 : any/c any/c -> exact-integer?
;   Returns be16 for the supplied state or lookup arguments.
(define (be16 data i)
  (bitwise-ior (arithmetic-shift (bytes-ref data i) 8) (bytes-ref data (add1 i))))

; be32 : any/c any/c -> exact-integer?
;   Returns be32 for the supplied state or lookup arguments.
(define (be32 data i)
  (bitwise-ior (arithmetic-shift (be16 data i) 16) (be16 data (+ i 2))))

; be16-set! : any/c any/c any/c -> any/c
;   Replaces this component’s be16 with the supplied value.
(define (be16-set! data i n)
  (bytes-set! data i (u8 (arithmetic-shift n -8)))
  (bytes-set! data (add1 i) (u8 n)))

; planar-offset : any/c any/c any/c -> number?
;   Returns planar offset for the supplied state or lookup arguments.
(define (planar-offset y plane x-byte)
  (+ (* y screen-row-bytes) (* plane plane-row-bytes) x-byte))

; reversed-bytes : any/c
;   Holds reversed bytes for the operations in this module.
(define reversed-bytes
  (list->bytes
   (for/list ([byte (in-range 256)])
     (for/fold ([result 0]) ([bit (in-range 8)])
       (+ (* result 2) (if (bitwise-bit-set? byte bit) 1 0))))))

; reverse-byte : any/c -> byte?
;   Returns reverse byte for the supplied state or lookup arguments.
(define (reverse-byte n) (bytes-ref reversed-bytes n))

; reverse-word : any/c -> exact-integer?
;   Returns reverse word for the supplied state or lookup arguments.
(define (reverse-word n)
  (bitwise-ior (arithmetic-shift (reverse-byte (u8 n)) 8)
               (reverse-byte (arithmetic-shift n -8))))

; planar-rect-copy! : any/c any/c any/c any/c any/c any/c any/c any/c [#:masked? boolean?] -> void?
;   Applies planar rect copy to the supplied mutable state.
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

; planar-rect-fill! : any/c any/c any/c any/c any/c [list?] -> void?
;   Applies planar rect fill to the supplied mutable state.
(define (planar-rect-fill! dst x y rows pattern [planes '(0 1 2 3)])
  (for* ([row (in-range y (+ y rows))] [plane (in-list planes)])
    (bytes-copy! dst (planar-offset row plane x) pattern)))

; planar-promote! : any/c any/c any/c any/c any/c -> void?
;   Applies planar promote to the supplied mutable state.
(define (planar-promote! dst x y width height)
  (for* ([row (in-range y (+ y height))] [column (in-range x (+ x width))])
    (define i (planar-offset row 0 column))
    (bytes-set! dst (+ i 120)
                (bitwise-ior (bytes-ref dst i) (bytes-ref dst (+ i 40))
                             (bytes-ref dst (+ i 80)) (bytes-ref dst (+ i 120))))))

;; Each byte contributes one bit to each of eight packed palette nibbles.

; expanded-bytes : vector?
;   Holds expanded bytes for the operations in this module.
(define expanded-bytes
  (for/vector ([byte (in-range 256)])
    (for/fold ([packed 0]) ([i (in-range 8)])
      (if (bitwise-bit-set? byte i)
          (bitwise-ior packed (arithmetic-shift 1 (* i 4)))
          packed))))

; write-planar-rgba! : any/c any/c any/c [any/c] -> void?
;   Writes planar rgba in the supplied mutable state.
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
