#lang racket/base

;;; Fight / Rules
;; Ranking and local multiplayer result calculation.

(provide rank-by-score resolve-local-result (struct-out local-result))

(struct local-result (leaders) #:transparent)
;; Fields are listed in constructor order.
;; leaders: Leaders retained by the local result record.

; rank-by-score : any/c -> any/c
;   Returns rank by score for the supplied state or lookup arguments.
(define (rank-by-score score)
  (sort '(0 1 2) > #:key score))

; resolve-local-result : any/c any/c -> local-result?
;   Returns resolve local result for the supplied state or lookup arguments.
(define (resolve-local-result standings score)
  (define best (score (car standings)))
  (local-result (filter (lambda (slot) (= (score slot) best)) standings)))
