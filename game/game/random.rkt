#lang racket/base

;;; Game / Reproducible Random Word Source

;; Supplies independent, resettable random streams for reconstructed game subsystems. The Amiga
;; sampled live memory; this implementation preserves the consumers' draw boundaries using a private
;; reproducible generator, or accepts recorded words from an injected supplier.
;;
;; A title-random record retains the initial and current unsigned 32-bit states and an optional
;; word-producing procedure. The local generator uses a 32-bit linear congruential recurrence and
;; returns its high 16 bits. An injected supplier must return an unsigned 16-bit value and bypasses
;; that recurrence. This is a deterministic substitute for the original memory source, not an
;; emulation of its changing contents.
;;
;; make-title-random constructs a stream. random-word! consumes one word; random-byte! consumes a
;; word and takes its low byte. random-state exposes the local state for replay comparisons.
;; random-reset! restores the seed but cannot rewind an external supplier.

(provide make-title-random random-reset! random-word! random-byte! random-state)

(struct title-random (seed [value #:mutable] supply) #:transparent)
;; seed : exact-integer?
;;   Initial unsigned 32-bit state restored by random-reset!.
;; value : exact-integer?
;;   Current unsigned 32-bit linear-congruential generator state.
;; supply : (or/c #f (-> exact-integer?))
;;   Optional procedure supplying deterministic 16-bit draws instead of advancing the local generator.

; make-title-random : (integer-in 0 #xffffffff) [(or/c #f (-> (integer-in 0 #xffff)))] ->
;     title-random?
;   Validates the seed and creates a generator, optionally driven by an external word supplier.
(define (make-title-random seed [supply #f])
  (unless (and (exact-nonnegative-integer? seed) (<= seed #xffffffff))
    (raise-argument-error 'make-title-random "unsigned 32-bit seed" seed))
  (title-random seed seed supply))

; random-reset! : title-random? -> void?
;   Restores the local generator's initial seed; does not rewind an external supplier.
(define (random-reset! rng) (set-title-random-value! rng (title-random-seed rng)))

; random-state : title-random? -> (integer-in 0 #xffffffff)
;   Returns the local generator's current 32-bit state for replay comparisons.
(define (random-state rng) (title-random-value rng))

;; The original reads live Amiga memory. Keep its draw order with a reproducible
;; private stream, or feed in reference words at the same boundary.

; random-word! : title-random? -> (integer-in 0 #xffff)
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

; random-byte! : title-random? -> byte?
;   Consumes one random word and returns its low eight bits.
(define (random-byte! rng) (bitwise-and (random-word! rng) #xff))
