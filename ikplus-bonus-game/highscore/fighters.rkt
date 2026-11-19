#lang racket/base

;;; High Scores / Fighter Presentation Adapter

;; Arranges and animates the fighter figures surrounding the Top 50 or an initials-entry attempt. It
;; reuses original fight poses, AI and animation on the score session's private fight-state, so
;; browsing does not mutate a live campaign.
;;
;; The setup determines human markers, belt colors, facing, coarse placement and whether blue is
;; drawn in front of the table. Initials entry hides other poses and places the candidate at the
;; left, facing the editor. Publication combines current bodies with the score-screen message rather
;; than running combat contact or progression.
;;
;; prepare-score-browser! configures browsing, place-initials-fighter! stages entry, and
;; publish-score-fighters! optionally advances red/blue before publishing a picture.
;; deactivate-score-fighter! removes a participant marker and refreshes belt colors after its entry
;; sequence.

(require "../fight/ai.rkt" "../fight/animation.rkt" "../game/number.rkt"
         "../fight/random.rkt" "../fight/score.rkt" "../fight/session.rkt" "../fight/state.rkt")

(provide prepare-score-browser! place-initials-fighter! publish-score-fighters!
         deactivate-score-fighter!)

; deactivate-score-fighter! : fight-state? (integer-in 0 2) -> void?
;   Clears a fighter's human flag and marker, then refreshes the belt colors.
(define (deactivate-score-fighter! state slot)
  (define f (fighter-at state slot))
  (set-fighter-human! f 0)
  (set-fighter-marker-ticks! f 0)
  (refresh-belts! state))

; refresh-belts! : fight-state? -> void?
;   Recomputes the white and red fighters' belt colors from their current scores and flags.
(define (refresh-belts! state)
  (set-fight-state-belts!
   state (for/list ([slot (in-range 2)])
           (belt-color (fight-state-bank state) (fighter-at state slot)))))

; prepare-score-browser! : fight-state? -> boolean?
;   Arranges the score-screen fighters, sets their animation/AI parameters and chooses whether blue
;   overlaps the table.
(define (prepare-score-browser! state)
  (define r (fight-state-round state))
  (for ([slot (in-range 2 -1 -1)])
    (define f (fighter-at state slot))
    (set-fighter-human! f 0)
    (set-fighter-marker-ticks! f 0)
    (set-fighter-request! f 0)
    (set-fighter-hit! f 0)
    (force-move! state f (if (= slot 2) 0 #x57))
    (set-fighter-pose! f #x57)
    (set-fighter-points! f (if (zero? slot) 0 1)))
  (define sign (fighter-at state 0))
  (set-fighter-x! sign 18)
  (set-fighter-pose! sign #x3f)
  (set-fighter-facing! sign 0)
  (set-fight-round-time! r 0)
  (set-fight-round-target-bias! r 6)
  (set-fight-round-response! r 2)
  (set-fight-round-initiative! r 5)
  (refresh-belts! state)
  (odd? (random-byte! (fight-state-random state))))

; place-initials-fighter! : fight-state? (integer-in 0 2) byte? -> void?
;   Hides the other fighter poses and places the candidate at the left edge facing right.
(define (place-initials-fighter! state slot pose)
  (for ([f (in-vector (fight-state-fighters state))])
    (set-fighter-pose! f (if (= (fighter-slot f) slot) pose #x57)))
  (define candidate (fighter-at state slot))
  (set-fighter-facing! candidate 0)
  (set-fighter-x! candidate 20))

; publish-score-fighters! : fight-state? (or/c #f byte?) [#:animate? boolean?] -> void?
;   Sets the score-screen message, optionally advances red and blue animation, then publishes a new
;   fight picture.
(define (publish-score-fighters! state message #:animate? [animate? #f])
  (define r (fight-state-round state))
  (set-fight-round-message! r message)
  (set-fight-round-aux-ticks! r 0)
  (when animate?
    (for ([slot (in-range 1 3)])
      (define f (fighter-at state slot))
      (update-ai! state f)
      (update-animation! state f)))
  (set-fight-state-frame-counter! state (u8 (add1 (fight-state-frame-counter state))))
  (refresh-fight-picture! state))
