#lang racket/base

;;; Campaign / All-Human Turn Ownership Tests

;; Exercises two- and three-player campaign progression with persistent local-human rules. Three-slot
;; control vectors and bounded stepping helpers carry the campaign through repeated fights and both
;; bonus kinds.
;;
;; Assertions verify that every human receives a distinct turn through round nine, input targets the
;; active participant and earned awards affect only that slot. Additional cases deliver duplicate
;; awards and retain old handoffs across restart to ensure blue's score is protected by the same
;; sequence/token checks as white and red.
;;
;; Run with raco test. Original banks and restricted boundary fixtures make long progression paths
;; practical without replacing the award or transition implementations.

(require rackunit racket/list "fixtures.rkt" "../session.rkt"
         "../../game/players.rkt" "../../fight/session.rkt" "../../fight/state.rkt"
         "../../bonus/ball/world.rkt" "../../bonus/ball/session.rkt"
         "../../bonus/ball/shield.rkt" "../../bonus/bomb/actor.rkt" "../../bonus/bomb/session.rkt"
         (only-in (submod "../../bonus/bomb/session.rkt" test-support) set-bomb-session-spawned!)
         (only-in "../../game/number.rkt" bcd->integer))

; neutral3 : (vectorof (integer-in 0 31))
;   Active-low neutral control codes for all three local human slots.
(define neutral3 '#(15 15 15))

; run-until3! : campaign? (-> any/c) [exact-nonnegative-integer?] -> exact-nonnegative-integer?
;   Advances a three-human campaign with neutral inputs until the predicate succeeds or the bounded
;   fixture fails.
(define (run-until3! c done? [limit 1800])
  (run-until! c done? limit (lambda (_) neutral3)))

(test-case "Every local player gets separate ball and bomb turns through round 9"
  (for ([count '(2 3)])
    (define humans (player-roster count))
    (define c (make-campaign-session bank masks #:rules 'local #:humans humans
                                     #:sound? #f))
    (define f (campaign-fight c))
    (define expected-slots (range count))
    (define r (fight-state-round f))
    (define scores (make-vector 3 0))
    (for ([round (in-range 1 10)] [kind '(fight fight ball fight fight bomb fight
                                                fight ball)])
      (check-equal? (campaign-round-number c) round)
      (cond
        [(eq? kind 'fight)
         (check-eq? (campaign-phase c) 'fight)
         ;; The six-point ending runs the normal results and continuation.
         ;; Blue wins, even in the two-human mode where Blue is the computer.
         (set-fighter-points! (fighter-at f 2) 6)
         (set-fight-round-time! r 0)
         (run-until3! c (lambda () (> (campaign-round-number c) round)))]
        [else
         (check-eq? (campaign-bonus-kind c) kind)
         (define pending (fight-bonus-pending f))
         (check-equal? (fight-bonus-handoff-human-slots pending) expected-slots)
         (define difficulty (if (= round 9) 1 0))
         (for ([slot (in-list expected-slots)])
           (check-equal? (campaign-participant c) slot)
           (define session (campaign-bonus-session c))
           (define input (make-vector 3 11))
           (vector-set! input slot (if (eq? kind 'ball) 7 13))
           (cond
             [(eq? kind 'ball)
              (check-equal? (world-difficulty (bonus-world c)) difficulty)
              (campaign-step! c input)
              (check-equal? (shield-state (bonus-session-defender session)) 5)
              (run-until3! c (lambda () (eq? (campaign-phase c) 'bonus-play)))
              (set-world-spawned! (bonus-world c) 64)
              (if (= slot 1)
                  (set-world-hit?! (bonus-world c) #t)
                  (set-world-stopped?! (bonus-world c) #t))]
             [else
              (check-equal? (bomb-session-difficulty session) difficulty)
              (for ([_ (in-range 12)]) (campaign-step! c input))
              (define actor (bomb-actor-fighter (bomb-session-actor session)))
              (check-equal? (fighter-slot actor) slot)
              (check-equal? (fighter-last-request actor) 5
                            "only the active player's Down is used")
              (set-bomb-session-spawned! session 32)])
           (unless (and (eq? kind 'ball) (= slot 1))
             (vector-set! scores slot (+ 5000 (vector-ref scores slot))))
           (run-until3! c (lambda () (not (eq? (campaign-bonus-session c) session))))
           (check-equal? (map bcd->integer (totals c)) (vector->list scores)))
         (check-equal? (map (if (eq? kind 'ball) turn-summary-slot bomb-turn-summary-slot)
                            (bonus-summary-turns (campaign-last-bonus c)))
                       expected-slots)
         (check-equal? ((if (eq? kind 'ball) campaign-ball-difficulty
                            campaign-bomb-difficulty) c)
                       (add1 difficulty))
         (check-false (fight-accept-bonus-award! f (fight-bonus-handoff-token
                                                    pending) 0 1 #x50))])
      (check-equal? (for/vector ([a (in-vector (fight-state-fighters f))]) (fighter-human
                                                                            a)) humans))
    (check-equal? (campaign-round-number c) #x10)))

(test-case "Blue awards ignore duplicates and cannot cross a campaign restart"
  (define c (make-campaign-session bank masks #:rules 'local #:humans '(1 1 1)))
  (define f (campaign-fight c))
  (set-fight-round-number! (fight-state-round f) 2)
  (set-fight-round-bonus-counter! (fight-state-round f) 2)
  (set-continuation! f)
  (campaign-step! c neutral3)
  (define token (fight-bonus-handoff-token (fight-bonus-pending f)))
  (check-true (fight-accept-bonus-award! f token 2 1 #x01))
  (check-false (fight-accept-bonus-award! f token 2 1 #x01))
  (check-equal? (totals c) '(0 0 #x0100))
  (define tick (campaign-tick c))
  (check-exn exn:fail:contract? (lambda () (campaign-step! c '#(15 15))))
  (check-equal? (campaign-tick c) tick)
  (campaign-reset! c)
  (check-equal? (totals c) '(0 0 0))
  (check-false (fight-accept-bonus-award! f token 2 2 #x50))
  (check-equal? (fight-hud-humans (fight-display-hud (campaign-view c))) '(1 1 1)))
