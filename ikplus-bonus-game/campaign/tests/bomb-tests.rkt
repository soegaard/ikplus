#lang racket/base

;;; Campaign / Bomb Handoff and Award Tests

;; Checks automatic bomb progression at the round-five continuation into round six. A helper places
;; an already qualified fight at that boundary, then advances the real campaign and bomb session.
;;
;; The tests verify that kick awards reach the guarded cumulative fight score and that completion
;; resumes fight seven. A two-human case checks separate red/white turns at one frozen bonus
;; difficulty, preventing participant changes from restarting progression or sharing score ownership.
;;
;; Run with raco test. These fixtures isolate campaign handoff behavior; bomb motion and contact edge
;; cases are covered by the bomb subsystem's own tests.

(require rackunit "fixtures.rkt" "../session.rkt" "../../bonus/bomb/session.rkt"
         "../../fight/state.rkt")

; enter-bomb! : campaign? -> void?
;   Positions a fight at the round-five continuation and verifies that its next service enters the
;   round-six bomb bonus.
(define (enter-bomb! c)
  (define f (campaign-fight c))
  (define r (fight-state-round f))
  (set-fight-round-number! r 5)
  (set-fight-round-bonus-counter! r 2)
  (set-fight-round-next-bonus-bomb?! r #t)
  (set-continuation! f)
  (check-eq? (campaign-service-transition (campaign-step! c neutral)) 'enter-bonus)
  (check-eq? (campaign-bonus-kind c) 'bomb)
  (check-equal? (campaign-round-number c) 6))

(test-case "Bomb kicks reach the guarded campaign score and fight 7"
  (define c (make-campaign-session bank masks #:sound? #f))
  (enter-bomb! c)
  (define prior-fight (campaign-fight c))
  (for ([tick (in-range 5000)] #:break (eq? (campaign-phase c) 'fight))
    (campaign-step! c
                    (vector (cond [(< tick 150) 15]
                                  [(< tick 186) 11]
                                  [else (if (< (modulo tick 20) 12) 13 15)])
                            15)))
  (check-eq? (campaign-fight c) prior-fight)
  (check-eq? (campaign-phase c) 'fight)
  (check-equal? (campaign-round-number c) 7)
  (check-eq? (bonus-summary-played-kind (campaign-last-bonus c)) 'bomb)
  (check-equal? (bomb-turn-summary-kicks
                 (car (bonus-summary-turns (campaign-last-bonus c)))) 3)
  (check-equal? (fighter-total-score (vector-ref (fight-state-fighters
                                                  prior-fight) 0)) #x0300)
  (check-equal? (campaign-ball-difficulty c) 0)
  (check-equal? (campaign-bomb-difficulty c) 1))

(test-case "Red and white take separate bomb turns at one difficulty"
  (define c (make-campaign-session bank masks #:humans '(1 1 0) #:sound? #f))
  (enter-bomb! c)
  (check-equal? (campaign-participant c) 1)
  (define red (campaign-bonus-session c))
  (define transition
    (for/first ([tick (in-range 5000)]
                #:do [(define event (campaign-step! c neutral))]
                #:when (eq? (campaign-service-transition event) 'next-turn)) event))
  (check-not-false transition)
  (check-equal? (campaign-participant c) 0)
  (define white (campaign-bonus-session c))
  (check-not-eq? red white)
  (check-equal? (bomb-session-difficulty white) 0)
  (check-equal? (bomb-session-rng-state white) (bomb-session-rng-state red))
  (run-until! c (lambda () (eq? (campaign-phase c) 'fight)) 5000)
  (check-equal? (map bomb-turn-summary-slot
                     (bonus-summary-turns (campaign-last-bonus c))) '(1 0))
  (check-equal? (campaign-bomb-difficulty c) 1))
