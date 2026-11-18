#lang racket/base

;;; Game / Random
;; Implements the original 16-bit random recurrence; consumers retain their own streams.

(provide make-title-random random-reset! random-word! random-byte! random-state)

(struct title-random (seed [value #:mutable] supply) #:transparent)
;; Fields are listed in constructor order.
;; seed: Seed retained by the title random record.
;; value: Value retained by the title random record.
;; supply: Supply retained by the title random record.
;; Mutable fields belong to the component that created the record.

; make-title-random : any/c [any/c] -> title-random?
;   Creates title random for the supplied arguments.
(define (make-title-random seed [supply #f])
  (unless (and (exact-nonnegative-integer? seed) (<= seed #xffffffff))
    (raise-argument-error 'make-title-random "unsigned 32-bit seed" seed))
  (title-random seed seed supply))

; random-reset! : any/c -> any/c
;   Applies random reset to the supplied mutable state.
(define (random-reset! rng) (set-title-random-value! rng (title-random-seed rng)))

; random-state : any/c -> any/c
;   Returns random state for the supplied state or lookup arguments.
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
;   Applies random byte to the supplied mutable state.
(define (random-byte! rng) (bitwise-and (random-word! rng) #xff))
