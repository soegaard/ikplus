#lang racket

;;; Application / GUI Timer and 50 Hz Services

;; Turns irregular GUI timer callbacks into ordered game services and frame requests.
;; make-game-service returns operations for creating the timer and performing model service. Scene
;; models remain responsible for their own rules and publication cadence.
;;
;; The timer polls controllers first, including while paused, because an input command can reset the
;; clock or change scenes. Monotonic elapsed time accumulates in 20 ms units, capped at 100 ms/five
;; steps per callback after a stall. Each catch-up batch snapshots scene, campaign, attract, pause and
;; clock generations and stops if a transition invalidates them. Intermediate model ticks may share
;; one repaint; only the latest eligible effect intent is submitted with its calculated due time.
;;
;; make-game-timer! creates this callback. service-single-step! advances the active title, demo,
;; campaign, practice or score model and installs transitions. step-without-playback! supports manual
;; diagnostics, while mark-fight-error! turns model failures into a recoverable screen. Timing/trace
;; updates record catch-up and dropped elapsed time separately from rendering.

(require racket/class
         racket/gui/base
         racket/list
         "../attract/session.rkt"
         "../attract/scenes.rkt"
         "../christmas/state.rkt"
         "../game/pause-control.rkt"
         "../diagnostics/event-trace.rkt"
         "../input/actions.rkt"
         "../input/players.rkt"
         "../title/model.rkt"
         "../fight/session.rkt"
         "../campaign/session.rkt"
         "../bonus/bomb/session.rkt"
         "../bonus/bomb/render.rkt"
         "../audio/audio-trace.rkt"
         "../audio/effects-engine.rkt"
         "../scenery/background.rkt"
         "../scenery/ambient.rkt"
         "../scenery/water.rkt"
         "../bonus/ball/session.rkt")
(require "../game/timing.rkt"
         "../diagnostics/captures/config.rkt")

(provide make-game-service
         (struct-out game-service))

