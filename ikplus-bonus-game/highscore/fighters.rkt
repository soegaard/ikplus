#lang racket/base

(require "../fight/ai.rkt" "../fight/animation.rkt" "../fight/math.rkt"
         "../fight/random.rkt" "../fight/score.rkt" "../fight/session.rkt" "../fight/state.rkt")

(provide prepare-score-browser! place-initials-fighter! publish-score-fighters!
         deactivate-score-fighter!)

(define (deactivate-score-fighter! state slot)
  (define f (fighter-at state slot))
  (set-fighter-human! f 0)
  (set-fighter-marker-ticks! f 0)
  (refresh-belts! state))

(define (refresh-belts! state)
  (set-fight-state-belts!
   state (for/list ([slot (in-range 2)])
           (belt-color (fight-state-bank state) (fighter-at state slot)))))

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

(define (place-initials-fighter! state slot pose)
  (for ([f (in-vector (fight-state-fighters state))])
    (set-fighter-pose! f (if (= (fighter-slot f) slot) pose #x57)))
  (define candidate (fighter-at state slot))
  (set-fighter-facing! candidate 0)
  (set-fighter-x! candidate 20))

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
