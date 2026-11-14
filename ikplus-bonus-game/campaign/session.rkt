#lang racket/base

(require "presentation.rkt"
         "../audio/protocol.rkt"
         "../fight/messages.rkt"
         "../fight/session.rkt"
         "../fight/state.rkt"
         "../physics/ikplus-ball-core.rkt"
         "../physics/ikplus-bonus-score.rkt"
         "../physics/ikplus-bonus-session.rkt"
         "../physics/ikplus-sound.rkt"
         "../title/random.rkt")

(provide make-campaign-session campaign-reset! campaign-abort! campaign-set-sound!
         campaign-step! campaign-view campaign-fight campaign-generation campaign-revision
         campaign-tick campaign-round-number campaign-ball-difficulty campaign-phase campaign-hold
         campaign-bonus-session campaign-participant campaign-last-bonus
         campaign-diagnostics (struct-out campaign-service)
         (struct-out bonus-summary) (struct-out turn-summary))

(struct campaign (fight masks seed sound? generation revision tick ball-difficulty
                        rng distance message-rng run last-bonus aborted?) #:mutable)
(struct ball-run (handoff difficulty sound remaining turn phase hold speaker speaker-view results)
  #:mutable)
(struct turn (slot serial started-tick session) #:transparent)
(struct turn-summary (slot outcome spawned deflections points completion?) #:transparent)
(struct bonus-summary (round nominal-kind played-kind difficulty turns) #:transparent)
(struct campaign-service (intent transition) #:transparent)

(define (bonus-seed seed) (bitwise-xor seed #x42414c4c))
(define (message-seed seed) (bitwise-xor seed #x4d534747))

(define (make-campaign-session bank masks #:seed [seed #x1988] #:humans [humans '(1 0 0)]
                               #:speed [speed 2] #:sound? [sound? #t])
  ;; Fight audio is still modeled when desktop output is muted, so its RNG
  ;; consumption (including the two draws for effect pitch) stays identical.
  (campaign (make-fight-session bank #:seed seed #:humans humans #:speed speed)
            masks seed sound? 1 0 0 0 (bonus-seed seed) 0
            (make-title-random (message-seed seed)) #f #f #f))

(define (bump-revision! c)
  (set-campaign-revision! c (add1 (campaign-revision c))))

(define (campaign-abort! c)
  (when (campaign-bonus-session c)
    (bonus-clear-presentation! (campaign-bonus-session c)))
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
  (set-campaign-ball-difficulty! c 0)
  (set-campaign-rng! c (bonus-seed (campaign-seed c)))
  (set-campaign-distance! c 0)
  (random-reset! (campaign-message-rng c)))

(define (campaign-set-sound! c enabled?)
  (set-campaign-sound?! c enabled?)
  (define run (campaign-run c))
  (when run (sound-set-enabled! (ball-run-sound run) enabled?)))

(define (active-turn c)
  (and (campaign-run c) (ball-run-turn (campaign-run c))))

(define (campaign-bonus-session c)
  (and (active-turn c) (turn-session (active-turn c))))

(define (campaign-participant c)
  (and (active-turn c) (turn-slot (active-turn c))))

(define (campaign-round-number c)
  (fight-round-number (fight-state-round (campaign-fight c))))

(define (campaign-phase c)
  (cond [(campaign-aborted? c) 'aborted]
        [(campaign-run c) => ball-run-phase]
        [else (fight-round-phase (fight-state-round (campaign-fight c)))]))

(define (campaign-hold c)
  (and (campaign-run c) (ball-run-hold (campaign-run c))))

(define (campaign-diagnostics c)
  (define f (campaign-fight c))
  (define run (campaign-run c))
  (define handoff (and run (ball-run-handoff run)))
  (list (campaign-generation c) (campaign-tick c)
        (campaign-round-number c)
        (and handoff (fight-bonus-handoff-kind handoff))
        (and run 'ball)
        (campaign-ball-difficulty c) (campaign-participant c) (campaign-phase c)
        (for/list ([s (in-vector (fight-state-fighters f))]) (fighter-total-score s))))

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
  (if run
      (make-campaign-bonus-display
       (fight-display-hud base) (campaign-round-number c)
       (ball-run-phase run) (campaign-participant c) (bonus-fighter (campaign-bonus-session c))
       (ball-run-speaker-view run) (campaign-tick c) (turn-started-tick (ball-run-turn run)))
      base))

(define (start-bonus! c handoff trace)
  ;; The desktop plays balls at both nominal bonus slots. Keep the selection
  ;; in the handoff for diagnostics and future routing to the bomb game.
  (define eligible (fight-bonus-handoff-human-slots handoff))
  (cond [(null? eligible)
         (record! trace c 'campaign-bonus-skipped (fight-bonus-handoff-kind handoff))
         (resume-fight! c handoff)
         (bump-revision! c)
         'resume-fight]
        [else
         (define run
           (ball-run handoff (campaign-ball-difficulty c)
                     (make-sound-state #:enabled? (campaign-sound? c)) eligible
                     #f #f 0 #f #f '()))
         (set-campaign-run! c run)
         (start-turn! c run)
         (advance-message! c)
         (record! trace c 'campaign-enter-bonus)
         'enter-bonus]))

(define (resume-fight! c handoff)
  (unless (fight-resume-after-bonus! (campaign-fight c) (fight-bonus-handoff-token handoff))
    (error 'campaign-step! "cannot resume a fight without its active bonus handoff")))

(define (apply-awards! c run t trace)
  (define handoff (ball-run-handoff run))
  (define awards (bonus-take-awards! (turn-session t)))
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
         (set-campaign-tick! c (add1 (campaign-tick c)))
         (define run (campaign-run c))
         (cond [run
                (scenery-step!)
                (step-ball-run! c run codes trace bonus-trace)]
               [else
                (define result (fight-service-step! (campaign-fight c) codes
                                                    #:scenery-step! scenery-step! #:trace trace))
                (define request (fight-step-scene-request result))
                (cond [(fight-bonus-handoff? request)
                       (campaign-service #f (start-bonus! c request trace))]
                      [(eq? request 'title) (campaign-service #f 'title)]
                      [else (campaign-service (stamp-intent c (fight-step-intent result)) #f)])])]))
