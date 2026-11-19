#lang racket/base

;;; Fight / Local Ranking Rules

;; Keeps the small, state-independent part of local multiplayer result calculation separate from the
;; original round tables. The caller supplies a function mapping fighter slots 0..2 to comparable
;; standing values, so this module need not know how points and BCD scores are packed.
;;
;; rank-by-score returns those slots in descending standing order, retaining slot order on ties.
;; resolve-local-result takes that ranking and returns a local-result whose leaders list contains
;; every slot tied with the top score. A single leader represents an outright winner; multiple
;; leaders let the presentation show a draw without eliminating participants.

(provide rank-by-score resolve-local-result (struct-out local-result))

(struct local-result (leaders) #:transparent)
;; leaders : (listof (integer-in 0 2))
;;   Fighter slots tied for the best standing key; one entry represents an outright winner.

; rank-by-score : (-> (integer-in 0 2) real?) -> (listof (integer-in 0 2))
;   Sorts slots 0, 1 and 2 by descending supplied score, preserving slot order for ties.
(define (rank-by-score score)
  (sort '(0 1 2) > #:key score))

; resolve-local-result : (listof (integer-in 0 2)) (-> (integer-in 0 2) real?) -> local-result?
;   Collects every fighter tied with the highest-ranked score for a local multiplayer result.
(define (resolve-local-result standings score)
  (define best (score (car standings)))
  (local-result (filter (lambda (slot) (= (score slot) best)) standings)))
