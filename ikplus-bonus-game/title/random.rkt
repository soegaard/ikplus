#lang racket/base

(provide make-title-random random-reset! random-word! random-byte! random-state)

(struct title-random (seed [value #:mutable] supply) #:transparent)

(define (make-title-random seed [supply #f])
  (unless (and (exact-nonnegative-integer? seed) (<= seed #xffffffff))
    (raise-argument-error 'make-title-random "unsigned 32-bit seed" seed))
  (title-random seed seed supply))

(define (random-reset! rng) (set-title-random-value! rng (title-random-seed rng)))
(define (random-state rng) (title-random-value rng))

;; The original reads live Amiga memory. Keep its draw order with a reproducible
;; private stream, or feed in reference words at the same boundary.
(define (random-word! rng)
  (cond
    [(title-random-supply rng)
     => (lambda (draw)
          (define word (draw))
          (unless (and (exact-nonnegative-integer? word) (<= word #xffff))
            (error 'random-word! "expected a 16-bit supplied random word"))
          word)]
    [else
     (define next (bitwise-and (+ (* 1664525 (title-random-value rng)) 1013904223) #xffffffff))
     (set-title-random-value! rng next)
     (arithmetic-shift next -16)]))

(define (random-byte! rng) (bitwise-and (random-word! rng) #xff))
