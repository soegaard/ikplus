#lang racket/base

(require rackunit
         "../assets.rkt" "../state.rkt"
         "../../ambient-animations.rkt" "../../background-animations.rkt"
         "../../water-animations.rkt" "../../foam-animations.rkt" "../../scenery/session.rkt"
         "../../campaign/session.rkt" "../../fight/bank.rkt"
         "../../fight/composite.rkt" "../../fight/session.rkt"
         "../../physics/ikplus-ball-core.rkt" "../../physics/ikplus-bonus-session.rkt"
         "../../physics/ikplus-shield-collision.rkt" "../../bomb/session.rkt")

(define bank (load-fight-bank))
(define hats (christmas-art-hats (load-christmas-art)))
(define masks (load-visible-collision-masks))

(struct run (campaign christmas scenery water foam) #:transparent)

(define (make-run festive?)
  (run (make-campaign-session bank masks #:seed 49)
       (make-christmas-state festive?)
       (make-scenery-world (make-background-world) (make-ambient-world))
       (make-water-world) (make-foam-world)))

(define (step! r codes)
  (christmas-step! (run-christmas r))
  (campaign-step! (run-campaign r) codes
                  #:scenery-step!
                  (lambda (context)
                    (scenery-service! (run-scenery r) context (run-water r) (run-foam r)))))

(define (model-view r)
  (define c (run-campaign r))
  (define s (run-scenery r))
  (define session (campaign-bonus-session c))
  (list (campaign-diagnostics c) (fight-session-diagnostics (campaign-fight c))
        (fight-last-contact (campaign-fight c)) (campaign-last-bonus c)
        (case (campaign-bonus-kind c)
          [(ball) (world-snapshot (bonus-session-world session))]
          [(bomb) (list (bomb-session-phase session) (bomb-session-points session)
                        (bomb-session-revision session))]
          [else #f])
        (scenery-world-tick s) (scenery-world-event s) (scenery-world-seed s) (scenery-world-draws s)))

;; Seed 49 and this input sequence play through both bonuses. The same
;; opening is used by the campaign's keyboard/controller replay.
(define (fight-code tick)
  (cond [(< tick 76) 15] [(< tick 190) 7]
        [(< (modulo tick 35) 23) 5] [else 15]))

(test-case "Themed drawing leaves the original fight, ball, bomb, scenery, and sound replay unchanged"
  (define regular (make-run #f))
  (define festive (make-run #t))
  (define c (run-campaign festive))
  (define pixels (make-bytes (* 320 200)))
  (define visited '())
  (define bout-tick 0)
  (for ([i (in-range 12000)]
        #:break (and (= (campaign-round-number c) 7) (eq? (campaign-phase c) 'fight)))
    (define round (campaign-round-number c))
    (define kind (campaign-bonus-kind c))
    (define code (vector (if (eq? (campaign-phase c) 'fight) (fight-code bout-tick) 15) 15))
    (define a (step! regular code))
    (define b (step! festive code))
    (unless (and (equal? a b) (equal? (model-view regular) (model-view festive)))
      (fail-check (format "campaign diverged on service ~a" i)))
    (when (and kind (not (memq kind visited))) (set! visited (cons kind visited)))
    (set! bout-tick (if (= round (campaign-round-number c)) (add1 bout-tick) 0))
    (when (zero? (modulo i 137))
      (define before (christmas-snapshot (run-christmas festive)))
      (compose-fight-indices! bank (campaign-view c) pixels #:hats hats)
      (christmas-snowfall (christmas-view-weather-tick before))
      (compose-fight-indices! bank (campaign-view c) pixels #:hats hats)
      (check-equal? (christmas-snapshot (run-christmas festive)) before)
      (check-equal? (campaign-view (run-campaign regular)) (campaign-view c))))
  (check-equal? (reverse visited) '(ball bomb))
  (check-equal? (campaign-round-number c) 7)
  (check-eq? (campaign-phase c) 'fight)
  (check-equal? (christmas-view-weather-tick (christmas-snapshot (run-christmas festive)))
                (campaign-tick c)))
