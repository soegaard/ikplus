#lang racket/base

(require rackunit "../session.rkt" "../../fight/bank.rkt" "../../fight/state.rkt"
         "../../physics/ikplus-shield-collision.rkt" "../../physics/ikplus-ball-core.rkt"
         "../../physics/ikplus-bonus-session.rkt")

(provide bank masks neutral step! run-until! set-continuation! enter-fixture-bonus!
         bonus-world put-ball! clear-balls! totals)

(define bank (load-fight-bank))
(define masks (load-visible-collision-masks))
(define neutral '#(15 15))

(define (step! c n)
  (for ([_ (in-range n)]) (campaign-step! c neutral)))

(define (run-until! c pred [limit 2400] [input (lambda (_) neutral)])
  (let loop ([i 0])
    (cond [(pred) i]
          [(= i limit) (fail-check (format "step budget exhausted: ~s" (campaign-diagnostics c)))]
          [else (campaign-step! c (input i))
                (loop (add1 i))])))

;; Fast-forward an already qualified result fixture. The controller replay
;; in replay-tests.rkt goes through the ordinary fight and result sequences.
(define (set-continuation! f)
  (define r (fight-state-round f))
  (set-fight-state-prepared! f #f)
  (set-fight-state-wait-count! f 20)
  (set-fight-round-message! r #f)
  (set-fight-round-hold! r 0)
  (set-fight-round-phase! r 'continuation))

(define (enter-fixture-bonus! c)
  (define f (campaign-fight c))
  (set-fight-round-number! (fight-state-round f) 2)
  (set-fight-round-bonus-counter! (fight-state-round f) 2)
  (set-continuation! f)
  (check-eq? (campaign-service-transition (campaign-step! c neutral)) 'enter-bonus))

(define (bonus-world c) (bonus-session-world (campaign-bonus-session c)))
(define (put-ball! c slot b) (vector-set! (world-balls (bonus-world c)) slot b))
(define (clear-balls! c) (vector-fill! (world-balls (bonus-world c)) #f))
(define (totals c) (fight-hud-scores (fight-display-hud (campaign-view c))))
