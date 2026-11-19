#lang racket/base

;;; Campaign / Deterministic Progression Fixtures

;; Shares validated fighter data, collision masks and bounded stepping helpers between campaign
;; tests. The exported neutral input vector represents no held directions or Fire, and fixtures use
;; deterministic campaign state so turn/score outcomes can be reproduced.
;;
;; step! advances a fixed number of services. run-until! drives scripted input until a predicate
;; holds, failing with diagnostics when its tick budget expires. set-continuation! and
;; enter-fixture-bonus! position an already qualified fight at the progression boundary rather than
;; replaying combat; separate replay tests cover actual qualification.
;;
;; bonus-world, put-ball! and clear-balls! construct precise bonus contact scenarios. totals reads
;; the presented cumulative scores, letting tests verify the complete award-transfer path rather than
;; only a bonus's local tally.

(require rackunit "../session.rkt" "../../fight/bank.rkt" "../../fight/state.rkt"
         "../../bonus/ball/collision.rkt" "../../bonus/ball/world.rkt"
         "../../bonus/ball/session.rkt")

(provide bank masks neutral step! run-until! set-continuation! enter-fixture-bonus!
         bonus-world put-ball! clear-balls! totals)

; bank : fight-bank?
;   Original fighter data shared by deterministic campaign fixtures.
(define bank (load-fight-bank))

; masks : masks?
;   Visible ball/shield/fighter coverage shared by campaign bonus fixtures.
(define masks (load-visible-collision-masks))

; neutral : (vectorof (integer-in 0 31))
;   Active-low neutral control codes for the original two input slots.
(define neutral '#(15 15))

; step! : campaign? exact-nonnegative-integer? -> void?
;   Advances the campaign a fixed number of times with neutral player input.
(define (step! c n)
  (for ([_ (in-range n)]) (campaign-step! c neutral)))

; run-until! : campaign? (-> any/c) [exact-nonnegative-integer?] [(-> exact-nonnegative-integer?
;     (vectorof (integer-in 0 31)))] -> exact-nonnegative-integer?
;   Services scripted input until the predicate succeeds, failing with campaign diagnostics if the
;   tick budget expires.
(define (run-until! c pred [limit 2400] [input (lambda (_) neutral)])
  (let loop ([i 0])
    (cond [(pred) i]
          [(= i limit) (fail-check (format "step budget exhausted: ~s" (campaign-diagnostics c)))]
          [else (campaign-step! c (input i))
                (loop (add1 i))])))

;; Fast-forward an already qualified result fixture. The controller replay
;; in replay-tests.rkt goes through the ordinary fight and result sequences.

; set-continuation! : fight-state? -> void?
;   Fast-forward an already qualified result fixture.
(define (set-continuation! f)
  (define r (fight-state-round f))
  (set-fight-state-prepared! f #f)
  (set-fight-state-wait-count! f 20)
  (set-fight-round-message! r #f)
  (set-fight-round-hold! r 0)
  (set-fight-round-phase! r 'continuation))

; enter-fixture-bonus! : campaign? -> void?
;   Positions the fight at round two's continuation and verifies the transition into a bonus.
(define (enter-fixture-bonus! c)
  (define f (campaign-fight c))
  (set-fight-round-number! (fight-state-round f) 2)
  (set-fight-round-bonus-counter! (fight-state-round f) 2)
  (set-continuation! f)
  (check-eq? (campaign-service-transition (campaign-step! c neutral)) 'enter-bonus))

; bonus-world : campaign? -> world?
;   Returns the ball physics world of the campaign's current bonus turn.
(define (bonus-world c) (bonus-session-world (campaign-bonus-session c)))

; put-ball! : campaign? (integer-in 0 3) ball? -> void?
;   Installs a supplied ball in a chosen physics slot for a controlled collision scenario.
(define (put-ball! c slot b) (vector-set! (world-balls (bonus-world c)) slot b))

; clear-balls! : campaign? -> void?
;   Empties every ball slot without changing the rest of the bonus session.
(define (clear-balls! c) (vector-fill! (world-balls (bonus-world c)) #f))

; totals : campaign? -> (listof exact-nonnegative-integer?)
;   Reads the three cumulative scores from the campaign's presented HUD.
(define (totals c) (fight-hud-scores (fight-display-hud (campaign-view c))))
