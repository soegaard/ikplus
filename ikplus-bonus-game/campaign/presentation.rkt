#lang racket/base

;;; Campaign / Bonus Display Adaptation

;; Builds a bonus presentation compatible with the shared fight compositor, preserving campaign
;; scores and participant identity while the ordinary fight is suspended. It is a pure adapter; bonus
;; physics, phase changes and score credit happen in session.rkt.
;;
;; A ball defender's fighter-placement uses screen pixels and mirroring, while a fight-body uses a
;; coarse two-pixel anchor and facing. bonus-bodies converts between those representations and omits
;; the body during cleanup. bonus-message-id selects the original intro/success message or #f.
;;
;; make-campaign-bonus-display combines those bodies and messages with the retained fight HUD,
;; marking the active bonus participant. Callers can therefore reuse fighter colors, belt updates and
;; score rendering throughout a campaign.

(require "../fight/state.rkt"
         "../bonus/ball/shield.rkt")

(provide bonus-bodies bonus-message-id make-campaign-bonus-display)

; bonus-bodies : symbol? (integer-in 0 2) fighter-placement? -> (listof fight-body?)
;   Converts the active bonus fighter's placement to a fight-body record, or omits it during cleanup.
(define (bonus-bodies phase slot placement)
  (if (eq? phase 'bonus-cleanup)
      '()
      (list (fight-body slot (quotient (+ 32 (fighter-placement-x placement)) 2)
                        (if (fighter-placement-mirrored? placement) 1 0)
                        (fighter-placement-pose placement) 0 0 0 0 0 0 0 #f 0))))

; bonus-message-id : symbol? -> (or/c #f 21 22)
;   Selects the original intro or success message, returning #f for phases without a message.
(define (bonus-message-id phase)
  (case phase [(bonus-intro) #x16] [(bonus-success) #x15] [else #f]))

; make-campaign-bonus-display : fight-hud? exact-nonnegative-integer? symbol? (integer-in 0 2)
;     fighter-placement? (or/c #f speaker-view?) exact-nonnegative-integer? exact-nonnegative-integer?
;     -> fight-display?
;   Builds the bonus fighter, message and HUD while preserving campaign scores and marking the active
;   participant.
(define (make-campaign-bonus-display fight-hud* round phase slot placement speaker tick
                                     started-tick)
  (define active-slot (and (not (eq? phase 'bonus-cleanup)) slot))
  (define marker (max 0 (- 20 (- (quotient tick 4) (quotient started-tick 4)))))
  (fight-display
   (fight-picture 0 (bonus-bodies phase slot placement) (bonus-message-id phase)
                  (if (eq? phase 'bonus-success) #x50 0) '(0 1 2) speaker #f round 0)
   (struct-copy fight-hud fight-hud*
     [phase 'bonus] [master tick] [round round] [time 0] [points '(0 0 0)]
     [humans (for/list ([i (in-range 3)]) (if (eqv? i active-slot) 1 0))]
     [markers (for/list ([i (in-range 3)]) (if (eqv? i active-slot) marker 0))])))
