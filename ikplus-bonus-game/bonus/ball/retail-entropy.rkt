#lang racket

;;; Bonus / Ball / Retail Entropy
;; Reference RAM-based entropy and original ball-spawn choices.

;; Original 68000 $785C/$786A random-byte routine and the *other*,
;; frame-and-RAM-driven decisions made by the retail ball spawner.
;;
;; The generator reads bytes of the live game's address space.  Use the
;; decompressed retail image as a baseline and update live bytes as needed;
;; initial image bytes alone cannot reproduce a whole recorded playthrough.

(provide (struct-out retail-entropy)
         make-retail-entropy
         retail-random-byte!
         retail-spawn-choice
         retail-special-height-index)

(struct retail-entropy (memory counter word-a word-b word-c
                               byte-18869 byte-1886c byte-1886f byte-8e8)
  #:mutable #:transparent)
;; memory : bytes?
;;   Memory retained by the retail entropy record.
;; counter : exact-integer?
;;   Counter retained by the retail entropy record.
;; word-a : exact-integer?
;;   Word a retained by the retail entropy record.
;; word-b : exact-integer?
;;   Word b retained by the retail entropy record.
;; word-c : exact-integer?
;;   Word c retained by the retail entropy record.
;; byte-18869 : exact-integer?
;;   Byte 18869 retained by the retail entropy record.
;; byte-1886c : exact-integer?
;;   Byte 1886c retained by the retail entropy record.
;; byte-1886f : exact-integer?
;;   Byte 1886f retained by the retail entropy record.
;; byte-8e8 : exact-integer?
;;   Byte 8e8 retained by the retail entropy record.

; u8 : any/c -> exact-integer?
;   Returns u8 for the supplied state or lookup arguments.
(define (u8 n) (bitwise-and n #xff))

; u16 : any/c -> exact-integer?
;   Returns u16 for the supplied state or lookup arguments.
(define (u16 n) (bitwise-and n #xffff))

; signed16 : any/c -> any/c
;   Returns signed16 for the supplied state or lookup arguments.
(define (signed16 n) (if (>= (u16 n) #x8000) (- (u16 n) #x10000) (u16 n)))

; make-retail-entropy : any/c [#:counter exact-integer?] [#:word-a exact-integer?] [#:word-b
;     exact-integer?] [#:word-c exact-integer?] [#:byte-18869 exact-integer?] [#:byte-1886c
;     exact-integer?] [#:byte-1886f exact-integer?] [#:byte-8e8 exact-integer?] -> retail-entropy?
;   Creates retail entropy for the supplied arguments.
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

; read-runtime-byte : any/c any/c -> byte?
;   Reads runtime byte for the supplied arguments.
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

; retail-random-byte! : any/c any/c -> any/c
;   Applies retail random byte to the supplied mutable state.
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

; retail-spawn-choice : any/c any/c -> any/c
;   $BFD0-$BFEA: frame ROR.B #4, xor the byte at $18869, then add the byte at $1886C.
(define (retail-spawn-choice e frame)
  (define tick (u8 frame))
  (define rotated (u8 (bitwise-ior (arithmetic-shift tick -4)
                                   (arithmetic-shift (bitwise-and tick #xf) 4))))
  (u8 (+ (bitwise-xor rotated (retail-entropy-byte-18869 e))
         (retail-entropy-byte-1886c e))))

;; $C0EE-$C11C: no PRNG call is made for the special ball's height.

; retail-special-height-index : any/c any/c -> exact-integer?
;   $C0EE-$C11C: no PRNG call is made for the special ball's height.
(define (retail-special-height-index e frame)
  (bitwise-and (+ frame (retail-entropy-byte-1886f e)) 1))
