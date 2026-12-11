#lang racket/base

;;; Attract Mode / Model Integration Replays

;; Exercises the idle adapters with real title, fight and Top 50 assets and models. The fixture uses
;; the original default table in memory, avoiding persistent score writes during automatic
;; demonstrations.
;;
;; Cases check the title's exit visits and setup hold, the demo result delay and copied score
;; presentation, stale handoff rejection after takeover and the distinction between human restart
;; sounds and demo startup. A ten-cycle replay varies presentation-read frequency while comparing
;; transitions and evolving seeds.
;;
;; Run with raco test. These checks establish that the idle loop follows the models' timing and
;; changes its next demonstration seed without depending on GUI repaint cadence.

(require rackunit racket/list "../session.rkt" "../scenes.rkt"
         "../../tools/racket/attract-smoke.rkt"
         "../../title/bank.rkt" "../../title/model.rkt"
         "../../fight/bank.rkt" "../../fight/session.rkt" "../../fight/state.rkt"
         "../../fight/random.rkt" "../../audio/protocol.rkt"
         "../../highscore/bank.rkt" "../../highscore/session.rkt" "../../highscore/table.rkt")

; fight-bank : fight-bank?
;   Original fighter data used to simulate the computer-fight portion of the idle loop.
(define fight-bank (load-fight-bank))

; table : (vectorof score-row?)
;   Original Top-50 defaults used by the idle browser without persistent storage.
(define table (make-default-highscore-table (load-highscore-bank)))

