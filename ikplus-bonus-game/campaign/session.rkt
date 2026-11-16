#lang racket/base

(require "presentation.rkt"
         "../bomb/bank.rkt" "../bomb/session.rkt"
         "../audio/protocol.rkt"
         "../fight/messages.rkt"
         "../fight/session.rkt"
         "../fight/state.rkt"
         "../game/players.rkt"
         "../game/service-context.rkt"
         "../physics/ikplus-ball-core.rkt"
         "../physics/ikplus-bonus-score.rkt"
         "../physics/ikplus-bonus-session.rkt"
         "../physics/ikplus-sound.rkt"
         "../title/random.rkt")

(provide make-campaign-session campaign-reset! campaign-abort! campaign-set-sound!
         campaign-step! campaign-view campaign-fight campaign-generation campaign-revision
         campaign-tick campaign-master campaign-round-number campaign-ball-difficulty campaign-bomb-difficulty
         campaign-bonus-kind campaign-phase campaign-hold
         campaign-bonus-session campaign-participant campaign-last-bonus
         campaign-diagnostics (struct-out campaign-service)
         (struct-out bonus-summary) (struct-out turn-summary) (struct-out campaign-match-over))

(struct campaign (fight masks seed sound? generation revision tick master ball-difficulty
                        rng distance message-rng run last-bonus aborted?
                        bomb-bank bomb-difficulty bomb-rng bomb-slots) #:mutable)
(struct ball-run (handoff difficulty sound remaining turn phase hold speaker speaker-view results)
  #:mutable)
(struct bomb-run (handoff difficulty remaining turn phase hold results) #:mutable)
(struct turn (slot serial started-tick session) #:transparent)
(struct turn-summary (slot outcome spawned deflections points completion?) #:transparent)
(struct bonus-summary (round nominal-kind played-kind difficulty turns) #:transparent)
(struct campaign-service (intent transition) #:transparent)
(struct campaign-match-over (generation slot total presentation) #:transparent)

(define (bonus-seed seed) (bitwise-xor seed #x42414c4c))
(define (bomb-seed seed) (bitwise-xor seed #x424f4d42))
(define (message-seed seed) (bitwise-xor seed #x4d534747))

(define (make-campaign-session bank masks #:seed [seed #x1988] #:humans [humans '(1 0 0)]
                               #:rules [rules 'retail]
                               #:speed [speed 2] #:sound? [sound? #t] #:master [master 0]
                               #:bomb-bank [bomb-bank (load-bomb-bank)])
  ;; Fight audio is still modeled when desktop output is muted, so its RNG
  ;; consumption (including the two draws for effect pitch) stays identical.
  (define fight (make-fight-session bank #:seed seed #:humans humans #:rules rules #:speed speed))
  (set-fight-state-master! fight (bitwise-and master #xff))
  (campaign fight masks seed sound? 1 0 0 (bitwise-and master #xff) 0 (bonus-seed seed) 0
            (make-title-random (message-seed seed)) #f #f #f
            bomb-bank 0 (bomb-seed seed) #f))

(define (bump-revision! c)
  (set-campaign-revision! c (add1 (campaign-revision c))))

(define (campaign-abort! c)
  (when (campaign-bonus-session c)
    (if (ball-run? (campaign-run c))
        (bonus-clear-presentation! (campaign-bonus-session c))
        (bomb-abort! (campaign-bonus-session c))))
  (fight-cancel-bonus! (campaign-fight c))
  (set-campaign-run! c #f)
  (set-campaign-last-bonus! c #f)
  (set-campaign-aborted?! c #t)
  (set-campaign-generation! c (add1 (campaign-generation c)))
  (bump-revision! c))

(define (campaign-reset! c)
  (campaign-abort! c)
  (fight-reset! (campaign-fight c))
  (set-campaign-aborted?! c #f)
  (set-campaign-tick! c 0)
  (set-campaign-master! c 0)
  (set-campaign-ball-difficulty! c 0)
  (set-campaign-bomb-difficulty! c 0)
  (set-campaign-bomb-rng! c (bomb-seed (campaign-seed c)))
  (set-campaign-bomb-slots! c #f)
  (set-campaign-rng! c (bonus-seed (campaign-seed c)))
  (set-campaign-distance! c 0)
  (random-reset! (campaign-message-rng c)))

(define (campaign-set-sound! c enabled?)
  (set-campaign-sound?! c enabled?)
  (define run (campaign-run c))
  (when run
    (sound-set-enabled!
     (if (ball-run? run) (ball-run-sound run)
         (bomb-session-sound (turn-session (bomb-run-turn run)))) enabled?)))

(define (active-turn c)
  (and (campaign-run c)
       ((if (ball-run? (campaign-run c)) ball-run-turn bomb-run-turn) (campaign-run c))))

(define (campaign-bonus-kind c)
  (define run (campaign-run c))
  (and run (if (ball-run? run) 'ball 'bomb)))

(define (campaign-bonus-session c)
  (and (active-turn c) (turn-session (active-turn c))))

(define (campaign-participant c)
  (and (active-turn c) (turn-slot (active-turn c))))

(define (campaign-round-number c)
  (fight-round-number (fight-state-round (campaign-fight c))))

(define (campaign-phase c)
  (cond [(campaign-aborted? c) 'aborted]
        [(campaign-run c)
         => (lambda (run)
              (if (ball-run? run) (ball-run-phase run)
                  (if (eq? (bomb-run-phase run) 'play)
                      (bomb-session-phase (turn-session (bomb-run-turn run)))
                      (bomb-run-phase run))))]
        [else (fight-round-phase (fight-state-round (campaign-fight c)))]))

(define (campaign-hold c)
  (and (campaign-run c)
       (if (ball-run? (campaign-run c)) (ball-run-hold (campaign-run c))
           (if (eq? (bomb-run-phase (campaign-run c)) 'play)
               (bomb-session-hold (campaign-bonus-session c))
               (bomb-run-hold (campaign-run c))))))

(define (campaign-diagnostics c)
  (define f (campaign-fight c))
  (define run (campaign-run c))
  (define handoff (and run (if (ball-run? run) (ball-run-handoff run) (bomb-run-handoff run))))
  (list (campaign-generation c) (campaign-tick c)
        (campaign-round-number c)
        (and handoff (fight-bonus-handoff-kind handoff))
        (campaign-bonus-kind c)
        (if (eq? (campaign-bonus-kind c) 'bomb)
            (campaign-bomb-difficulty c) (campaign-ball-difficulty c))
        (campaign-participant c) (campaign-phase c)
        (for/list ([s (in-vector (fight-state-fighters f))]) (fighter-total-score s))
        (campaign-ball-difficulty c) (campaign-bomb-difficulty c)))

(define (record! trace c kind [detail #f])
  (when trace (trace kind (append (campaign-diagnostics c) (list detail)))))

(define (phase! run phase services)
  (set-ball-run-phase! run phase)
  (set-ball-run-hold! run services))

(define (change-bonus-phase! c run phase services trace)
  (phase! run phase services)
  (record! trace c 'campaign-bonus-phase services))

(define (start-turn! c run)
  (define remaining (ball-run-remaining run))
  (define session
    (make-bonus-session (campaign-masks c) #:seed (campaign-rng c)
                        #:difficulty (ball-run-difficulty run)
                        #:spawn-distance (campaign-distance c)
                        #:sound-state (ball-run-sound run)))
  (set-ball-run-turn! run (turn (car remaining) (add1 (length (ball-run-results run)))
                                (campaign-tick c) session))
  (set-ball-run-remaining! run (cdr remaining))
  (set-ball-run-speaker! run (make-speaker))
  (phase! run 'bonus-intro 100)
  (bump-revision! c))

(define (start-bomb-turn! c run)
  (define remaining (bomb-run-remaining run))
  (define session
    (make-bomb-session (campaign-bomb-bank c) (fight-state-bank (campaign-fight c))
                       #:seed (campaign-bomb-rng c) #:difficulty (bomb-run-difficulty run)
                       #:participant (car remaining) #:master (campaign-master c)
                       #:sound? (campaign-sound? c)
                       #:slots (campaign-bomb-slots c)))
  (set-campaign-bomb-slots! c (bomb-session-slots session))
  (set-bomb-run-turn! run (turn (car remaining) (add1 (length (bomb-run-results run)))
                                (campaign-tick c) session))
  (set-bomb-run-remaining! run (cdr remaining))
  (set-bomb-run-phase! run 'play)
  (bump-revision! c))

(define (advance-message! c)
  (define run (campaign-run c))
  (define id (bonus-message-id (ball-run-phase run)))
  (set-ball-run-speaker-view!
   run (prepare-speaker-view! (ball-run-speaker run) (fight-state-bank (campaign-fight c))
                             (campaign-message-rng c)
                             (if id
                                 (bonus-bodies (ball-run-phase run) (campaign-participant c)
                                               (bonus-fighter (campaign-bonus-session c)))
                                 '())
                             id (campaign-tick c) 0)))

(define (campaign-view c)
  (define base (fight-presented-frame (campaign-fight c)))
  (define run (campaign-run c))
  (if (ball-run? run)
      (make-campaign-bonus-display
       (fight-display-hud base) (campaign-round-number c)
       (ball-run-phase run) (campaign-participant c) (bonus-fighter (campaign-bonus-session c))
       (ball-run-speaker-view run) (campaign-tick c) (turn-started-tick (ball-run-turn run)))
      base))

(define (start-bonus! c handoff trace)
  (define eligible (fight-bonus-handoff-human-slots handoff))
  (cond [(null? eligible)
         (record! trace c 'campaign-bonus-skipped (fight-bonus-handoff-kind handoff))
         (resume-fight! c handoff)
         (bump-revision! c)
         'resume-fight]
        [else
         (define run
           (if (eq? (fight-bonus-handoff-kind handoff) 'bomb)
               (bomb-run handoff (campaign-bomb-difficulty c) eligible #f #f 0 '())
               (ball-run handoff (campaign-ball-difficulty c)
                         (make-sound-state #:enabled? (campaign-sound? c)) eligible
                         #f #f 0 #f #f '())))
         (set-campaign-run! c run)
         (if (ball-run? run)
             (begin (start-turn! c run) (advance-message! c))
             (start-bomb-turn! c run))
         (record! trace c 'campaign-enter-bonus)
         'enter-bonus]))

(define (resume-fight! c handoff)
  (set-fight-state-master! (campaign-fight c) (campaign-master c))
  (unless (fight-resume-after-bonus! (campaign-fight c) (fight-bonus-handoff-token handoff))
    (error 'campaign-step! "cannot resume a fight without its active bonus handoff")))

(define (apply-awards! c run t trace)
  (define handoff (if (ball-run? run) (ball-run-handoff run) (bomb-run-handoff run)))
  (define awards ((if (ball-run? run) bonus-take-awards! bomb-take-awards!)
                  (turn-session t)))
  (when (and (pair? awards) (not (eq? (fight-bonus-pending (campaign-fight c)) handoff)))
    (error 'campaign-step! "cannot award points without the active bonus handoff"))
  (for ([a (in-list awards)])
    (when (fight-accept-bonus-award! (campaign-fight c) (fight-bonus-handoff-token handoff) (turn-slot t)
                                    (bonus-award-sequence a) (bonus-award-hundreds-bcd a))
      (record! trace c 'campaign-award
               (list (turn-serial t) (bonus-award-sequence a) (bonus-award-kind a))))))

(define (finish-turn! c run trace)
  (cond [(null? (ball-run-remaining run))
         (phase! run 'bonus-exit 40)
         (record! trace c 'campaign-bonus-exit)
         #f]
        [else
         (bonus-clear-presentation! (campaign-bonus-session c))
         (start-turn! c run)
         (record! trace c 'campaign-next-turn)
         'next-turn]))

(define (finish-bonus! c run trace)
  (define handoff (ball-run-handoff run))
  (set-campaign-last-bonus!
   c (bonus-summary (fight-bonus-handoff-round handoff) (fight-bonus-handoff-kind handoff)
                    'ball (ball-run-difficulty run) (reverse (ball-run-results run))))
  (resume-fight! c handoff)
  (set-campaign-ball-difficulty! c (bitwise-and (add1 (ball-run-difficulty run)) 7))
  (set-campaign-run! c #f)
  (bump-revision! c)
  (record! trace c 'campaign-resume-fight (campaign-last-bonus c))
  'resume-fight)

(define (finish-bomb-bonus! c run trace)
  (define handoff (bomb-run-handoff run))
  (set-campaign-last-bonus!
   c (bonus-summary (fight-bonus-handoff-round handoff) 'bomb 'bomb
                    (bomb-run-difficulty run) (reverse (bomb-run-results run))))
  (resume-fight! c handoff)
  (set-campaign-bomb-difficulty! c (bitwise-and (add1 (bomb-run-difficulty run)) 7))
  (set-campaign-run! c #f)
  (bump-revision! c)
  (record! trace c 'campaign-resume-fight (campaign-last-bonus c))
  'resume-fight)

(define (step-bomb-run! c run codes trace bonus-trace)
  (define t (bomb-run-turn run))
  (define s (turn-session t))
  (define phase (bomb-run-phase run))
  (define intent
    (and (eq? phase 'play)
         (bomb-step! s (vector-ref codes (turn-slot t)) #:trace bonus-trace)))
  (apply-awards! c run t trace)
  (define transition
    (cond [(eq? phase 'exit)
           (set-bomb-run-hold! run (sub1 (bomb-run-hold run)))
           (and (zero? (bomb-run-hold run)) (finish-bomb-bonus! c run trace))]
          [(and (eq? phase 'play) (bomb-finished? s))
           (define result (bomb-session-result s))
           (set-campaign-bomb-rng! c (bomb-session-rng-state s))
           (set-bomb-run-results! run (cons result (bomb-run-results run)))
           (record! trace c 'campaign-turn-result result)
           (if (pair? (bomb-run-remaining run))
               (begin (start-bomb-turn! c run)
                      (record! trace c 'campaign-next-turn)
                      'next-turn)
               (begin (set-bomb-run-phase! run 'exit)
                      (set-bomb-run-hold! run 40)
                      (record! trace c 'campaign-bonus-exit)
                      #f))]
          [else #f]))
  (campaign-service (and (not (eq? transition 'resume-fight)) (stamp-intent c intent)) transition))

(define (elapse-hold! run)
  (define n (sub1 (ball-run-hold run)))
  (set-ball-run-hold! run n)
  (zero? n))

(define (step-ball-run! c run codes trace bonus-trace)
  (define t (ball-run-turn run))
  (define s (turn-session t))
  (define nibble (bitwise-and (vector-ref codes (turn-slot t)) 15))
  (define phase (ball-run-phase run))
  (define intent
    (if (eq? phase 'bonus-play)
        (bonus-step! s nibble #:trace bonus-trace)
        (bonus-hold-step! s (and (eq? phase 'bonus-intro) nibble) #:trace bonus-trace)))
  (define transition
    (case phase
      [(bonus-play)
       (apply-awards! c run t trace)
       (and (bonus-finished? s)
            (let ([world (bonus-session-world s)] [score (bonus-session-score s)])
              (define survived? (bonus-score-survival-awarded? score))
              (define result
                (turn-summary (turn-slot t) (if survived? 'success 'hit)
                              (world-spawned world) (bonus-score-deflections score)
                              (bonus-score-points score) survived?))
              (set-campaign-distance! c (world-clock world))
              (set-campaign-rng! c (world-rng world))
              (set-ball-run-results! run (cons result (ball-run-results run)))
              (record! trace c 'campaign-turn-result result)
              (if survived? (begin (change-bonus-phase! c run 'bonus-success 100 trace) #f)
                  (finish-turn! c run trace))))]
      [(bonus-intro)
       (when (elapse-hold! run)
         (change-bonus-phase! c run 'bonus-play 0 trace))
       #f]
      [(bonus-success)
       (when (elapse-hold! run) (change-bonus-phase! c run 'bonus-success-clear 50 trace))
       #f]
      [(bonus-success-clear) (and (elapse-hold! run) (finish-turn! c run trace))]
      [(bonus-exit)
       (when (elapse-hold! run)
         (bonus-clear-presentation! s)
         (change-bonus-phase! c run 'bonus-cleanup 1 trace))
       #f]
      [(bonus-cleanup) (and (elapse-hold! run) (finish-bonus! c run trace))]))
  (when (campaign-run c) (advance-message! c))
  ;; The next participant shares the effects service; the final intent from
  ;; that tick is still valid. Fight/bonus scene changes retire old effects.
  (campaign-service (and (not (eq? transition 'resume-fight)) (stamp-intent c intent)) transition))

(define (stamp-intent c intent)
  ;; Pitch still uses the active model's local time. The output and trace key
  ;; span the campaign, including consecutive bonus turns in one audio generation.
  (and intent (struct-copy effect-intent intent [tick (campaign-tick c)])))

(define (campaign-step! c codes #:scenery-step! [scenery-step! void]
                        #:trace [trace #f] #:bonus-trace [bonus-trace #f])
  (cond [(campaign-aborted? c) (campaign-service #f #f)]
        [else
         (define normalized
           (normalize-player-codes 'campaign-step! codes
                                   (positive? (fighter-human (fighter-at (campaign-fight c) 2)))))
         (set-campaign-tick! c (add1 (campaign-tick c)))
         (set-campaign-master! c (bitwise-and #xff (add1 (campaign-master c))))
         (define run (campaign-run c))
         (cond [run
                (if (procedure-arity-includes? scenery-step! 1)
                    (scenery-step! (service-context (campaign-master c)
                                                    (if (ball-run? run) 5 7) #f))
                    (scenery-step!))
                (if (ball-run? run)
                    (step-ball-run! c run normalized trace bonus-trace)
                    (step-bomb-run! c run normalized trace bonus-trace))]
               [else
                (define result (fight-service-step! (campaign-fight c) normalized
                                                    #:scenery-step! scenery-step! #:trace trace))
                (define request (fight-step-scene-request result))
                (cond [(fight-bonus-handoff? request)
                       (campaign-service #f (start-bonus! c request trace))]
                      [(fight-match-over? request)
                       (bump-revision! c)
                       (define handoff
                         (campaign-match-over (campaign-generation c) (fight-match-over-slot request)
                                              (fight-match-over-total request)
                                              (copy-fight-presentation (campaign-fight c))))
                       (record! trace c 'campaign-match-over (fight-match-over-slot request))
                       (campaign-service #f handoff)]
                      [(eq? request 'title) (campaign-service #f 'title)]
                      [(fight-demo-finished? request) (campaign-service #f request)]
                      [else (campaign-service (stamp-intent c (fight-step-intent result)) #f)])])]))
