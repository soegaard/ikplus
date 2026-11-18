#lang racket/base

;;; Christmas / Tests / Replay Tests
;; Deterministic seasonal input and state replays.

(require rackunit
         "../assets.rkt" "../state.rkt"
         "../../scenery/ambient.rkt" "../../scenery/background.rkt"
         "../../scenery/water.rkt" "../../scenery/foam.rkt" "../../scenery/session.rkt"
         "../../campaign/session.rkt" "../../fight/bank.rkt"
         "../../fight/composite.rkt" "../../fight/session.rkt"
         "../../bonus/ball/world.rkt" "../../bonus/ball/session.rkt"
         "../../bonus/ball/collision.rkt" "../../bonus/bomb/session.rkt")

; bank : any/c
;   Provides the bank fixture used by the checks below.
(define bank (load-fight-bank))

; hats : any/c
;   Provides the hats fixture used by the checks below.
(define hats (christmas-art-hats (load-christmas-art)))

; masks : any/c
;   Provides the masks fixture used by the checks below.
(define masks (load-visible-collision-masks))

(struct run (campaign christmas scenery water foam) #:transparent)
;; campaign : campaign?
;;   Campaign retained by the run record.
;; christmas : christmas-state?
;;   Christmas retained by the run record.
;; scenery : scenery-world?
;;   Scenery retained by the run record.
;; water : water-world?
;;   Water retained by the run record.
;; foam : foam-world?
;;   Foam retained by the run record.

; make-run : boolean? -> run?
;   Exercises make run using the explicit fixtures or arguments supplied by this check.
(define (make-run festive?)
  (run (make-campaign-session bank masks #:seed 49)
       (make-christmas-state festive?)
       (make-scenery-world (make-background-world) (make-ambient-world))
       (make-water-world) (make-foam-world)))

; step! : any/c any/c -> any/c
;   Exercises step using the explicit fixtures or arguments supplied by this check.
(define (step! r codes)
  (christmas-step! (run-christmas r))
  (campaign-step! (run-campaign r) codes
                  #:scenery-step!
                  (lambda (context)
                    (scenery-service! (run-scenery r) context (run-water r) (run-foam r)))))

; model-view : any/c -> list?
;   Exercises model view using the explicit fixtures or arguments supplied by this check.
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
        (scenery-world-tick s) (scenery-world-event s) (scenery-world-seed s)
        (scenery-world-draws s)))

;; Seed 49 and this input sequence play through both bonuses. The same
;; opening is used by the campaign's keyboard/controller replay.

; fight-code : any/c -> exact-integer?
;   Seed 49 and this input sequence play through both bonuses.
(define (fight-code tick)
  (cond [(< tick 76) 15] [(< tick 190) 7]
        [(< (modulo tick 35) 23) 5] [else 15]))

(test-case
  "Themed drawing leaves the original fight, ball, bomb, scenery, and sound replay unchanged"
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
