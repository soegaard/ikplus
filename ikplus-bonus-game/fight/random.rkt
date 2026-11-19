#lang racket/base

;;; Fight / Bounded Random Choices

;; Adapts the shared deterministic word generator to the original fight AI's bounded table selection.
;; The exported make-fight-random name aliases the shared constructor; random-reset!, random-state
;; and random-byte! preserve its replay and inspection interface.
;;
;; bounded-choice! returns an integer below the requested bound. For each byte drawn it first tests
;; the low five bits, then the low four bits of that same byte, drawing again only if both fail. This
;; distinction affects the random sequence consumed by AI decisions and cannot be replaced by a
;; uniform range call without changing replays.
;;
;; A 4096-draw guard raises an error for a pathological supplied random source rather than leaving a
;; caller stuck in the rejection loop.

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
