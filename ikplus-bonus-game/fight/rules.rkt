#lang racket/base

(provide rank-by-score resolve-local-result (struct-out local-result))

(struct local-result (leaders) #:transparent)

(define (rank-by-score score)
  (sort '(0 1 2) > #:key score))

(define (resolve-local-result standings score)
  (define best (score (car standings)))
  (local-result (filter (lambda (slot) (= (score slot) best)) standings)))
