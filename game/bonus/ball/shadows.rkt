#lang racket

;;; Ball Bonus / Defender Floor Shadows

;; Supplies the original floor-shadow geometry for the held-shield fighter and its knockdown poses.
;; The shadow source is separate from the visible body silhouette, matching the original floor
;; projection instead of deriving a new outline from PNG alpha.
;;
;; Held poses use embedded 80-bit hexadecimal rows; hit-reaction.rkt supplies the corresponding rows
;; for the two knockdown streams. The common graphics shadow routines mirror and filter these rows
;; and turn them into horizontal pixel runs at the fighter's screen placement.
;;
;; fighter-floor-shadow-runs is the exported entry point. It selects the appropriate pose rows and
;; returns positioned runs for drawing; it does not advance the defender or reaction animation.

(require "hit-reaction.rkt" "../../graphics/shadows.rkt")
(provide fighter-floor-shadow-runs)

; fighter-shadow-hex : (hash/c byte? (vectorof string?))
;   Original 80-bit shadow rows, encoded as hexadecimal strings and indexed by held-shield body pose.
(define fighter-shadow-hex
  (hash
   24 '#("ff00000003ff00000000"
         "ff00000007fc00000000"
         "7f0000000ff000000000"
         "3fc000001ff000000000"
         "3fe000003ff000000000"
         "3ff000003ff000000000"
         "1ff800007fe000000000"
         "1ffc0001ffe000000000")
   35 '#("ff00000003ff00000000"
         "ff00000007fc00000000"
         "7f0000000ff000000000"
         "3fc000001ff000000000"
         "3fe000003ff000000000"
         "3ff000003ff000000000"
         "1ff800007fe000000000"
         "1ffc0001ffe000000000")
   34 '#("f3cfc00ff00000000000"
         "7f3fc33fc00000000000"
         "1f3f1b3f800000000000"
         "0f1ffb3fc00000000000"
         "0f0ffb3ff00000000000"
         "0f0fff7ffc0000000000"
         "0f0fff7ffe0000000000"
         "0fbfff7fff0c00000000")
   58 '#("ff00000003fe00000000"
         "ff0000000ffc00000000"
         "ff0000000ff000000000"
         "3fc000001ff000000000"
         "3fe000003ff000000000"
         "3ff000003ff000000000"
         "3ff800007fe000000000"
         "1ffc0001ffe000000000")))

; fighter-floor-shadow-runs : byte? boolean? exact-integer? -> (listof (list/c exact-integer?
;     exact-integer? exact-positive-integer?))
;   Selects held-shield or knockdown shadow rows and converts them to positioned, optionally mirrored
;   pixel runs.
(define (fighter-floor-shadow-runs pose mirrored? origin-x)
  (define rows (or (hash-ref fighter-shadow-hex pose #f) (reaction-shadow-rows pose)))
  (unless rows
    (raise-arguments-error 'fighter-floor-shadow-runs
                           "unsupported bonus-fighter pose" "pose" pose))
  (fighter-shadow-rows->runs rows mirrored? origin-x))

(module+ test
  (require rackunit)
  (check-true (pair? (fighter-floor-shadow-runs 24 #f 112)))
  (check-true (pair? (fighter-floor-shadow-runs 34 #t 112))))
