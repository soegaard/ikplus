#lang racket/base

;;; Christmas / Gameplay Independence Replays

;; Runs matching seeded campaigns with Christmas mode on and off to prove that decoration does not
;; alter combat, bonus progression or scenery scheduling. Each fixture pairs campaign state with
;; independent Christmas, scenery, water and foam models.
;;
;; A fixed seed-49 input sequence reaches both bonus games. Services advance theme time alongside the
;; campaign, and comparisons deliberately omit decorative fields while retaining gameplay/scenery
;; diagnostics. Rendering hats and toggling the theme therefore cannot hide changes in random draws,
;; score, contacts or turn ordering.
;;
;; Run with raco test. These deterministic replays validate cosmetic isolation beyond the pixel-level
;; checks in presentation-tests.rkt.

(require rackunit
         "../assets.rkt" "../state.rkt"
         "../../scenery/ambient.rkt" "../../scenery/background.rkt"
         "../../scenery/water.rkt" "../../scenery/foam.rkt" "../../scenery/session.rkt"
         "../../campaign/session.rkt" "../../fight/bank.rkt"
         "../../fight/composite.rkt" "../../fight/session.rkt"
         "../../bonus/ball/world.rkt" "../../bonus/ball/session.rkt"
         "../../bonus/ball/collision.rkt" "../../bonus/bomb/session.rkt")

; bank : fight-bank?
;   Original fighter artwork and tables used to compare normal and Christmas presentation.
(define bank (load-fight-bank))

; hats : (vectorof (or/c #f hat-patch?))
;   Per-pose Santa-hat placements loaded from the packaged Christmas artwork.
(define hats (christmas-art-hats (load-christmas-art)))

; masks : masks?
;   Original visible collision coverage, shared by themed and unthemed replay sessions.
(define masks (load-visible-collision-masks))

(struct run (campaign christmas scenery water foam) #:transparent)
;; campaign : campaign?
;;   Seeded fight-and-bonus progression whose behavior is compared with Christmas mode on and off.
;; christmas : christmas-state?
;;   Independent seasonal activation and weather state advanced alongside the campaign.
;; scenery : scenery-world?
;;   Scenery scheduler included in the determinism comparison.
;; water : water-world?
;;   Reflection and shoreline wave state serviced by the fixture's scenery scheduler.
;; foam : foam-world?
;;   Foam stream state serviced by the fixture's scenery scheduler.

; make-run : boolean? -> run?
;   Creates matching seed-49 campaign and scenery fixtures with the requested Christmas setting.
(define (make-run festive?)
  (run (make-campaign-session bank masks #:seed 49)
       (make-christmas-state festive?)
       (make-scenery-world (make-background-world) (make-ambient-world))
       (make-water-world) (make-foam-world)))

; step! : run? (vectorof (integer-in 0 31)) -> campaign-service?
;   Advances decoration and campaign once, servicing scenery with the campaign's original timing
;   context.
(define (step! r codes)
  (christmas-step! (run-christmas r))
  (campaign-step! (run-campaign r) codes
                  #:scenery-step!
                  (lambda (context)
                    (scenery-service! (run-scenery r) context (run-water r) (run-foam r)))))

; model-view : run? -> (listof (or/c list? #f fight-contact? bonus-summary?
;     exact-nonnegative-integer?))
;   Extracts gameplay and scenery diagnostics while excluding decorative state, so theme changes
;   cannot mask simulation differences.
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

; fight-code : exact-nonnegative-integer? -> (integer-in 0 31)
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