(struct game-service
        (make-game-timer! mark-fight-error! service-single-step! step-without-playback! ticker-ref)
  #:transparent)
;; make-game-timer! : (-> void?)
;;   Creates the GUI timer that drains elapsed 20 ms steps, then requests a frame.
;; mark-fight-error! : (-> exn:fail? void?)
;;   Records the first campaign failure, clears pending audio and refreshes the recoverable error
;;   screen.
;; service-single-step! : (-> (or/c void? #f effect-intent?))
;;   Advances one logical service tick and publishes the resulting scene state.
;; step-without-playback! : (-> void?)
;;   Advances the current scene manually without scheduling normal audio playback.
;; ticker-ref : (-> (or/c #f (is-a?/c timer%)))
;;   Returns the GUI timer driving input polling, simulation and frame requests.

; make-game-service : #:ambient-capture-target-ref (-> exact-positive-integer?)
;     #:ambient-panel-order-ref (-> (listof symbol?)) #:ambient-recorded-count-ref (->
;     exact-nonnegative-integer?) #:ambient-recorded-count-set! (-> exact-nonnegative-integer? void?)
;     #:ambient-recording-ref (-> (or/c #f (vectorof (or/c #f captured-ambient-frame?))))
;     #:ambient-showcase-state-ref (-> (or/c #f ambient-showcase?)) #:ambient-showcase-state-set! (->
;     (or/c #f ambient-showcase?) void?) #:attract-ref (-> attract-session?) #:audio-trace-state-ref
;     (-> (or/c #f audio-trace?)) #:background-animations?-ref (-> boolean?) #:begin-ambient-export!
;     (-> void?) #:begin-periscope-export! (-> void?) #:bomb-current-set! (-> (or/c #f bomb-session?)
;     void?) #:bomb-practice-ref (-> (or/c #f bomb-session?)) #:bomb-renderer-ref (-> (or/c #f
;     bomb-renderer?)) #:bomb-scene? (-> boolean?) #:bonus-scene? (-> boolean?) #:campaign-ref (->
;     (or/c #f campaign?)) #:capture-active? (-> (or/c #f (vectorof (or/c #f captured-periscope-frame?
;     captured-ambient-frame?)) (is-a?/c timer%))) #:catch-up-bursts-ref (->
;     exact-nonnegative-integer?) #:catch-up-bursts-set! (-> exact-nonnegative-integer? void?)
;     #:christmas-ref (-> christmas-state?) #:clock-revision-ref (-> exact-nonnegative-integer?)
;     #:closed?-ref (-> boolean?) #:collisions?-ref (-> boolean?) #:consume-scene-input! (->* ()
;     (symbol?) void?) #:demo-scene? (-> boolean?) #:effects-ref (-> effects-engine?) #:enter-bonus!
;     (->* () (#:fallback? boolean?) void?) #:enter-demo! (-> void?) #:enter-highscores! (->* ()
;     ((or/c symbol? exact-positive-integer?) #:origin (or/c 'manual 'campaign 'attract) #:handoff
;     (or/c #f campaign-match-over? attract-score?)) void?) #:enter-title! (->* () (#:automatic?
;     boolean? #:setup (or/c #f player-setup?) #:reason (or/c symbol? exact-positive-integer?)
;     #:fresh? boolean?) void?) #:extra-catch-up-ticks-ref (-> exact-nonnegative-integer?)
;     #:extra-catch-up-ticks-set! (-> exact-nonnegative-integer? void?) #:fail-attract! (-> symbol?
;     (or/c exn? string? #f) void?) #:failed?-ref (-> boolean?) #:fight-error-ref (-> (or/c #f
;     string?)) #:fight-error-set! (-> (or/c #f string?) void?) #:fight-pause-phase?-ref (-> boolean?)
;     #:fight-pause-phase?-set! (-> boolean? void?) #:fight-pause-start-ms-ref (-> (or/c #f real?))
;     #:fight-pause-tick (-> (or/c #f exact-nonnegative-integer?)) #:fight-ref (-> (or/c #f
;     fight-state?)) #:fight-scene? (-> boolean?) #:finish-scene-change! (->* ((or/c 'title 'fight
;     'bonus 'bomb 'highscores)) (#:automatic? boolean?) void?) #:highscore-scene? (-> boolean?)
;     #:highscore-single-step! (-> void?) #:input-ref (-> player-input?) #:install-bonus-session! (->
;     (or/c #f bonus-session?) void?) #:leaf-panel-backgrounds-ref (-> (or/c #f (vectorof
;     background-world?))) #:match-sources-ref (-> (or/c #f (vectorof (or/c #f 'keyboard
;     exact-positive-integer?)))) #:max-timer-gap-ms-ref (-> real?) #:max-timer-gap-ms-set! (-> real?
;     void?) #:maybe-refresh-labels! (-> void?) #:music?-ref (-> boolean?) #:pause-control-ref (->
;     pause-control?) #:paused?-ref (-> boolean?) #:periscope-recorded-count-ref (->
;     exact-nonnegative-integer?) #:periscope-recorded-count-set! (-> exact-nonnegative-integer?
;     void?) #:periscope-recording-ref (-> (or/c #f (vectorof (or/c #f captured-periscope-frame?))))
;     #:periscope-showcase-state-ref (-> (or/c #f periscope-showcase?))
;     #:periscope-showcase-state-set! (-> (or/c #f periscope-showcase?) void?) #:player-hit?-ref (->
;     boolean?) #:practice-bomb? (-> boolean?) #:practice-bonus? (-> boolean?) #:previous-ms-ref (->
;     real?) #:previous-ms-set! (-> real? void?) #:record-attract! (->* (symbol?) (any/c) void?)
;     #:refresh-labels! (-> void?) #:remainder-ms-ref (-> real?) #:remainder-ms-set! (-> real? void?)
;     #:request-frame! (-> void?) #:reset-clock! (-> void?) #:restart-trace-pending?-ref (-> boolean?)
;     #:restart-trace-pending?-set! (-> boolean? void?) #:restart-until-ms-ref (-> (or/c #f real?))
;     #:restart-until-ms-set! (-> (or/c #f real?) void?) #:scene-ref (-> (or/c 'title 'fight 'bonus
;     'bomb 'highscores)) #:scenery-service-step! (->* () ((or/c #f service-context?)) void?)
;     #:score-closing?-ref (-> boolean?) #:service-controller! (-> (or/c boolean? void?))
;     #:session-ref (-> (or/c #f bonus-session?)) #:solo-pad-ref (-> (or/c #f
;     exact-positive-integer?)) #:sounds?-ref (-> boolean?) #:sync-audio-pause! (-> void?) #:title-ref
;     (-> (or/c #f title-state?)) #:title-scene? (-> boolean?) #:title-start-ms-ref (-> (or/c #f
;     real?)) #:title-start-ms-set! (-> (or/c #f real?) void?) #:title-unavailable?-set! (-> boolean?
;     void?) #:trace-bonus-sound! (-> symbol? (or/c #f byte?) (or/c #f symbol?) (or/c #f symbol?)
;     (or/c #f exact-nonnegative-integer?) exact-nonnegative-integer? exact-nonnegative-integer?
;     exact-nonnegative-integer? void?) #:trace-campaign-event! (-> symbol? any/c void?)
;     #:trace-fight-event! (-> symbol? any/c void?) #:trace-input! (->* (symbol? any/c) ((or/c #f
;     real?) (or/c #f real?) #:code (or/c #f (integer-in 0 31)) #:codes (or/c #f (vectorof (integer-in
;     0 31))) #:slot (or/c #f (integer-in 0 2)) #:device (or/c #f exact-positive-integer?)) void?)
;     #:trace-restart! (-> void?) #:trace-state-ref (-> (or/c #f tracer?)) #:trace-title-span! (->
;     symbol? real? real? void?) #:water-state-ref (-> water-world?) -> game-service?
;   Builds ordered scene-service operations; make-game-timer! creates the GUI timer on demand.
(define (make-game-service #:ambient-capture-target-ref ambient-capture-target-ref
                           #:ambient-panel-order-ref ambient-panel-order-ref
                           #:ambient-recorded-count-ref ambient-recorded-count-ref
                           #:ambient-recorded-count-set! ambient-recorded-count-set!
                           #:ambient-recording-ref ambient-recording-ref
                           #:ambient-showcase-state-ref ambient-showcase-state-ref
                           #:ambient-showcase-state-set! ambient-showcase-state-set!
                           #:attract-ref attract-ref
                           #:audio-trace-state-ref audio-trace-state-ref
                           #:background-animations?-ref background-animations?-ref
                           #:begin-ambient-export! begin-ambient-export!
                           #:begin-periscope-export! begin-periscope-export!
                           #:bomb-current-set! bomb-current-set!
                           #:bomb-practice-ref bomb-practice-ref
                           #:bomb-renderer-ref bomb-renderer-ref
                           #:bomb-scene? bomb-scene?
                           #:bonus-scene? bonus-scene?
                           #:campaign-ref campaign-ref
                           #:capture-active? capture-active?
                           #:catch-up-bursts-ref catch-up-bursts-ref
                           #:catch-up-bursts-set! catch-up-bursts-set!
                           #:christmas-ref christmas-ref
                           #:clock-revision-ref clock-revision-ref
                           #:closed?-ref closed?-ref
                           #:collisions?-ref collisions?-ref
                           #:consume-scene-input! consume-scene-input!
                           #:demo-scene? demo-scene?
                           #:effects-ref effects-ref
                           #:enter-bonus! enter-bonus!
                           #:enter-demo! enter-demo!
                           #:enter-highscores! enter-highscores!
                           #:enter-title! enter-title!
                           #:extra-catch-up-ticks-ref extra-catch-up-ticks-ref
                           #:extra-catch-up-ticks-set! extra-catch-up-ticks-set!
                           #:fail-attract! fail-attract!
                           #:failed?-ref failed?-ref
                           #:fight-error-ref fight-error-ref
                           #:fight-error-set! fight-error-set!
                           #:fight-pause-phase?-ref fight-pause-phase?-ref
                           #:fight-pause-phase?-set! fight-pause-phase?-set!
                           #:fight-pause-start-ms-ref fight-pause-start-ms-ref
                           #:fight-pause-tick fight-pause-tick
                           #:fight-ref fight-ref
                           #:fight-scene? fight-scene?
                           #:finish-scene-change! finish-scene-change!
                           #:highscore-scene? highscore-scene?
                           #:highscore-single-step! highscore-single-step!
                           #:input-ref input-ref
                           #:install-bonus-session! install-bonus-session!
                           #:leaf-panel-backgrounds-ref leaf-panel-backgrounds-ref
                           #:match-sources-ref match-sources-ref
                           #:max-timer-gap-ms-ref max-timer-gap-ms-ref
                           #:max-timer-gap-ms-set! max-timer-gap-ms-set!
                           #:maybe-refresh-labels! maybe-refresh-labels!
                           #:music?-ref music?-ref
                           #:pause-control-ref pause-control-ref
                           #:paused?-ref paused?-ref
                           #:periscope-recorded-count-ref periscope-recorded-count-ref
                           #:periscope-recorded-count-set! periscope-recorded-count-set!
                           #:periscope-recording-ref periscope-recording-ref
                           #:periscope-showcase-state-ref periscope-showcase-state-ref
                           #:periscope-showcase-state-set! periscope-showcase-state-set!
                           #:player-hit?-ref player-hit?-ref
                           #:practice-bomb? practice-bomb?
                           #:practice-bonus? practice-bonus?
                           #:previous-ms-ref previous-ms-ref
                           #:previous-ms-set! previous-ms-set!
                           #:record-attract! record-attract!
                           #:refresh-labels! refresh-labels!
                           #:remainder-ms-ref remainder-ms-ref
                           #:remainder-ms-set! remainder-ms-set!
                           #:request-frame! request-frame!
                           #:reset-clock! reset-clock!
                           #:restart-trace-pending?-ref restart-trace-pending?-ref
                           #:restart-trace-pending?-set! restart-trace-pending?-set!
                           #:restart-until-ms-ref restart-until-ms-ref
                           #:restart-until-ms-set! restart-until-ms-set!
                           #:scene-ref scene-ref
                           #:scenery-service-step! scenery-service-step!
                           #:score-closing?-ref score-closing?-ref
                           #:service-controller! service-controller!
                           #:session-ref session-ref
                           #:solo-pad-ref solo-pad-ref
                           #:sounds?-ref sounds?-ref
                           #:sync-audio-pause! sync-audio-pause!
                           #:title-ref title-ref
                           #:title-scene? title-scene?
                           #:title-start-ms-ref title-start-ms-ref
                           #:title-start-ms-set! title-start-ms-set!
                           #:title-unavailable?-set! title-unavailable?-set!
                           #:trace-bonus-sound! trace-bonus-sound!
                           #:trace-campaign-event! trace-campaign-event!
                           #:trace-fight-event! trace-fight-event!
                           #:trace-input! trace-input!
                           #:trace-restart! trace-restart!
                           #:trace-state-ref trace-state-ref
                           #:trace-title-span! trace-title-span!
                           #:water-state-ref water-state-ref)

  ; ticker : (or/c #f (is-a?/c timer%))
  ;   The GUI timer driving input polling, simulation and frame requests.
  (define ticker #f)

  ; bonus-single-step! : (integer-in 0 31) -> (or/c void? #f effect-intent?)
  ;   Advances practice scenery/captures and ball physics, discards practice awards and returns the
  ;   tick's sound intent.
  (define (bonus-single-step! code)
    (unless (or (failed?-ref) (closed?-ref))
      (scenery-service-step!)
      ;; Sample EACH logical 50 Hz tick, not GPU callbacks. A skipped or
      ;; coalesced render therefore cannot omit poses from the diagnostic.
      (when (periscope-showcase-state-ref)
        (periscope-showcase-step! (periscope-showcase-state-ref))
        (vector-set! (periscope-recording-ref)
                     (periscope-recorded-count-ref)
                     (captured-periscope-frame
                      (periscope-showcase-views (periscope-showcase-state-ref))
                      (for/vector ([row (in-range 21)])
                        (water-reflection-frame (water-state-ref) row))
                      (for/vector ([point (in-range 18)])
                        (water-shore-frame (water-state-ref) point))))
        (periscope-recorded-count-set! (add1 (periscope-recorded-count-ref)))
        (when (= (periscope-recorded-count-ref) periscope-capture-length)
          (periscope-showcase-state-set! #f)
          (begin-periscope-export!)))
      (when (ambient-showcase-state-ref)
        (when (leaf-panel-backgrounds-ref)
          ;; Erase yesterday's crawler footprint, before its next pose.
          ;; Capture each panel's independent leaf pixels without affecting
          ;; normal scenery, the other ambient captures or the ball game.
          (for ([panel (in-list leaf-ambient-panels)]
                [bg (in-vector (leaf-panel-backgrounds-ref))])
            (for ([view (in-list (ambient-showcase-views (ambient-showcase-state-ref) panel))])
              (background-erase-crawler-trail! bg (ambient-view-x view) (ambient-view-y view)))))
        (ambient-showcase-step! (ambient-showcase-state-ref))
        (vector-set! (ambient-recording-ref)
                     (ambient-recorded-count-ref)
                     (captured-ambient-frame
                      (for/list ([panel (in-list (ambient-panel-order-ref))])
                        (ambient-showcase-views (ambient-showcase-state-ref) panel))
                      (for/vector ([row (in-range 21)])
                        (water-reflection-frame (water-state-ref) row))
                      (for/vector ([point (in-range 18)])
                        (water-shore-frame (water-state-ref) point))
                      (and (leaf-panel-backgrounds-ref)
                           (for/list ([bg (in-vector (leaf-panel-backgrounds-ref))])
                             (append* (for/list ([leaf (in-list (background-world-grounded bg))])
                                        (grounded-leaf-visible-parts leaf)))))))
        (ambient-recorded-count-set! (add1 (ambient-recorded-count-ref)))
        (when (= (ambient-recorded-count-ref) (ambient-capture-target-ref))
          (ambient-showcase-state-set! #f)
          (begin-ambient-export!)))
      (define intent
        (bonus-step! (session-ref)
                     code
                     #:collisions? (collisions?-ref)
                     #:player-hit? (player-hit?-ref)
                     #:trace (and (audio-trace-state-ref) trace-bonus-sound!)))
      (bonus-take-awards! (session-ref))
      intent))

  ; title-single-step! : -> void?
  ;   Advances title animation and its idle-loop transition, falling back to ball practice if title
  ;   service fails.
  (define (title-single-step!)
    (with-handlers ([exn:fail? (lambda (e)
                                 (title-unavailable?-set! #t)
                                 (eprintf "IK+ title stopped: ~a. Starting the bonus round.\n"
                                          (exn-message e))
                                 (enter-bonus!))])
      (define started (and (trace-state-ref) (current-inexact-milliseconds)))
      (when (title-finished? (title-ref))
        (title-reset! (title-ref)))
      (define transition (attract-title-step! (attract-ref) (title-ref)))
      (when (trace-state-ref)
        (trace-title-span! 'title-step started (current-inexact-milliseconds)))
      (when (eq? transition 'begin-demo)
        (record-attract! 'attract-complete 'title)
        (enter-demo!))))

  ; mark-fight-error! : exn:fail? -> void?
  ;   Records the first campaign failure, clears pending audio and refreshes the recoverable error
  ;   screen.
  (define (mark-fight-error! e)
    (unless (fight-error-ref)
      (fight-error-set! (exn-message e))
      (effects-reset! (effects-ref))
      (eprintf "IK+ campaign stopped: ~a\n" (fight-error-ref))
      (refresh-labels!)
      (request-frame!)))

  ; campaign-single-step! : (vectorof (integer-in 0 31)) -> (or/c #f effect-intent?)
  ;   Services progression and installs each fight, bonus or initials-entry transition, returning the
  ;   tick's sound intent.
  (define (campaign-single-step! codes)
    (and (not (fight-error-ref))
         (campaign-ref)
         (with-handlers ([exn:fail? (lambda (e)
                                      (mark-fight-error! e)
                                      #f)])
           (define result
             (campaign-step! (campaign-ref)
                             codes
                             #:scenery-step! scenery-service-step!
                             #:trace (and (or (trace-state-ref) (audio-trace-state-ref))
                                          trace-campaign-event!)
                             #:bonus-trace (and (audio-trace-state-ref) trace-bonus-sound!)))
           (define transition (campaign-service-transition result))
           (cond
             [(campaign-match-over? transition)
              (when (= (campaign-match-over-generation transition)
                       (campaign-generation (campaign-ref)))
                (enter-highscores! 'solo #:origin 'campaign #:handoff transition))]
             [(or (eq? transition 'title) (fight-demo-finished? transition)) (enter-title!)]
             [(eq? transition 'enter-bonus)
              (effects-reset! (effects-ref))
              (if (eq? (campaign-bonus-kind (campaign-ref)) 'bomb)
                  (begin
                    (bomb-current-set! (campaign-bonus-session (campaign-ref)))
                    (finish-scene-change! 'bomb #:automatic? #t))
                  (begin
                    (install-bonus-session! (campaign-bonus-session (campaign-ref)))
                    (finish-scene-change! 'bonus #:automatic? #t)))]
             [(eq? transition 'next-turn)
              (if (bomb-scene?)
                  (bomb-current-set! (campaign-bonus-session (campaign-ref)))
                  (install-bonus-session! (campaign-bonus-session (campaign-ref))))
              (consume-scene-input! 'participant)
              (reset-clock!)
              (refresh-labels!)]
             [(eq? transition 'resume-fight)
              (effects-reset! (effects-ref))
              (install-bonus-session! #f)
              (bomb-current-set! #f)
              (when (bomb-renderer-ref)
                (bomb-renderer-close! (bomb-renderer-ref)))
              (finish-scene-change! 'fight #:automatic? #t)])
           (campaign-service-intent result))))

  ; demo-single-step! : -> (or/c #f effect-intent?)
  ;   Advances the all-computer fight and transfers its presentation to automatic score browsing when
  ;   finished.
  (define (demo-single-step!)
    (with-handlers ([exn:fail? (lambda (e)
                                 (fail-attract! 'demo e)
                                 #f)])
      (when (fight-error-ref)
        (error 'demo "~a" (fight-error-ref)))
      (define-values (intent transition)
        (attract-fight-step! (attract-ref)
                             (fight-ref)
                             #:scenery-step! scenery-service-step!
                             #:trace (and (or (trace-state-ref) (audio-trace-state-ref))
                                          trace-fight-event!)))
      (cond
        [(eq? transition 'begin-score-browser)
         (record-attract! 'attract-complete 'demo)
         (enter-highscores! #:origin 'attract
                            #:handoff (capture-attract-score (attract-ref) (fight-ref)))
         #f]
        [else intent])))

  ; game-single-step! : -> (or/c void? #f effect-intent?)
  ;   Routes each player's assigned controls to the active campaign or practice model and services one
  ;   simulation tick.
  (define (game-single-step!)
    (cond
      [(highscore-scene?)
       (highscore-single-step!)
       #f]
      [(demo-scene?) (demo-single-step!)]
      [(campaign-ref)
       (define codes
         (if (match-sources-ref)
             (for/vector #:length 3
                         ([source (in-vector (match-sources-ref))])
               (controls-fight-code (player-input-controls (input-ref) source)))
             (vector
              (controls-fight-code (player-input-controls (input-ref) 'keyboard (solo-pad-ref)))
              #x0f
              #x0f)))
       (when (trace-state-ref)
         (define slot (campaign-participant (campaign-ref)))
         (trace-input! 'input-tick
                       #f
                       #:slot (or slot (and (not (match-sources-ref)) 0))
                       #:code (vector-ref codes (or slot 0))
                       #:codes codes))
       (campaign-single-step! codes)]
      [else
       (define c (player-input-controls (input-ref) 'keyboard (solo-pad-ref)))
       (define code
         (if (practice-bonus?)
             (controls-shield-nibble c)
             (controls-fight-code c)))
       (trace-input! 'input-tick
                     #f
                     #:slot 0
                     #:code code
                     #:codes (and (trace-state-ref) (vector code #x0f #x0f)))
       (cond
         [(practice-bomb?)
          (scenery-service-step!)
          (bomb-step! (bomb-practice-ref)
                      code
                      #:trace (and (audio-trace-state-ref) trace-bonus-sound!))]
         [(practice-bonus?) (bonus-single-step! code)]
         [else #f])]))

  ; service-single-step! : -> (or/c void? #f effect-intent?)
  ;   Advances one logical service tick and publishes the resulting scene state.
  (define (service-single-step!)
    (unless (capture-active?)
      (christmas-step! (christmas-ref) #:weather? (background-animations?-ref)))
    (if (title-scene?)
        (begin
          (title-single-step!)
          #f)
        (game-single-step!)))

  ; step-without-playback! : -> void?
  ;   Advances the current scene manually without scheduling normal audio playback.
  (define (step-without-playback!)
    (define intent (service-single-step!))
    (when (and intent (audio-trace-state-ref))
      (audio-trace-program! (audio-trace-state-ref)
                            (effects-engine-generation (effects-ref))
                            intent
                            'suppressed-output
                            #f)))

  ; make-game-timer! : -> void?
  ;   Creates the GUI timer that drains elapsed 20 ms steps, then requests a frame.
  (define (make-game-timer!)
    (set!
     ticker
     (new
      timer%
      [notify-callback
       (lambda ()
         (define trace-start (and (trace-state-ref) (current-inexact-milliseconds)))
         ;; Poll even if paused or the title/restart is waiting.
         ;; Dispatch first: an action can reset the clock.
         (service-controller!)
         (define now (current-inexact-monotonic-milliseconds))
         (sync-audio-pause!)
         ;; Blink the pause label without stepping the models.
         (define pause-tick (and (fight-pause-start-ms-ref) (fight-pause-tick)))
         (when (and pause-tick (not (fight-error-ref)))
           (define elapsed (inexact->exact (floor (/ (- now (fight-pause-start-ms-ref)) step-ms))))
           (define phase? (bitwise-bit-set? (+ pause-tick elapsed) 4))
           (unless (eq? phase? (fight-pause-phase?-ref))
             (fight-pause-phase?-set! phase?)
             (request-frame!)))
         (when (title-start-ms-ref)
           (cond
             [(not (and (sounds?-ref) (music?-ref))) (title-start-ms-set! #f)]
             [(>= now (title-start-ms-ref))
              (previous-ms-set! (max (previous-ms-ref) (title-start-ms-ref)))
              (title-start-ms-set! #f)]))
         (when (and (restart-until-ms-ref) (>= now (restart-until-ms-ref)))
           (restart-until-ms-set! #f)
           (when (bonus-scene?)
             (reset-clock!))
           (when (restart-trace-pending?-ref)
             (restart-trace-pending?-set! #f)
             (trace-restart!)))
         (define callback-clock-revision (clock-revision-ref))
         (define tick-gap (- now (previous-ms-ref)))
         (unless (or (paused?-ref)
                     (failed?-ref)
                     (closed?-ref)
                     (score-closing?-ref)
                     (title-start-ms-ref)
                     (and (restart-until-ms-ref) (bonus-scene?)))
           ;; Bound catch-up after a stalled UI thread.
           (max-timer-gap-ms-set! (max (max-timer-gap-ms-ref) (max 0.0 tick-gap)))
           (when (and (trace-state-ref) (title-scene?) (> tick-gap 100.0))
             (define wall-now (current-inexact-milliseconds))
             (trace-title-span! 'title-time-dropped (- wall-now (- tick-gap 100.0)) wall-now))
           (when (and (trace-state-ref) (or (campaign-ref) (demo-scene?)) (> tick-gap 100.0))
             (define wall-now (current-inexact-milliseconds))
             (trace-gui-span! (trace-state-ref)
                              (if (fight-scene?) 'fight-time-dropped 'bonus-time-dropped)
                              (- wall-now (- tick-gap 100.0))
                              wall-now))
           (remainder-ms-set! (+ (remainder-ms-ref) (min 100.0 (max 0.0 tick-gap))))
           (let ([steps (min 5 (inexact->exact (floor (/ (remainder-ms-ref) step-ms))))])
             (remainder-ms-set! (- (remainder-ms-ref) (* steps step-ms)))
             (when (positive? steps)
               (define latest #f)
               (define latest-due #f)
               (define stepping-scene (scene-ref))
               (define stepping-revision (and (campaign-ref) (campaign-revision (campaign-ref))))
               (define stepping-attract-generation (attract-session-generation (attract-ref)))
               (define stepping-effect-generation (effects-engine-generation (effects-ref)))
               (define stepping-fight-pause (and (fight-ref) (fight-pause-active? (fight-ref))))
               (define stepping-pause-revision (pause-control-revision (pause-control-ref)))
               (define batch-remainder (remainder-ms-ref))
               (define executed 0)
               (define (same-turn?)
                 (and (eq? (scene-ref) stepping-scene)
                      (eqv? stepping-revision (and (campaign-ref) (campaign-revision (campaign-ref))))
                      (= stepping-attract-generation (attract-session-generation (attract-ref)))
                      (eq? stepping-fight-pause (and (fight-ref) (fight-pause-active? (fight-ref))))
                      (= stepping-pause-revision (pause-control-revision (pause-control-ref)))
                      (= callback-clock-revision (clock-revision-ref))))
               (for ([i (in-range steps)]
                     #:break (not (same-turn?)))
                 (set! executed (add1 executed))
                 (define capturing? (capture-active?))
                 (define intent (service-single-step!))
                 ;; Drop older intents at a participant change,
                 ;; but keep a shared bonus sound promoted on
                 ;; the service that completed the previous turn.
                 (unless (same-turn?)
                   (set! latest #f))
                 (when intent
                   (define due
                     (if (same-turn?)
                         (- now batch-remainder (* (- steps i 1) step-ms))
                         now))
                   (define suppress? (or capturing? (not (sounds?-ref))))
                   (when (audio-trace-state-ref)
                     (audio-trace-program! (audio-trace-state-ref)
                                           (effects-engine-generation (effects-ref))
                                           intent
                                           (if suppress? 'suppressed-output 'programmed)
                                           due))
                   (unless suppress?
                     (set! latest intent)
                     (set! latest-due due))))
               (when (and (> executed 1) (= callback-clock-revision (clock-revision-ref)))
                 (extra-catch-up-ticks-set! (+ (extra-catch-up-ticks-ref) (sub1 executed)))
                 (catch-up-bursts-set! (add1 (catch-up-bursts-ref))))
               (when (and (sounds?-ref) (not (capture-active?)))
                 (when (eq? (effects-engine-status (effects-ref)) 'idle)
                   (effects-start! (effects-ref)))
                 (when (and latest
                            (eq? (scene-ref) stepping-scene)
                            (= stepping-effect-generation (effects-engine-generation (effects-ref)))
                            (not (fight-error-ref)))
                   (define audio-start (and (trace-state-ref) (current-inexact-milliseconds)))
                   (effects-submit! (effects-ref) latest latest-due)
                   (when (trace-state-ref)
                     (trace-gui-span! (trace-state-ref)
                                      'audio-submit
                                      audio-start
                                      (current-inexact-milliseconds)))))
               (request-frame!))))
         (unless (or (failed?-ref) (closed?-ref))
           (maybe-refresh-labels!))
         (when (= callback-clock-revision (clock-revision-ref))
           (previous-ms-set! now))
         (when (trace-state-ref)
           (trace-gui-span! (trace-state-ref)
                            'timer-notify
                            trace-start
                            (current-inexact-milliseconds))))])))

  ; ticker-ref : -> (or/c #f (is-a?/c timer%))
  ;   Returns the GUI timer driving input polling, simulation and frame requests.
  (define (ticker-ref)
    ticker)

  (game-service make-game-timer!
                mark-fight-error!
                service-single-step!
                step-without-playback!
                ticker-ref))
