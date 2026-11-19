#lang racket/base

;;; Campaign / End-to-End Input Replay

;; Replays a fixed seed-49 fight strategy through qualification and alternating ball/bomb bonuses to
;; round seven. Unlike boundary fixtures, the fight inputs must earn the progression through normal
;; move and contact processing.
;;
;; The same logical button sequence is fed as keyboard events or NES30 observations. Replay variants
;; change service batching and the frequency of presentation reads while recording transitions and
;; score awards. Equivalent results establish that input source and repaint frequency do not consume
;; gameplay time or entropy differently.
;;
;; Run with raco test. The replay is headless and uses injected input fixtures instead of native
;; devices.

(require rackunit "fixtures.rkt" "../session.rkt" "../../fight/state.rkt"
         "../../bonus/bomb/session.rkt"
         "../../input/actions.rkt" "../../input/profiles.rkt" "../../input/state.rkt"
         "../../input/tests/fixtures.rkt")

;; Seed 49, speed NORMAL, white fighter. Open with a bow, walk forward,
;; then make repeated down-right shin-kick requests. This is an input-only
;; replay: no round, score, time, collision, or ball state is injected.

; fight-buttons : exact-nonnegative-integer? -> exact-nonnegative-integer?
;   Seed 49, speed NORMAL, white fighter.
(define (fight-buttons tick)
  (cond [(< tick 76) 0] [(< tick 190) pad-right]
        [(< (modulo tick 35) 23) (bitwise-ior pad-down pad-right)] [else 0]))

; replay : (or/c 'keyboard 'controller) exact-positive-integer? boolean? -> (values (listof list?)
;     (listof list?) fight-display?)
;   Replays fixed fight inputs through round seven, collecting bonus transitions and awards while
;   varying input source, batching and view reads.
(define (replay source batch-size read-views?)
  (define c (make-campaign-session bank masks #:seed 49))
  (define input (make-game-input))
  (define feed (make-input-feed input source))
  (define bout-tick 0)
  (define visited '())
  (define awards '())
  (define (record kind detail)
    (when (eq? kind 'campaign-award)
      (set! awards (cons detail awards))))
  (define round (fight-state-round (campaign-fight c)))
  (let loop ()
    (unless (and (= (fight-round-number round) 7) (eq? (campaign-phase c) 'fight))
      (when (>= (campaign-tick c) 12000)
        (fail-check (format "controller replay stalled: ~s" (campaign-diagnostics c))))
      (define revision (campaign-revision c))
      (for ([i (in-range batch-size)] #:break (not (= revision (campaign-revision c))))
        (feed (if (eq? (campaign-phase c) 'fight) (fight-buttons bout-tick) 0))
        (define code (controls-fight-code (game-input-controls input)))
        (set! bout-tick (add1 bout-tick))
        (define prev-round (fight-round-number round))
        (define result (campaign-step! c (vector code 15) #:trace record))
        (when (campaign-service-transition result) (game-input-consume! input))
        (define next-round (fight-round-number round))
        (unless (= prev-round next-round)
          (set! bout-tick 0)
          (set! visited
                (cons (list next-round (campaign-service-transition result)
                            (campaign-tick c) (totals c)
                            (and (eq? (campaign-service-transition result) 'resume-fight)
                                 (campaign-last-bonus c)))
                      visited))))
      (when read-views?
        (check-equal? (campaign-view c) (campaign-view c)))
      (loop)))
  (values (reverse visited) (reverse awards) (campaign-view c)))

(test-case "Controller replay alternates ball and bomb bonuses and carries their awards"
  (define-values (visits awards final) (replay 'keyboard 1 #f))
  (define (visit round) (assoc round visits))
  (check-equal? (map car visits) '(2 3 4 5 6 7))
  (check-equal? (visit 3) '(3 enter-bonus 3420 (#x2700 0 #x1300) #f))
  (check-equal? (visit 4)
                (list 4 'resume-fight 4314 '(#x3100 0 #x1300)
                      (bonus-summary 3 'ball 'ball 0 (list (turn-summary 0 'hit 6
                                                                         4 400 #f)))))
  (check-equal? (visit 6) '(6 enter-bonus 7544 (#x6500 #x0800 #x2700) #f))
  (check-equal? (visit 7)
                (list 7 'resume-fight 8949 '(#x6500 #x0800 #x2700)
                      (bonus-summary 6 'bomb 'bomb 0
                                     (list (bomb-turn-summary 0 'hit 6 0 0 #f)))))
  (check-equal? (length awards) 4)
  (define-values (batched-visits batched-awards batched-final) (replay 'controller 5 #t))
  (check-equal? batched-visits visits)
  (check-equal? batched-awards awards)
  (check-equal? batched-final final))
