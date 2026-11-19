#lang racket/base

;;; Game / Random
;; Implements the original 16-bit random recurrence; consumers retain their own streams.

(provide make-title-random random-reset! random-word! random-byte! random-state)

(struct title-random (seed [value #:mutable] supply) #:transparent)
;; seed : exact-integer?
;;   Initial unsigned 32-bit state restored by random-reset!.
;; value : exact-integer?
;;   Current unsigned 32-bit linear-congruential generator state.
;; supply : (or/c #f (-> exact-integer?))
;;   Optional procedure supplying deterministic 16-bit draws instead of advancing the local generator.

; make-title-random : any/c [any/c] -> title-random?
;   Validates the seed and creates a generator, optionally driven by an external word supplier.
(define (make-title-random seed [supply #f])
  (unless (and (exact-nonnegative-integer? seed) (<= seed #xffffffff))
    (raise-argument-error 'make-title-random "unsigned 32-bit seed" seed))
  (title-random seed seed supply))

; random-reset! : any/c -> any/c
;   Restores the local generator's initial seed; does not rewind an external supplier.
(define (random-reset! rng) (set-title-random-value! rng (title-random-seed rng)))

; random-state : any/c -> any/c
;   Returns the local generator's current 32-bit state for replay comparisons.
(define (random-state rng) (title-random-value rng))

;; The original reads live Amiga memory. Keep its draw order with a reproducible
;; private stream, or feed in reference words at the same boundary.

; random-word! : any/c -> (or/c exact-integer? procedure?)
;   The original reads live Amiga memory.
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

; random-byte! : any/c -> exact-integer?
;   Consumes one random word and returns its low eight bits.
(define (random-byte! rng) (bitwise-and (random-word! rng) #xff))
