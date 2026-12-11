#lang racket/base

;;; High Scores / Solo Qualification Handoff

;; Checks which completed campaigns may submit a Top 50 candidate. Fixtures use real campaign/fight
;; state and the original default table, placing progression at completion while retaining the
;; initial roster identity.
;;
;; The solo case verifies that the original human still owns the score after result processing clears
;; live human flags. Multiplayer and demo cases must not emit an eligible solo match-over handoff; a
;; zero-human caller receives the browse-only demo completion instead.
;;
;; Run with raco test. These tests protect the campaign-to-score boundary independently of initials
;; editing or disk persistence.

(require rackunit "../bank.rkt" "../session.rkt" "../table.rkt"
         "../../campaign/session.rkt" "../../campaign/tests/fixtures.rkt"
         "../../fight/state.rkt" "../../fight/session.rkt")

; defaults : (vectorof score-row?)
;   Original Top-50 table used as the baseline for qualification, entry or persistence checks.
(define defaults (make-default-highscore-table (load-highscore-bank)))

(test-case
  "An ordinary solo campaign accumulates fight and bonus points and qualifies once on elimination"
  (define c (make-campaign-session bank masks #:seed 49 #:sound? #f))
  (define f (campaign-fight c))
  (define round (fight-state-round f))
  (define bout-tick 0)
  (define visits '())
  (define over
    (for/fold ([over #f]) ([_ (in-range 18000)] #:break over)
      (define previous-round (fight-round-number round))
      (define move
        (cond [(or (not (eq? (campaign-phase c) 'fight)) (>= previous-round 7)) #x0f]
              [(< bout-tick 76) #x0f]
              [(< bout-tick 190) #x07]
              [(< (modulo bout-tick 35) 23) #x05]
              [else #x0f]))
      (set! bout-tick (add1 bout-tick))
      (define state (campaign-step! c (vector move #x0f)))
      (define transition (campaign-service-transition state))
      (unless (= previous-round (fight-round-number round)) (set! bout-tick 0))
      (when (eq? transition 'resume-fight)
        (set! visits (cons (campaign-round-number c) visits)))
      (and (campaign-match-over? transition) transition)))
  (check-not-false over)
  (check-equal? (reverse visits) '(4 7))
  (check-equal? (campaign-match-over-slot over) 0)
  (check-equal? (campaign-match-over-total over) #x6500)
  (check-equal? (campaign-match-over-total over) (fighter-total-score (fighter-at f 0)))
  (check-eq? (campaign-phase c) 'finished)
  (for ([_ (in-range 20)])
    (check-false (campaign-service-transition (campaign-step! c neutral))))
  (define presentation (campaign-match-over-presentation over))
  (campaign-reset! c)
  (check-not-equal? (campaign-match-over-generation over) (campaign-generation c))
  (define entry (make-highscore-entry defaults presentation "earned" 0
                                      (campaign-match-over-total over)))
  (check-eq? (initials-entry-outcome (highscore-session-entry entry)) 'qualified)
  (for ([_ (in-range 210)]) (highscore-step! entry #x0f))
  (check-eq? (highscore-session-phase entry) 'initials)
  (for ([code (in-list '(31 15 31 15))]) (highscore-step! entry code))
  (check-equal? (highscore-step! entry 31) (score-attempt "earned" #x65 #"\21\21\21")))

(test-case "The original solo roster owns the score after live human flags are cleared"
  (define c (make-campaign-session bank masks #:humans '(0 1 0)))
  (define f (campaign-fight c))
  (define r (fight-state-round f))
  (set-fighter-human! (fighter-at f 1) 0)
  (set-fighter-total-score! (fighter-at f 1) #x8900)
  (set-fighter-total-score! (fighter-at f 0) #x76500)
  (set-fight-round-phase! r 'match-over)
  (set-fight-round-hold! r 0)
  (set-fight-state-wait-count! f 10)
  (define over (campaign-service-transition (campaign-step! c neutral)))
  (check-true (campaign-match-over? over))
  (check-equal? (campaign-match-over-slot over) 1)
  (check-equal? (campaign-match-over-total over) #x8900))

(test-case "A multiplayer or demo model cannot produce an eligible match-over handoff"
  (for ([roster '((1 1 0) (1 1 1) (0 0 0))] [rules '(local local retail)])
    (define c (make-campaign-session bank masks #:humans roster #:rules rules))
    (define f (campaign-fight c))
    (set-fight-round-phase! (fight-state-round f) 'match-over)
    (set-fight-state-wait-count! f 10)
    (check-false (campaign-service-transition (campaign-step! c '#(15 15 15))))))

(test-case "A zero-human campaign caller receives the browse-only demo completion"
  (define c (make-campaign-session bank masks #:humans '(0 0 0) #:sound? #f))
  (define result
    (for/or ([_ (in-range 2200)])
      (campaign-service-transition (campaign-step! c '#(15 15 15)))))
  (check-true (fight-demo-finished? result))
  (check-false (campaign-service-transition (campaign-step! c '#(15 15 15)))))
