#lang racket/base

;;; Bonus / Bomb / Actor
;; Bonus fighter adapter using fight animation and input rules.

(require "../../fight/animation.rkt" "../../fight/bank.rkt" "../../fight/input.rkt"
         "../../game/number.rkt" "../../fight/random.rkt" "../../fight/round.rkt"
         "../../fight/state.rkt")

(provide make-bomb-actor bomb-actor? bomb-actor-state bomb-actor-fighter
         bomb-actor-input! bomb-actor-advance! bomb-actor-hit!
         bomb-actor-pose bomb-actor-x bomb-actor-facing bomb-actor-hold)

(struct bomb-actor (state fighter) #:transparent)
;; Fields are listed in constructor order.
;; state: State retained by the bomb actor record.
;; fighter: Fighter retained by the bomb actor record.

; make-bomb-actor : any/c any/c any/c [#:random any/c] -> bomb-actor?
;   Build only the animation context.
(define (make-bomb-actor bank slot seed #:random [random (make-fight-random seed)])
  ;; Build only the animation context. A fight round would consume position
  ;; random draws and would emit the fight restart sound.
  (define humans (for/vector #:length 3 ([i (in-range 3)]) (if (= i slot) 1 0)))
  (define fighters (for/vector ([human (in-vector humans)] [i (in-naturals)]) (make-fighter
                                                                               i human)))
  (define state
    (fight-state bank random (vector->immutable-vector humans) 'retail
                 1 fighters (make-round) #f 0 0 0 0 0 0 #f #f
                 0 0 0 #f #f #f #f #f #f #f #f 0 #f))
  (define actor (vector-ref fighters slot))
  (set-fighter-x! actor 120)
  (set-fighter-facing! actor 1)
  (force-move! state actor 0)
  (bomb-actor state actor))

; bomb-actor-input! : any/c any/c -> void?
;   Applies bomb actor input to the supplied mutable state.
(define (bomb-actor-input! a code)
  (define state (bomb-actor-state a))
  (define f (bomb-actor-fighter a))
  (define move
    (input-move (fight-state-bank state) code
                (bitwise-xor (fighter-facing f) (fighter-turn f)) #f))
  (set-fighter-request! f move)
  (unless (zero? move) (set-fighter-last-request! f move)))

; bomb-actor-advance! : any/c -> any/c
;   Applies bomb actor advance to the supplied mutable state.
(define (bomb-actor-advance! a)
  (define f (bomb-actor-fighter a))
  (set-fighter-idle! f (bitwise-and (fighter-idle f) #x0f))
  (update-animation! (bomb-actor-state a) f))

; bomb-actor-hit! : any/c any/c -> any/c
;   Applies bomb actor hit to the supplied mutable state.
(define (bomb-actor-hit! a move)
  (define f (bomb-actor-fighter a))
  (set-fighter-recovery?! f #f)
  (set-fighter-hit! f 1)
  ;; $C718 retains the reaction request throughout the hit drain.
  (set-fighter-request! f move)
  (force-move! (bomb-actor-state a) f move))

; bomb-actor-pose : any/c -> any/c
;   Returns bomb actor pose for the supplied state or lookup arguments.
(define (bomb-actor-pose a) (fighter-pose (bomb-actor-fighter a)))

; bomb-actor-x : any/c -> exact-integer?
;   Returns bomb actor x for the supplied state or lookup arguments.
(define (bomb-actor-x a) (fighter-x (bomb-actor-fighter a)))

; bomb-actor-facing : any/c -> any/c
;   Returns bomb actor facing for the supplied state or lookup arguments.
(define (bomb-actor-facing a) (fighter-facing (bomb-actor-fighter a)))

; bomb-actor-hold : any/c -> any/c
;   Returns bomb actor hold for the supplied state or lookup arguments.
(define (bomb-actor-hold a) (fighter-hold (bomb-actor-fighter a)))