(test-case "The title serves all 19 exit visits and waits if setup owns the screen"
  (define attr (make-attract-session #x1988))
  (define title (make-title-state (load-title-bank)))
  (for ([_ (in-range 2866)])
    (check-false (attract-title-step! attr title)))
  (check-true (title-finished? title))
  (title-reset! title)
  (attract-activate! attr)
  (for ([_ (in-range 2865)])
    (check-false (attract-title-step! attr title)))
  (check-equal? (title-state-exit-visits title) 18)
  (check-eq? (attract-title-step! attr title) 'begin-demo)
  (check-equal? (title-state-exit-visits title) 19)
  (check-false (attract-title-step! attr title)))

(test-case "The original demo result hold leads to a browse-only copy of the fight"
  (define attr (make-attract-session #x1988))
  (attract-activate! attr #:demo? #t)
  (define fight (make-attract-fight attr fight-bank 2 #f))
  (define round (fight-state-round fight))
  (define scenery-ticks 0)
  (define (scenery!) (set! scenery-ticks (add1 scenery-ticks)))
  (define (step!)
    (define-values (_ transition) (attract-fight-step! attr fight #:scenery-step!
                                                       scenery!))
    transition)
  (check-equal? (fight-hud-humans (fight-display-hud (fight-presented-frame
                                                      fight))) '(0 0 0))
  (check-equal? (fight-round-number round) 1)
  (check-equal? (fight-round-difficulty round) 1)
  (define phases
    (for/list ([_ (in-range 1880)] #:do [(define before (fight-round-phase round))
                                         (check-false (step!))]
                                   #:unless (eq? before (fight-round-phase round)))
      (list (fight-round-phase round) (fight-state-tick fight))))
  (check-equal? phases '((recover 1580) (announce 1680) (final-hold 1830)
                                        (demo-exit 1880)))
  (check-equal? (fight-round-hold round) 20)
  (check-equal? (fight-round-aux-ticks round) 15)
  (check-equal? (fight-round-aux-id round) 0)
  (check-false (fight-round-message round))
  (for ([_ (in-range 15)]) (check-false (step!)))
  (check-equal? (fight-round-aux-ticks round) 0)
  (for ([_ (in-range 4)]) (check-false (step!)))
  (check-eq? (step!) 'begin-score-browser)
  (check-equal? (fight-state-tick fight) 1900)
  (check-equal? scenery-ticks 1900)
  (check-eq? (fight-round-phase round) 'demo-finished)
  (check-false (fight-bonus-pending fight))
  (define original (fight-session-diagnostics fight))
  (define ending-seed (random-state (fight-state-random fight)))
  (define pending (capture-attract-score attr fight))
  (define browser (make-attract-browser attr pending table))
  (define browse-fight (highscore-session-fight browser))
  (check-not-eq? browse-fight fight)
  (check-equal? (fight-speed browse-fight) (fight-speed fight))
  (check-equal? (highscore-session-master browser) (bitwise-and
                                                    (fight-state-master fight) 15))
  (define rng (make-fight-random ending-seed))
  (void (random-byte! rng)) ; browser layer selection
  (check-equal? (random-state (fight-state-random browse-fight)) (random-state rng))
  (for ([slot '(1 2)])
    (check-equal? (fighter-x (fighter-at browse-fight slot)) (fighter-x
                                                              (fighter-at fight slot)))
    (check-equal? (fighter-facing (fighter-at browse-fight slot)) (fighter-facing
                                                                   (fighter-at
                                                                    fight slot))))
  (check-equal? (fighter-pose (fighter-at browse-fight 0)) #x3f)
  (check-false (highscore-session-entry browser))
  (check-false (highscore-view-border-ticks (highscore-presented-view browser)))
  (check-equal? (highscore-session-first-row browser) 49)
  (for ([_ (in-range 1270)]) (check-false (attract-browser-step! attr browser #f)))
  (check-eq? (attract-browser-step! attr browser #f) 'begin-title)
  (check-equal? (highscore-session-displayed-row browser) 0)
  (check-eq? (highscore-session-table browser) table)
  (check-false (highscore-finalize! browser))
  (check-equal? (fight-session-diagnostics fight) original)
  (check-equal? (random-state (fight-state-random fight)) ending-seed)
  (check-equal? (attract-session-seed attr) (random-state (fight-state-random
                                                           browse-fight)))
  (check-false (make-attract-browser attr pending table))
  (check-false (attract-browser-step! attr browser #f)))

(test-case "A pending table load cannot install a demo browser after a takeover"
  (define attr (make-attract-session #x1988))
  (attract-activate! attr #:demo? #t)
  (define fight (make-attract-fight attr fight-bank 2 #f))
  (define transition
    (for/or ([_ (in-range 2500)])
      (define-values (_ transition) (attract-fight-step! attr fight))
      transition))
  (check-eq? transition 'begin-score-browser)
  (define pending (capture-attract-score attr fight))
  (attract-cancel! attr)
  (attract-activate! attr)
  (check-false (make-attract-browser attr pending table)))

(test-case "The human restart sound remains available and the demo begins without it"
  (define attr (make-attract-session 1988))
  (define fight (make-attract-fight attr fight-bank 2 #t))
  (define-values (intent transition) (attract-fight-step! attr fight))
  (check-false intent)
  (check-false transition)
  (define human (make-fight-session fight-bank))
  (check-equal? (effect-intent-id (fight-step-intent (fight-service-step! human '#(15 15
                                                                                      15)))) #x0f)
  (fight-set-sound! fight #f)
  (check-false (fight-sound-state-enabled? (fight-state-sound fight)))
  (fight-set-sound! fight #t)
  (check-true (fight-sound-state-enabled? (fight-state-sound fight))))

(test-case "Ten consecutive loops vary the seed and follow the same path with sparse frame reads"
  (define log (replay-idle-loop 10))
  (check-equal? (replay-idle-loop 10 #:sample-frames? #t) log)
  (define entered (filter (lambda (e) (eq? (attract-event-kind e) 'attract-scene)) log))
  (check-equal? (map attract-event-scene entered)
                (cons 'title (append* (make-list 10 '(fight highscores title)))))
  (define demo-seeds
    (for/list ([event (in-list entered)] #:when (eq? (attract-event-phase event) 'demo))
      (attract-event-seed event)))
  (check-equal? (first demo-seeds) #x1988)
  (check-equal? (length (remove-duplicates demo-seeds)) 10)
  (check-equal? (attract-event-cycles (last entered)) 10))
