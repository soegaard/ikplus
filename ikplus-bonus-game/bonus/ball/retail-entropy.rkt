#lang racket

;;; Ball Bonus / Reference Amiga Entropy

;; Reproduces the $785C/$786A random-byte routine and the separate frame/RAM calculations used by the
;; original ball spawner. This is the reference-image path; ordinary seeded game sessions may use
;; their independent demonstration generator instead.
;;
;; retail-entropy contains a memory byte string based at runtime address $600, a wrapping 16-bit
;; counter, three arithmetic accumulators and selected live-memory snapshot bytes. The routine mixes
;; addressed bytes, accumulator arithmetic and the frame value. Spawn side/height and special-ball
;; height use additional formulas that do not all consume a random draw. A static decompressed image
;; alone cannot reproduce a full playthrough whose live RAM changes.
;;
;; make-retail-entropy normalizes the supplied state. retail-random-byte! advances the original draw
;; state, retail-spawn-choice derives side/height selection, and retail-special-height-index
;; implements the special-height choice without advancing that generator.

(provide (struct-out retail-entropy)
         make-retail-entropy
         retail-random-byte!
         retail-spawn-choice
         retail-special-height-index)

(struct retail-entropy (memory counter word-a word-b word-c
                               byte-18869 byte-1886c byte-1886f byte-8e8)
  #:mutable #:transparent)
;; memory : bytes?
;;   Supplied Amiga memory image whose first byte corresponds to runtime address $600.
;; counter : exact-integer?
;;   Wrapping 16-bit draw counter used to address bytes around the original $785C routine.
;; word-a : exact-integer?
;;   Multiplicative accumulator incremented by $1B1 on every random-byte draw.
;; word-b : exact-integer?
;;   Additive accumulator incremented by $23B on every random-byte draw.
;; word-c : exact-integer?
;;   XOR accumulator incremented by $2B3 on every random-byte draw.
;; byte-18869 : exact-integer?
;;   Snapshot byte XORed with the nibble-rotated frame counter to select spawn side and initial
;;   height.
;; byte-1886c : exact-integer?
;;   Snapshot byte added to the mixed frame value to select spawn side and initial height.
;; byte-1886f : exact-integer?
;;   Snapshot byte added to the frame counter to select one of two special-ball heights.
;; byte-8e8 : exact-integer?
;;   Snapshot byte accepted for compatibility; the current entropy calculations do not read it.

; u8 : exact-integer? -> byte?
;   Wraps an integer to its low eight bits.
(define (u8 n) (bitwise-and n #xff))

; u16 : exact-integer? -> (integer-in 0 #xffff)
;   Wraps an integer to its low 16 bits.
(define (u16 n) (bitwise-and n #xffff))

; signed16 : exact-integer? -> (integer-in -32768 32767)
;   Interprets the low 16 bits as a signed two's-complement value.
(define (signed16 n) (if (>= (u16 n) #x8000) (- (u16 n) #x10000) (u16 n)))

; make-retail-entropy : bytes? [#:counter exact-integer?] [#:word-a exact-integer?] [#:word-b
;     exact-integer?] [#:word-c exact-integer?] [#:byte-18869 exact-integer?] [#:byte-1886c
;     exact-integer?] [#:byte-1886f exact-integer?] [#:byte-8e8 exact-integer?] -> retail-entropy?
;   Creates an original-game random source from a memory image and width-normalized register
;   snapshots.
(define (make-retail-entropy image
                             #:counter [counter 0]
                             #:word-a [word-a 0]
                             #:word-b [word-b 0]
                             #:word-c [word-c 0]
                             #:byte-18869 [byte-18869 0]
                             #:byte-1886c [byte-1886c 0]
                             #:byte-1886f [byte-1886f 0]
                             #:byte-8e8 [byte-8e8 0])
  (unless (bytes? image)
    (raise-argument-error 'make-retail-entropy "bytes?" image))
  ;; Runtime $0600 corresponds to image byte offset 0.
  (retail-entropy image (u16 counter) (u16 word-a)
                  (u16 word-b) (u16 word-c)
                  (u8 byte-18869) (u8 byte-1886c)
                  (u8 byte-1886f) (u8 byte-8e8)))

; read-runtime-byte : retail-entropy? exact-nonnegative-integer? -> byte?
;   Translates an Amiga address to the supplied image, failing if the snapshot does not cover it.
(define (read-runtime-byte e addr)
  (define index (- addr #x600))
  (unless (<= 0 index (sub1 (bytes-length (retail-entropy-memory e))))
    (error 'retail-random-byte!
           "original $785C entropy read outside supplied image: runtime $~x; supp\
ly a live RAM snapshot"
           addr))
  (bytes-ref (retail-entropy-memory e) index))

;; $786A:
;;   ADDQ.W #1,$92E
;;   ADDI.W #$1B1,$7856
;;   ADDI.W #$23B,$7858
;;   ADDI.W #$2B3,$785A
;;   D0.W = $92E, D0.B = [$785C + D0.W]
;;   ADD.B $608,D0
;;   D3.B = [$785C + $64 + (signed)D0.W]
;;   EOR.B D3,D0; SUB.B $92E,D0
;;   MULU.W $7856,D0; ADD.W $7858,D0; EOR.W $785A,D0
;; $785C wrapper then returns D0 & $FF.
;; Note: MOVE.B to D0 preserves its upper byte.  The second address therefore
;; depends on the high counter byte as well as on the newly calculated low byte.

; retail-random-byte! : retail-entropy? exact-nonnegative-integer? -> byte?
;   Advances the original counter and accumulators, mixes two image bytes with the frame counter and
;   returns one random byte.
(define (retail-random-byte! e frame)
  (define counter (u16 (add1 (retail-entropy-counter e))))
  (define wa (u16 (+ (retail-entropy-word-a e) #x1b1)))
  (define wb (u16 (+ (retail-entropy-word-b e) #x23b)))
  (define wc (u16 (+ (retail-entropy-word-c e) #x2b3)))
  (define byte1 (read-runtime-byte e (+ #x785c (signed16 counter))))
  (define low (u8 (+ byte1 frame)))
  (define index2 (bitwise-ior (bitwise-and counter #xff00) low))
  (define byte2
    (read-runtime-byte e (+ #x785c #x64 (signed16 index2))))
  (define mixed (bitwise-ior (bitwise-and counter #xff00)
                             (u8 (- (bitwise-xor low byte2) counter))))
  (set-retail-entropy-counter! e counter)
  (set-retail-entropy-word-a! e wa)
  (set-retail-entropy-word-b! e wb)
  (set-retail-entropy-word-c! e wc)
  (u8 (bitwise-xor (u16 (+ (* mixed wa) wb)) wc)))

;; $BFD0-$BFEA: frame ROR.B #4, xor the byte at $18869,
;; then add the byte at $1886C.  The resulting bit 7 chooses right/left;
;; the bottom three bits select the eight-entry initial-height table.

; retail-spawn-choice : retail-entropy? exact-nonnegative-integer? -> byte?
;   $BFD0-$BFEA: frame ROR.B #4, xor the byte at $18869, then add the byte at $1886C.
(define (retail-spawn-choice e frame)
  (define tick (u8 frame))
  (define rotated (u8 (bitwise-ior (arithmetic-shift tick -4)
                                   (arithmetic-shift (bitwise-and tick #xf) 4))))
  (u8 (+ (bitwise-xor rotated (retail-entropy-byte-18869 e))
         (retail-entropy-byte-1886c e))))

;; $C0EE-$C11C: no PRNG call is made for the special ball's height.

; retail-special-height-index : retail-entropy? exact-nonnegative-integer? -> (integer-in 0 1)
;   $C0EE-$C11C: no PRNG call is made for the special ball's height.
(define (retail-special-height-index e frame)
  (bitwise-and (+ frame (retail-entropy-byte-1886f e)) 1))
