#lang racket/base

;;; Fight / Tests / Pause Tests
;; Animated pause publication, cooldown, restoration and safety-freeze behavior.

(require rackunit "../bank.rkt" "../session.rkt" "../state.rkt")

; bank : any/c
;   Provides the bank fixture used by the checks below.
(define bank (load-fight-bank))

; neutral : any/c
;   Provides the neutral fixture used by the checks below.
(define neutral #(#x0f #x0f))

; step! : any/c -> any/c
;   Exercises step using the explicit fixtures or arguments supplied by this check.
(define (step! s) (fight-service-step! s neutral))

(test-case "Pause enters after publication, draws six bodies, and retains fight time"
  (define s (make-fight-session bank #:effects? #f #:restart-effect? #f))
  (define original-x (for/vector ([f (in-vector (fight-state-fighters s))]) (fighter-x f)))
  (define original-facing (for/vector ([f (in-vector (fight-state-fighters s))])
                            (fighter-facing f)))
  (check-true (fight-request-pause! s))
  (for ([_ (in-range 20)] #:break (fight-pause-active? s)) (step! s))
  (check-true (fight-pause-active? s))
  (check-equal? (fight-state-pause-cooldown s) 25)
  (define held-time (fight-round-time (fight-state-round s)))
  (for ([_ (in-range 30)]) (step! s))
  (check-equal? (fight-round-time (fight-state-round s)) held-time)
  (check-equal? (length (fight-picture-bodies (fight-display-picture
                                               (fight-presented-frame s)))) 6)
  (check-equal? (map fight-body-slot (fight-picture-bodies
                                      (fight-display-picture (fight-presented-frame s))))
                '(2 2 1 1 0 0))
  (check-true (fight-request-pause! s))
  (for ([_ (in-range 20)] #:break (not (fight-pause-active? s))) (step! s))
  (check-false (fight-pause-active? s))
  (check-equal? (fight-state-pause-cooldown s) 25)
  (check-equal? (for/vector ([f (in-vector (fight-state-fighters s))]) (fighter-x
                                                                        f)) original-x)
  (check-equal? (for/vector ([f (in-vector (fight-state-fighters s))]) (fighter-facing f))
                original-facing)
  (check-false (fight-request-pause! s)))
