#lang racket/base

;;; Fight / Random
;; Fight-specific bounded random selection over the shared word generator.

(require "../game/random.rkt")

(provide (rename-out [make-title-random make-fight-random])
         random-reset! random-state random-byte! bounded-choice!)

;; Both masks are applied to the same draw. A bad fixture must not park the UI.

; bounded-choice! : any/c any/c -> any/c
;   Both masks are applied to the same draw.
(define (bounded-choice! rng bound)
  (let loop ([tries 4096])
    (when (zero? tries) (error 'bounded-choice! "no Amiga AI choice below ~a" bound))
    (define r (random-byte! rng))
    (define low5 (bitwise-and r 31))
    (define low4 (bitwise-and r 15))
    (cond [(< low5 bound) low5]
          [(< low4 bound) low4]
          [else (loop (sub1 tries))])))
