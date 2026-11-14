#lang racket

;; IK+ Amiga shield bonus: scoring and end-of-stage award.
;; $BB2E records BCD one scoring unit per shield deflection; $B80E-$B81E
;; awards BCD $50 (50 units) after all 64 balls finish without a fighter hit.
;; One scoring unit equals 100 points in the player score display.

(require "ikplus-ball-core.rkt")

(provide (struct-out bonus-score)
         make-bonus-score
         bonus-score-deflection!
         bonus-score-update-end!)

(struct bonus-score (points deflections survival-awarded?)
  #:mutable #:transparent)

(define (make-bonus-score)
  (bonus-score 0 0 #f))

(define (bonus-score-deflection! s)
  (set-bonus-score-points! s (+ (bonus-score-points s) 100))
  (set-bonus-score-deflections! s (add1 (bonus-score-deflections s)))
  s)

(define (bonus-score-update-end! s world)
  (and (world-finished? world)
       (not (world-hit? world))
       (not (bonus-score-survival-awarded? s))
       (begin
         (set-bonus-score-points! s (+ (bonus-score-points s) 5000))
         (set-bonus-score-survival-awarded?! s #t)
         #t)))
