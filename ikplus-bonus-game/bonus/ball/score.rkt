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
;; Fields are listed in constructor order.
;; points: Points retained by the bonus score record.
;; deflections: Deflections retained by the bonus score record.
;; survival-awarded?: Whether survival awarded; updated only when the owning model changes it.
;; Mutable fields belong to the component that created the record.

; make-bonus-score : -> bonus-score?
;   Creates bonus score for the supplied arguments.
(define (make-bonus-score)
  (bonus-score 0 0 #f))

; bonus-score-deflection! : any/c -> any/c
;   Applies bonus score deflection to the supplied mutable state.
(define (bonus-score-deflection! s)
  (set-bonus-score-points! s (+ (bonus-score-points s) 100))
  (set-bonus-score-deflections! s (add1 (bonus-score-deflections s)))
  s)

; bonus-score-update-end! : any/c any/c -> any/c
;   Applies bonus score update end to the supplied mutable state.
(define (bonus-score-update-end! s world)
  (and (world-finished? world)
       (not (world-hit? world))
       (not (bonus-score-survival-awarded? s))
       (begin
         (set-bonus-score-points! s (+ (bonus-score-points s) 5000))
         (set-bonus-score-survival-awarded?! s #t)
         #t)))
