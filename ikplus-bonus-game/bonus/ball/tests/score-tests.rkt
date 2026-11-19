#lang racket

;;; Ball Bonus / Award Gating Tests

;; Checks that deflections and successful completion contribute the intended decimal bonus points. A
;; mutable world fixture is moved through active, stopped and fully drained conditions to distinguish
;; reaching the spawn limit from actually completing the turn.
;;
;; Two deflections establish the incremental tally. Completion checks verify that the last projectile
;; must clear and the 5000-point award happens only once. A separate body-hit world confirms that
;; failure preserves already earned deflection points but never receives the survival award.
;;
;; Run with raco test; no sprite assets, audio playback or GUI loop are required.

(require rackunit "../world.rkt" "../score.rkt")

; score : bonus-score?
;   Tally used to check two deflections followed by a single completion award.
(define score (make-bonus-score))
(check-equal? (bonus-score-points score) 0)
(bonus-score-deflection! score)
(bonus-score-deflection! score)
(check-equal? (bonus-score-points score) 200)
(check-equal? (bonus-score-deflections score) 2)

; in-progress : world?
;   World switched from active spawning to a drained finish to test completion-award gating.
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

; hit-world : world?
;   World marked as hit to verify that a failed turn earns no survival award.
(define hit-world (make-world))
(set-world-hit?! hit-world #t)

; hit-score : bonus-score?
;   Tally containing one deflection whose points must survive a failed-turn check.
(define hit-score (make-bonus-score))
(bonus-score-deflection! hit-score)
(bonus-score-update-end! hit-score hit-world)
(check-equal? (bonus-score-points hit-score) 100)
(check-false (bonus-score-survival-awarded? hit-score))

(displayln "IK+ original bonus scoring and stage endings passed")
