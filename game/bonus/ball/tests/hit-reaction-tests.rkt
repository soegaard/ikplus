#lang racket/base

;;; Ball Bonus / Knockdown Placement Tests

;; Verifies both original knockdown directions from the held-shield defender through the complete
;; pose streams. Fixtures select incoming direction and facing, then advance reaction-step! while
;; observing pose IDs, completion and screen placement.
;;
;; The checks cover coarse-anchor conversion and mirroring, together with the floor-shadow rows/runs
;; associated with reaction poses. This ensures the falling fighter's drawing, bounds and shadow use
;; the same original placement conventions. Run with raco test; the tests inspect model and run
;; geometry without rendering a window.

(require "../shadows.rkt")

(require rackunit "../hit-reaction.rkt" "../shield.rkt" "../../../graphics/shadows.rkt")

(test-case "both hit directions, full pose streams and mirrored origins"
  (for ([case (in-list
               '((5 128 17 (44 45 46 47 47 47 47) (152 148 164 172 172 172 172))
                 (5 -128 18 (40 41 42 43 43 43 43) (132 112 104 94 92 92 92))
                 (1 128 18 (40 41 42 43 43 43 43) (124 144 152 162 164 164 164))
                 (1 -128 17 (44 45 46 47 47 47 47) (104 108 92 84 84 84 84))))])
    (define defender (shield (car case)))
    (define state (make-hit-reaction defender (cadr case)))
    (check-equal? (reaction-pose state) (shield-fighter-frame defender))
    (check-equal? (reaction-move state) (caddr case))
    (for ([pose (in-list (cadddr case))] [x (in-list (list-ref case 4))])
      (check-false (reaction-finished? state))
      (reaction-step! state)
      (check-equal? (reaction-placement state)
                    (fighter-placement pose x 96 (shield-fighter-mirrored? defender)))
      (check-true (list? (fighter-floor-shadow-runs pose
                                                    (shield-fighter-mirrored?
                                                     defender) x))))
    (check-true (reaction-finished? state))
    (define final (reaction-placement state))
    (reaction-step! state)
    (check-equal? (reaction-placement state) final)))
