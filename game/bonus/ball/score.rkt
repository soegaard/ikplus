#lang racket

;;; Ball Bonus / Deflection and Survival Tally

;; Tracks the ball turn's earned points independently of the campaign score. The original $BB2E
;; deflection award corresponds to 100 points, and $B80E..$B81E adds 5000 when all 64 balls finish
;; without a body hit.
;;
;; bonus-score stores ordinary decimal points, deflection count and a survival-awarded latch. These
;; values are suitable for the bonus HUD; session.rkt separately emits packed-BCD hundreds for
;; campaign transfer. Completion requires a stopped, fully drained world, not merely the last spawn.
;;
;; make-bonus-score starts an empty tally. bonus-score-deflection! credits one successful shield
;; contact. bonus-score-update-end! examines world completion and adds the survival award at most
;; once, returning whether it did so.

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

; bonus-score-deflection! : bonus-score? -> bonus-score?
;   Adds 100 points and increments the successful-deflection count.
(define (bonus-score-deflection! s)
  (set-bonus-score-points! s (+ (bonus-score-points s) 100))
  (set-bonus-score-deflections! s (add1 (bonus-score-deflections s)))
  s)

; bonus-score-update-end! : bonus-score? world? -> boolean?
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
