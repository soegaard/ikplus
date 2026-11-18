#lang racket/base

;;; Campaign / Tests / Fixtures
;; Reusable deterministic campaign sessions and phase-driving helpers.

(require rackunit "../session.rkt" "../../fight/bank.rkt" "../../fight/state.rkt"
         "../../bonus/ball/collision.rkt" "../../bonus/ball/world.rkt"
         "../../bonus/ball/session.rkt")

(provide bank masks neutral step! run-until! set-continuation! enter-fixture-bonus!
         bonus-world put-ball! clear-balls! totals)

; bank : any/c
;   Provides the bank fixture used by the checks below.
(define bank (load-fight-bank))

; masks : any/c
;   Provides the masks fixture used by the checks below.
(define masks (load-visible-collision-masks))

; neutral : vector?
;   Provides the neutral fixture used by the checks below.
(define neutral '#(15 15))

; step! : any/c any/c -> void?
;   Exercises step using the explicit fixtures or arguments supplied by this check.
(define (step! c n)
  (for ([_ (in-range n)]) (campaign-step! c neutral)))

; run-until! : any/c any/c [exact-integer?] [procedure?] -> any/c
;   Exercises run until using the explicit fixtures or arguments supplied by this check.
(define (run-until! c pred [limit 2400] [input (lambda (_) neutral)])
  (let loop ([i 0])
    (cond [(pred) i]
          [(= i limit) (fail-check (format "step budget exhausted: ~s" (campaign-diagnostics c)))]
          [else (campaign-step! c (input i))
                (loop (add1 i))])))

;; Fast-forward an already qualified result fixture. The controller replay
;; in replay-tests.rkt goes through the ordinary fight and result sequences.

; set-continuation! : any/c -> any/c
;   Fast-forward an already qualified result fixture.
(define (set-continuation! f)
  (define r (fight-state-round f))
  (set-fight-state-prepared! f #f)
  (set-fight-state-wait-count! f 20)
  (set-fight-round-message! r #f)
  (set-fight-round-hold! r 0)
  (set-fight-round-phase! r 'continuation))

; enter-fixture-bonus! : any/c -> any/c
;   Exercises enter fixture bonus using the explicit fixtures or arguments supplied by this check.
(define (enter-fixture-bonus! c)
  (define f (campaign-fight c))
  (set-fight-round-number! (fight-state-round f) 2)
  (set-fight-round-bonus-counter! (fight-state-round f) 2)
  (set-continuation! f)
  (check-eq? (campaign-service-transition (campaign-step! c neutral)) 'enter-bonus))

; bonus-world : any/c -> any/c
;   Exercises bonus world using the explicit fixtures or arguments supplied by this check.
(define (bonus-world c) (bonus-session-world (campaign-bonus-session c)))

; put-ball! : any/c any/c any/c -> any/c
;   Exercises put ball using the explicit fixtures or arguments supplied by this check.
(define (put-ball! c slot b) (vector-set! (world-balls (bonus-world c)) slot b))

; clear-balls! : any/c -> any/c
;   Exercises clear balls using the explicit fixtures or arguments supplied by this check.
(define (clear-balls! c) (vector-fill! (world-balls (bonus-world c)) #f))

; totals : any/c -> any/c
;   Exercises totals using the explicit fixtures or arguments supplied by this check.
(define (totals c) (fight-hud-scores (fight-display-hud (campaign-view c))))
