#lang racket

;;; Bonus / Ball / Score
;; Ball deflection/completion scoring state.

;; IK+ Amiga shield bonus: scoring and end-of-stage award.
;; $BB2E records BCD one scoring unit per shield deflection; $B80E-$B81E
;; awards BCD $50 (50 units) after all 64 balls finish without a fighter hit.
;; One scoring unit equals 100 points in the player score display.

(require "world.rkt")

(provide (struct-out bonus-score)
         make-bonus-score
         bonus-score-deflection!
         bonus-score-update-end!)

(struct bonus-score (points deflections survival-awarded?)
  #:mutable #:transparent)
;; points : exact-nonnegative-integer?
;;   Decimal points earned during this ball bonus, including any survival award.
;; deflections : exact-nonnegative-integer?
;;   Number of successful shield deflections, each worth 100 points.
;; survival-awarded? : boolean?
;;   Whether the 5,000-point completion award has already been applied.

; make-bonus-score : -> bonus-score?
;   Starts a bonus tally with no points, deflections or completion award.
(define (make-bonus-score)
  (bonus-score 0 0 #f))

; bonus-score-deflection! : any/c -> any/c
;   Adds 100 points and increments the successful-deflection count.
(define (bonus-score-deflection! s)
  (set-bonus-score-points! s (+ (bonus-score-points s) 100))
  (set-bonus-score-deflections! s (add1 (bonus-score-deflections s)))
  s)

; bonus-score-update-end! : any/c any/c -> any/c
;   Awards 5,000 points once when all balls finish without a player hit; returns whether an award was
;   made.
(define (bonus-score-update-end! s world)
  (and (world-finished? world)
       (not (world-hit? world))
       (not (bonus-score-survival-awarded? s))
       (begin
         (set-bonus-score-points! s (+ (bonus-score-points s) 5000))
         (set-bonus-score-survival-awarded?! s #t)
         #t)))
