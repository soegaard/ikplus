#lang racket/base

(require "math.rkt")

(provide (struct-out fighter) (struct-out fight-state) (struct-out fight-round)
         (struct-out fight-body) (struct-out fight-prop) (struct-out fight-picture) (struct-out fight-hud)
         (struct-out fight-display) (struct-out fight-step) (struct-out speaker-view)
         make-fighter fighter-at pair-geometry fighters-facing?
         (struct-out fight-sound-state))

(struct fighter
  (slot human x facing pose request active cursor next held? hold reverse? reversible?
        turn flags previous-flags threat idle recovery? hit hit-this-pass?
        hit-ticks wait-ticks award-ticks award-id award-slot award-x award-y
        mark-phase burst? burst-x last-request points round-score total-score marker-ticks)
  #:mutable #:transparent)

(struct fight-round
  (number time divider difficulty human-count response initiative target-bias
          bonus-counter next-bonus-bomb? destination phase hold
          standings ranked-humans outcome result-message message message-number
          suppress-recovery-sound? first-attack aux-id aux-ticks)
  #:mutable #:transparent)

(struct fight-sound-state (enabled? previous-poses foreground service delay delayed-id)
  #:mutable #:transparent)

(struct fight-state
  (bank random initial-humans rules speed fighters round sound
        tick master active-service-count frame-counter wait-count foreground prepared presented
        pending-score pending-points score-latch belts pending-belts
        speaker event-sink scene-request last-contact bonus-gate
        pause pause-cooldown pause-request)
  #:mutable #:transparent)

;; These value records never reference live fighter or round objects. HUD
;; writes may change between body publications, just as on the Amiga.
(struct fight-body
  (slot x facing pose hit-ticks mark-phase award-ticks award-id award-slot award-x award-y
        burst? burst-x)
  #:transparent)
(struct fight-prop fight-body () #:transparent)
(struct speaker-view (column pose decorations) #:transparent)
(struct fight-picture (counter bodies message message-number standings speaker aux-id round time)
  #:transparent)
(struct fight-hud (phase master speed round time humans points scores markers belts) #:transparent)
(struct fight-display (picture hud) #:transparent)
(struct fight-step (intent scene-request) #:transparent)

(define (make-fighter slot human)
  (fighter slot human 0 0 0 0 0 0 0 #f 0 #f #f
           0 0 0 0 0 #f 0 #f 0 0 0 0 0 0 0
           0 #f 0 0 0 0 0 0))

(define (fighter-at state slot)
  (vector-ref (fight-state-fighters state) slot))

(define (pair-geometry actor target)
  (define facing-a (fighter-facing actor))
  (define facing-t (fighter-facing target))
  (define ref-a (+ (fighter-x actor) (if (zero? facing-a) 12 28)))
  (define ref-t (+ (fighter-x target) (if (zero? facing-t) 12 28)))
  (define signed (s8 (u8 (- ref-a ref-t))))
  (values (+ (if (negative? signed) 0 4) (* 2 facing-a) facing-t)
          (quotient (abs signed) 4)))

(define (fighters-facing? geometry) (or (= geometry 1) (= geometry 6)))
