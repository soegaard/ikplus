#lang racket

(require rackunit "ikplus-ball-core.rkt" "ikplus-bonus-score.rkt")

(define score (make-bonus-score))
(check-equal? (bonus-score-points score) 0)
(bonus-score-deflection! score)
(bonus-score-deflection! score)
(check-equal? (bonus-score-points score) 200)
(check-equal? (bonus-score-deflections score) 2)

(define in-progress (make-world))
(bonus-score-update-end! score in-progress)
(check-equal? (bonus-score-points score) 200)

;; The retail stage waits for its last projectile to clear before awarding
;; the BCD $50 survival bonus. It may be awarded only once.
(set-world-stopped?! in-progress #t)
(check-true (world-finished? in-progress))
(bonus-score-update-end! score in-progress)
(bonus-score-update-end! score in-progress)
(check-equal? (bonus-score-points score) 5200)
(check-true (bonus-score-survival-awarded? score))

;; A collision with the fighter ends the round with no survival award.
(define hit-world (make-world))
(set-world-hit?! hit-world #t)
(define hit-score (make-bonus-score))
(bonus-score-deflection! hit-score)
(bonus-score-update-end! hit-score hit-world)
(check-equal? (bonus-score-points hit-score) 100)
(check-false (bonus-score-survival-awarded? hit-score))

(displayln "IK+ original bonus scoring and stage endings passed")
