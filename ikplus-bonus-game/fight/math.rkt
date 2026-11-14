#lang racket/base

(provide u8 s8 s16 flag? bcd+ bcd-sub1 bcd->integer)

(define (u8 n) (bitwise-and n #xff))
(define (s8 n) (if (bitwise-bit-set? n 7) (- n #x100) n))
(define (s16 n) (if (bitwise-bit-set? n 15) (- n #x10000) n))
(define (flag? value mask) (not (zero? (bitwise-and value mask))))

;; ABCD carry propagates across the selected number of packed decimal digits.
;; The round total and the hundreds-prefix of the session total each start
;; their own chain with X clear.
(define (bcd+ a b digits)
  (let loop ([a a] [b b] [remaining digits] [carry 0] [shift 0] [out 0])
    (cond [(zero? remaining) out]
          [else
           (define n (+ (bitwise-and a 15) (bitwise-and b 15) carry))
           (loop (arithmetic-shift a -4) (arithmetic-shift b -4)
                 (sub1 remaining) (quotient n 10) (+ shift 4)
                 (bitwise-ior out (arithmetic-shift (remainder n 10) shift)))])))

(define (bcd-sub1 n)
  (if (zero? (bitwise-and n 15)) (u8 (- n 7)) (sub1 n)))

(define (bcd->integer n)
  (if (zero? n) 0
      (+ (bitwise-and n 15) (* 10 (bcd->integer (arithmetic-shift n -4))))))
