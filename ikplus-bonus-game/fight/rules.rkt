#lang racket/base

;;; Fight / Rules
;; Ranking and local multiplayer result calculation.

(provide rank-by-score resolve-local-result (struct-out local-result))

(struct local-result (leaders) #:transparent)
;; leaders : (listof (integer-in 0 2))
;;   Fighter slots tied for the best standing key; one entry represents an outright winner.

; rank-by-score : any/c -> any/c
;   Sorts slots 0, 1 and 2 by descending supplied score, preserving slot order for ties.
(define (rank-by-score score)
  (sort '(0 1 2) > #:key score))

; resolve-local-result : any/c any/c -> local-result?
;   Collects every fighter tied with the highest-ranked score for a local multiplayer result.
(define (resolve-local-result standings score)
  (define best (score (car standings)))
  (local-result (filter (lambda (slot) (= (score slot) best)) standings)))
