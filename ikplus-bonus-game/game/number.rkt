#lang racket/base

;;; Game / Amiga Integer and Decimal Arithmetic

;; Provides the small numeric operations needed to preserve the original machine's byte arithmetic
;; and decimal score representation in Racket's unbounded integers. Callers choose explicitly between
;; binary wrapping, signed interpretation and packed-BCD arithmetic.
;;
;; u8 keeps the low eight bits. s8 and s16 interpret an already masked byte or word as signed; they
;; do not first wrap an arbitrary integer. flag? tests a bit mask. Packed BCD stores one decimal
;; digit per nibble, so ordinary binary addition would produce incorrect score and time carries.
;;
;; bcd+ adds valid packed-BCD operands with a fresh carry chain and a specified digit limit. bcd-sub1
;; decrements a nonzero two-digit clock byte; callers must handle zero. bcd->integer converts the
;; encoded digits for ordinary numeric comparisons or display outside the original representation.

(provide u8 s8 s16 flag? bcd+ bcd-sub1 bcd->integer)

; u8 : exact-integer? -> byte?
;   Keeps the low byte of an integer.
(define (u8 n) (bitwise-and n #xff))

; s8 : byte? -> (integer-in -128 127)
;   Interprets an already masked byte as signed; does not wrap its input.
(define (s8 n) (if (bitwise-bit-set? n 7) (- n #x100) n))

; s16 : (integer-in 0 65535) -> (integer-in -32768 32767)
;   Interprets an already masked word as signed; projectile arithmetic uses its own masking variant.
(define (s16 n) (if (bitwise-bit-set? n 15) (- n #x10000) n))

; flag? : exact-integer? exact-integer? -> boolean?
;   Reports whether value and mask share any set bit.
(define (flag? value mask) (not (zero? (bitwise-and value mask))))

;; ABCD carry propagates across the selected number of packed decimal digits.
;; The round total and the hundreds-prefix of the session total each start
;; their own chain with X clear.

; bcd+ : exact-nonnegative-integer? exact-nonnegative-integer? exact-nonnegative-integer? ->
;     exact-nonnegative-integer?
;   Adds valid packed-BCD values with a fresh decimal carry chain, retaining only the selected digit
;   count.
(define (bcd+ a b digits)
  (let loop ([a a] [b b] [remaining digits] [carry 0] [shift 0] [out 0])
    (cond [(zero? remaining) out]
          [else
           (define n (+ (bitwise-and a 15) (bitwise-and b 15) carry))
           (loop (arithmetic-shift a -4) (arithmetic-shift b -4)
                 (sub1 remaining) (quotient n 10) (+ shift 4)
                 (bitwise-ior out (arithmetic-shift (remainder n 10) shift)))])))

; bcd-sub1 : (and/c byte? positive?) -> byte?
;   Subtracts one from a nonzero two-digit packed-BCD byte; callers guard the zero case.
(define (bcd-sub1 n)
  (if (zero? (bitwise-and n 15)) (u8 (- n 7)) (sub1 n)))

; bcd->integer : exact-nonnegative-integer? -> exact-nonnegative-integer?
;   Converts valid packed-BCD nibbles to an ordinary integer.
(define (bcd->integer n)
  (if (zero? n) 0
      (+ (bitwise-and n 15) (* 10 (bcd->integer (arithmetic-shift n -4))))))
