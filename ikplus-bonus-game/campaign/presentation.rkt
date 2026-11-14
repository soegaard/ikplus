#lang racket/base

(require "../fight/state.rkt"
         "../physics/ikplus-shield.rkt")

(provide bonus-bodies bonus-message-id make-campaign-bonus-display)

(define (bonus-bodies phase slot placement)
  (if (eq? phase 'bonus-cleanup)
      '()
      (list (fight-body slot (quotient (+ 32 (fighter-placement-x placement)) 2)
                        (if (fighter-placement-mirrored? placement) 1 0)
                        (fighter-placement-pose placement) 0 0 0 0 0 0 0 #f 0))))

(define (bonus-message-id phase)
  (case phase [(bonus-intro) #x16] [(bonus-success) #x15] [else #f]))

(define (make-campaign-bonus-display fight-hud* round phase slot placement speaker tick started-tick)
  (define active-slot (and (not (eq? phase 'bonus-cleanup)) slot))
  (define marker (max 0 (- 20 (- (quotient tick 4) (quotient started-tick 4)))))
  (fight-display
   (fight-picture 0 (bonus-bodies phase slot placement) (bonus-message-id phase)
                  (if (eq? phase 'bonus-success) #x50 0) '(0 1 2) speaker #f round 0)
   (struct-copy fight-hud fight-hud*
                [phase 'bonus] [master tick] [round round] [time 0] [points '(0 0 0)]
                [humans (for/list ([i (in-range 3)]) (if (eqv? i active-slot) 1 0))]
                [markers (for/list ([i (in-range 3)]) (if (eqv? i active-slot) marker 0))])))
