#lang racket

;;; Application / GUI Timer and 50 Hz Services

;; Turns irregular GUI timer callbacks into ordered game services and frame requests. The exported
;; service@ unit supplies service^; scene models remain responsible for their own rules and
;; publication cadence.
;;
;; The timer polls controllers first, including while paused, because an input command can reset the
;; clock or change scenes. Monotonic elapsed time accumulates in 20 ms units, capped at 100 ms/five
;; steps per callback after a stall. Each catch-up batch snapshots scene, campaign, attract, pause
;; and clock generations and stops if a transition invalidates them. Intermediate model ticks may
;; share one repaint; only the latest eligible effect intent is submitted with its calculated due
;; time.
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
(require racket/unit
         "../game/timing.rkt"
         "../diagnostics/captures/config.rkt"
         "interfaces.rkt"
         "state-link.rkt")

(provide service@)

; service@ : unit?
;   Runs the 50 Hz timer/catch-up loop and dispatches services to the active scene.
(define-unit service@
  (import configuration^ ambient^ audio^ captures^ clock^ diagnostics^ input^ lifecycle^
          pause^ periscope^ presenter^ scenery^ scenes^ scores^ theme^ timing^ trace^ window^)
  (export service^)

  ; ambient-capture-target : syntax
  ;   Shared access to the number of frames requested for the current ambient capture.
  (define-state-link ambient-capture-target ambient-capture-target-ref ambient-capture-target-set!)

  ; ambient-panel-order : syntax
  ;   Shared access to the ordered panel names included in the ambient capture.
  (define-state-link ambient-panel-order ambient-panel-order-ref ambient-panel-order-set!)

  ; ambient-recorded-count : syntax
  ;   Shared access to the number of ambient frames recorded so far.
  (define-state-link ambient-recorded-count ambient-recorded-count-ref ambient-recorded-count-set!)

  ; ambient-recording : syntax
  ;   Shared access to the recorded ambient frames awaiting playback or PNG export.
  (define-state-link ambient-recording ambient-recording-ref ambient-recording-set!)

  ; ambient-showcase-state : syntax
  ;   Shared access to the independent creature animations used by ambient capture panels.
  (define-state-link ambient-showcase-state ambient-showcase-state-ref ambient-showcase-state-set!)

  ; attract : syntax
  ;   Shared access to the idle-demo session controlling the title, computer fight and Top 50 cycle.
  (define-state-link attract attract-ref attract-set!)

  ; audio-trace-state : syntax
  ;   Shared access to the collector for audio timing and buffer-depth diagnostics.
  (define-state-link audio-trace-state audio-trace-state-ref audio-trace-state-set!)

  ; background-animations? : syntax
  ;   Shared access to the flag enabling scenery animation updates.
  (define-state-link background-animations? background-animations?-ref background-animations?-set!)

  ; bomb-current : syntax
  ;   Shared access to the bomb session currently presented, from practice or campaign progression.
  (define-state-link bomb-current bomb-current-ref bomb-current-set!)

  ; bomb-practice : syntax
  ;   Shared access to the standalone bomb session used outside campaign progression.
  (define-state-link bomb-practice bomb-practice-ref bomb-practice-set!)

  ; bomb-renderer : syntax
  ;   Shared access to the cached bomb sprites and drawing resources.
  (define-state-link bomb-renderer bomb-renderer-ref bomb-renderer-set!)

  ; campaign : syntax
  ;   Shared access to the match progression state coordinating fights and bonus turns.
  (define-state-link campaign campaign-ref campaign-set!)

  ; catch-up-bursts : syntax
  ;   Shared access to the count of timer callbacks that executed more than one simulation tick.
  (define-state-link catch-up-bursts catch-up-bursts-ref catch-up-bursts-set!)

  ; christmas : syntax
  ;   Shared access to the Christmas-mode activation state and decorative animation clock.
  (define-state-link christmas christmas-ref christmas-set!)

  ; clock-revision : syntax
  ;   Shared access to the counter incremented on clock reset so a callback can detect a scene
  ;   transition.
  (define-state-link clock-revision clock-revision-ref clock-revision-set!)

  ; closed? : syntax
  ;   Shared access to the flag preventing callbacks from using resources after window shutdown.
  (define-state-link closed? closed?-ref closed?-set!)

  ; collisions? : syntax
  ;   Shared access to the flag enabling pixel-mask shield collision tests in the ball bonus.
  (define-state-link collisions? collisions?-ref collisions?-set!)

  ; effects : syntax
  ;   Shared access to the audio engine that sends music and sound-effect commands to its worker.
  (define-state-link effects effects-ref effects-set!)

  ; extra-catch-up-ticks : syntax
  ;   Shared access to the number of simulation ticks executed beyond the first tick of a timer
  ;   callback.
  (define-state-link extra-catch-up-ticks extra-catch-up-ticks-ref extra-catch-up-ticks-set!)

  ; failed? : syntax
  ;   Shared access to the flag that stops normal servicing after a fatal renderer error.
  (define-state-link failed? failed?-ref failed?-set!)

  ; fight : syntax
  ;   Shared access to the active fight simulation, or #f before a fight has been prepared.
  (define-state-link fight fight-ref fight-set!)

  ; fight-error : syntax
  ;   Shared access to the error text shown when fight resources or initialization fail.
  (define-state-link fight-error fight-error-ref fight-error-set!)

  ; fight-pause-phase? : syntax
  ;   Shared access to the latched bit-4 phase used for paused HUD blinking.
  (define-state-link fight-pause-phase? fight-pause-phase?-ref fight-pause-phase?-set!)

  ; fight-pause-start-ms : syntax
  ;   Shared access to the monotonic reference time used for paused HUD blinking.
  (define-state-link fight-pause-start-ms fight-pause-start-ms-ref fight-pause-start-ms-set!)

  ; input : syntax
  ;   Shared access to the held keyboard controls and input-edge state for the local player.
  (define-state-link input input-ref input-set!)

  ; leaf-panel-backgrounds : syntax
  ;   Shared access to the precomposited backgrounds used by the leaf-eater capture panels.
  (define-state-link leaf-panel-backgrounds leaf-panel-backgrounds-ref leaf-panel-backgrounds-set!)

  ; match-sources : syntax
  ;   Shared access to the vector assigning each human fighter a keyboard or controller source.
  (define-state-link match-sources match-sources-ref match-sources-set!)

  ; max-timer-gap-ms : syntax
  ;   Shared access to the longest observed interval between game timer callbacks since diagnostics
  ;   reset.
  (define-state-link max-timer-gap-ms max-timer-gap-ms-ref max-timer-gap-ms-set!)

  ; music? : syntax
  ;   Shared access to the flag enabling music playback independently of effect volume.
  (define-state-link music? music?-ref music?-set!)

  ; pause-control : syntax
  ;   Shared access to the controller for manual pause, animated fight pause and forced freezes.
  (define-state-link pause-control pause-control-ref pause-control-set!)

  ; paused? : syntax
  ;   Shared access to the application freeze flag checked before simulation updates.
  (define-state-link paused? paused?-ref paused?-set!)

  ; periscope-recorded-count : syntax
  ;   Shared access to the number of periscope frames recorded so far.
  (define-state-link periscope-recorded-count periscope-recorded-count-ref
    periscope-recorded-count-set!)

  ; periscope-recording : syntax
  ;   Shared access to the recorded periscope frames awaiting playback or PNG export.
  (define-state-link periscope-recording periscope-recording-ref periscope-recording-set!)

  ; periscope-showcase-state : syntax
  ;   Shared access to the independent periscope scripts shown together in capture mode.
  (define-state-link periscope-showcase-state periscope-showcase-state-ref
    periscope-showcase-state-set!)

  ; player-hit? : syntax
  ;   Shared access to the flag enabling fighter-body hit detection in the ball bonus.
  (define-state-link player-hit? player-hit?-ref player-hit?-set!)

  ; previous-ms : syntax
  ;   Shared access to the monotonic timestamp from which the next simulation interval is measured.
  (define-state-link previous-ms previous-ms-ref previous-ms-set!)

  ; remainder-ms : syntax
  ;   Shared access to the elapsed time left over after complete simulation ticks have been serviced.
  (define-state-link remainder-ms remainder-ms-ref remainder-ms-set!)

  ; restart-trace-pending? : syntax
  ;   Shared access to the flag deferring trace recording until the restart audio reserve has drained.
  (define-state-link restart-trace-pending? restart-trace-pending?-ref restart-trace-pending?-set!)

  ; restart-until-ms : syntax
  ;   Shared access to the monotonic deadline for the temporary audio reserve delay after restart.
  (define-state-link restart-until-ms restart-until-ms-ref restart-until-ms-set!)

  ; scene : syntax
  ;   Shared access to the active presentation selector, such as title, fight, bonus, bomb or
  ;   highscores.
  (define-state-link scene scene-ref scene-set!)

  ; score-closing? : syntax
  ;   Shared access to the flag holding window shutdown until the high-score store has finished
  ;   saving.
  (define-state-link score-closing? score-closing?-ref score-closing?-set!)

  ; session : syntax
  ;   Shared access to the installed ball bonus session, from practice or campaign progression.
  (define-state-link session session-ref session-set!)

  ; solo-pad : syntax
  ;   Shared access to the SDL instance ID of the controller selected for solo play, or #f.
  (define-state-link solo-pad solo-pad-ref solo-pad-set!)

  ; sounds? : syntax
  ;   Shared access to the flag enabling audible sound effects.
  (define-state-link sounds? sounds?-ref sounds?-set!)

  ; title : syntax
  ;   Shared access to the title animation model, or #f when its presentation is not active.
  (define-state-link title title-ref title-set!)

  ; title-start-ms : syntax
  ;   Shared access to the monotonic deadline for starting the title animation in sync with audio.
  (define-state-link title-start-ms title-start-ms-ref title-start-ms-set!)

  ; title-unavailable? : syntax
  ;   Shared access to the flag preventing repeated initialization attempts after a title resource
  ;   failure.
  (define-state-link title-unavailable? title-unavailable?-ref title-unavailable?-set!)

  ; trace-state : syntax
  ;   Shared access to the active GUI event-timing recorder.
  (define-state-link trace-state trace-state-ref trace-state-set!)

  ; view : syntax
  ;   Shared access to the game canvas receiving input events and frame requests.
  (define-state-link view view-ref view-set!)

  ; water-state : syntax
  ;   Shared access to the row phases and wave deltas used by the sun reflection and shoreline.
  (define-state-link water-state water-state-ref water-state-set!)

  ; ticker : (or/c #f (is-a?/c timer%))
  ;   The GUI timer driving input polling, simulation and frame requests.
  (define ticker #f)

  ; bonus-single-step! : (integer-in 0 31) -> (or/c void? #f effect-intent?)
  ;   Advances practice scenery/captures and ball physics, discards practice awards and returns the
  ;   tick's sound intent.
  (define (bonus-single-step! code)
    (unless (or failed? closed?)
      (scenery-service-step!)
      ;; Sample EACH logical 50 Hz tick, not GPU callbacks. A skipped or
      ;; coalesced render therefore cannot omit poses from the diagnostic.
      (when periscope-showcase-state
        (periscope-showcase-step! periscope-showcase-state)
        (vector-set!
         periscope-recording periscope-recorded-count
         (captured-periscope-frame
          (periscope-showcase-views periscope-showcase-state)
          (for/vector ([row (in-range 21)])
            (water-reflection-frame water-state row))
          (for/vector ([point (in-range 18)])
            (water-shore-frame water-state point))))
        (set! periscope-recorded-count (add1 periscope-recorded-count))
        (when (= periscope-recorded-count periscope-capture-length)
          (set! periscope-showcase-state #f)
          (begin-periscope-export!)))
      (when ambient-showcase-state
        (when leaf-panel-backgrounds
          ;; Erase yesterday's crawler footprint, before its next pose.
          ;; Capture each panel's independent leaf pixels without affecting
          ;; normal scenery, the other ambient captures or the ball game.
          (for ([panel (in-list leaf-ambient-panels)]
                [bg (in-vector leaf-panel-backgrounds)])
            (for ([view (in-list (ambient-showcase-views ambient-showcase-state panel))])
              (background-erase-crawler-trail!
               bg (ambient-view-x view) (ambient-view-y view)))))
        (ambient-showcase-step! ambient-showcase-state)
        (vector-set!
         ambient-recording ambient-recorded-count
         (captured-ambient-frame
          (for/list ([panel (in-list ambient-panel-order)])
            (ambient-showcase-views ambient-showcase-state panel))
          (for/vector ([row (in-range 21)])
            (water-reflection-frame water-state row))
          (for/vector ([point (in-range 18)])
            (water-shore-frame water-state point))
          (and leaf-panel-backgrounds
               (for/list ([bg (in-vector leaf-panel-backgrounds)])
                 (append*
                  (for/list ([leaf (in-list (background-world-grounded bg))])
                    (grounded-leaf-visible-parts leaf)))))))
        (set! ambient-recorded-count (add1 ambient-recorded-count))
        (when (= ambient-recorded-count ambient-capture-target)
          (set! ambient-showcase-state #f)
          (begin-ambient-export!)))
      (define intent
        (bonus-step! session code
                     #:collisions? collisions? #:player-hit? player-hit?
                     #:trace (and audio-trace-state trace-bonus-sound!)))
      (bonus-take-awards! session)
      intent))

  ; title-single-step! : -> void?
  ;   Advances title animation and its idle-loop transition, falling back to ball practice if title
  ;   service fails.
  (define (title-single-step!)
    (with-handlers ([exn:fail?
                     (lambda (e)
                       (set! title-unavailable? #t)
                       (eprintf "IK+ title stopped: ~a. Starting the bonus round.\n"
                                (exn-message e))
                       (enter-bonus!))])
      (define started (and trace-state (current-inexact-milliseconds)))
      (when (title-finished? title) (title-reset! title))
      (define transition (attract-title-step! attract title))
      (when trace-state (trace-title-span! 'title-step started (current-inexact-milliseconds)))
      (when (eq? transition 'begin-demo)
        (record-attract! 'attract-complete 'title)
        (enter-demo!))))

  ; mark-fight-error! : exn:fail? -> void?
  ;   Records the first campaign failure, clears pending audio and refreshes the recoverable error
  ;   screen.
  (define (mark-fight-error! e)
    (unless fight-error
      (set! fight-error (exn-message e))
      (effects-reset! effects)
      (eprintf "IK+ campaign stopped: ~a\n" fight-error)
      (refresh-labels!)
      (request-frame!)))

  ; campaign-single-step! : (vectorof (integer-in 0 31)) -> (or/c #f effect-intent?)
  ;   Services progression and installs each fight, bonus or initials-entry transition, returning the
  ;   tick's sound intent.
  (define (campaign-single-step! codes)
    (and (not fight-error) campaign
         (with-handlers ([exn:fail? (lambda (e) (mark-fight-error! e) #f)])
           (define result
             (campaign-step! campaign codes
                             #:scenery-step! scenery-service-step!
                             #:trace (and (or trace-state audio-trace-state)
                                          trace-campaign-event!)
                             #:bonus-trace (and audio-trace-state trace-bonus-sound!)))
           (define transition (campaign-service-transition result))
           (cond
             [(campaign-match-over? transition)
              (when (= (campaign-match-over-generation transition) (campaign-generation campaign))
                (enter-highscores! 'solo #:origin 'campaign #:handoff transition))]
             [(or (eq? transition 'title) (fight-demo-finished? transition)) (enter-title!)]
             [(eq? transition 'enter-bonus)
              (effects-reset! effects)
              (if (eq? (campaign-bonus-kind campaign) 'bomb)
                  (begin (set! bomb-current (campaign-bonus-session campaign))
                         (finish-scene-change! 'bomb #:automatic? #t))
                  (begin (install-bonus-session! (campaign-bonus-session campaign))
                         (finish-scene-change! 'bonus #:automatic? #t)))]
             [(eq? transition 'next-turn)
              (if (bomb-scene?)
                  (set! bomb-current (campaign-bonus-session campaign))
                  (install-bonus-session! (campaign-bonus-session campaign)))
              (consume-scene-input! 'participant)
              (reset-clock!)
              (refresh-labels!)]
             [(eq? transition 'resume-fight)
              (effects-reset! effects)
              (install-bonus-session! #f)
              (set! bomb-current #f)
              (when bomb-renderer (bomb-renderer-close! bomb-renderer))
              (finish-scene-change! 'fight #:automatic? #t)])
           (campaign-service-intent result))))

  ; demo-single-step! : -> (or/c #f effect-intent?)
  ;   Advances the all-computer fight and transfers its presentation to automatic score browsing when
  ;   finished.
  (define (demo-single-step!)
    (with-handlers ([exn:fail? (lambda (e) (fail-attract! 'demo e) #f)])
      (when fight-error (error 'demo "~a" fight-error))
      (define-values (intent transition)
        (attract-fight-step! attract fight
                             #:scenery-step! scenery-service-step!
                             #:trace (and (or trace-state audio-trace-state) trace-fight-event!)))
      (cond [(eq? transition 'begin-score-browser)
             (record-attract! 'attract-complete 'demo)
             (enter-highscores! #:origin 'attract #:handoff (capture-attract-score attract fight))
             #f]
            [else intent])))

  ; game-single-step! : -> (or/c void? #f effect-intent?)
  ;   Routes each player's assigned controls to the active campaign or practice model and services one
  ;   simulation tick.
  (define (game-single-step!)
    (cond
      [(highscore-scene?) (highscore-single-step!) #f]
      [(demo-scene?) (demo-single-step!)]
      [campaign
       (define codes
         (if match-sources
             (for/vector #:length 3 ([source (in-vector match-sources)])
               (controls-fight-code (player-input-controls input source)))
             (vector (controls-fight-code (player-input-controls input 'keyboard
                                                                 solo-pad)) #x0f #x0f)))
       (when trace-state
         (define slot (campaign-participant campaign))
         (trace-input! 'input-tick #f #:slot (or slot (and (not match-sources) 0))
                       #:code (vector-ref codes (or slot 0)) #:codes codes))
       (campaign-single-step! codes)]
      [else
       (define c (player-input-controls input 'keyboard solo-pad))
       (define code (if (practice-bonus?) (controls-shield-nibble c) (controls-fight-code c)))
       (trace-input! 'input-tick #f #:slot 0 #:code code #:codes (and trace-state (vector
                                                                                   code #x0f #x0f)))
       (cond [(practice-bomb?)
              (scenery-service-step!)
              (bomb-step! bomb-practice code #:trace (and audio-trace-state trace-bonus-sound!))]
             [(practice-bonus?) (bonus-single-step! code)]
             [else #f])]))

  ; service-single-step! : -> (or/c void? #f effect-intent?)
  ;   Advances one logical service tick and publishes the resulting scene state.
  (define (service-single-step!)
    (unless (capture-active?)
      (christmas-step! christmas #:weather? background-animations?))
    (if (title-scene?)
        (begin (title-single-step!) #f)
        (game-single-step!)))

  ; step-without-playback! : -> void?
  ;   Advances the current scene manually without scheduling normal audio playback.
  (define (step-without-playback!)
    (define intent (service-single-step!))
    (when (and intent audio-trace-state)
      (audio-trace-program! audio-trace-state (effects-engine-generation effects)
                            intent 'suppressed-output #f)))

  ; make-game-timer! : -> void?
  ;   Creates the GUI timer that drains elapsed 20 ms steps, then requests a frame.
  (define (make-game-timer!)
    (set! ticker
          (new timer% [notify-callback
                       (lambda ()
                         (define trace-start
                           (and trace-state (current-inexact-milliseconds)))
                         ;; Poll even if paused or the title/restart is waiting.
                         ;; Dispatch first: an action can reset the clock.
                         (service-controller!)
                         (define now (current-inexact-monotonic-milliseconds))
                         (sync-audio-pause!)
                         ;; Blink the pause label without stepping the models.
                         (define pause-tick (and fight-pause-start-ms (fight-pause-tick)))
                         (when (and pause-tick (not fight-error))
                           (define elapsed
                             (inexact->exact
                              (floor (/ (- now fight-pause-start-ms) step-ms))))
                           (define phase? (bitwise-bit-set? (+ pause-tick elapsed) 4))
                           (unless (eq? phase? fight-pause-phase?)
                             (set! fight-pause-phase? phase?)
                             (request-frame!)))
                         (when title-start-ms
                           (cond
                             [(not (and sounds? music?)) (set! title-start-ms #f)]
                             [(>= now title-start-ms)
                              (set! previous-ms (max previous-ms title-start-ms))
                              (set! title-start-ms #f)]))
                         (when (and restart-until-ms (>= now restart-until-ms))
                           (set! restart-until-ms #f)
                           (when (bonus-scene?) (reset-clock!))
                           (when restart-trace-pending?
                             (set! restart-trace-pending? #f)
                             (trace-restart!)))
                         (define callback-clock-revision clock-revision)
                         (define tick-gap (- now previous-ms))
                         (unless (or paused? failed? closed? score-closing? title-start-ms
                                     (and restart-until-ms (bonus-scene?)))
                           ;; Bound catch-up after a stalled UI thread.
                           (set! max-timer-gap-ms
                                 (max max-timer-gap-ms (max 0.0 tick-gap)))
                           (when (and trace-state (title-scene?) (> tick-gap 100.0))
                             (define wall-now (current-inexact-milliseconds))
                             (trace-title-span! 'title-time-dropped (- wall-now (-
                                                                                 tick-gap
                                                                                 100.0))
                                                wall-now))
                           (when (and trace-state (or campaign (demo-scene?)) (> tick-gap 100.0))
                             (define wall-now (current-inexact-milliseconds))
                             (trace-gui-span! trace-state (if (fight-scene?) 'fight-time-dropped
                                                              'bonus-time-dropped)
                                              (- wall-now (- tick-gap 100.0)) wall-now))
                           (set! remainder-ms (+ remainder-ms (min 100.0 (max 0.0 tick-gap))))
                           (let ([steps (min 5 (inexact->exact (floor (/ remainder-ms
                                                                         step-ms))))])
                             (set! remainder-ms (- remainder-ms (* steps step-ms)))
                             (when (positive? steps)
                               (define latest #f)
                               (define latest-due #f)
                               (define stepping-scene scene)
                               (define stepping-revision (and campaign (campaign-revision
                                                                        campaign)))
                               (define stepping-attract-generation
                                 (attract-session-generation attract))
                               (define stepping-effect-generation
                                 (effects-engine-generation effects))
                               (define stepping-fight-pause (and fight
                                                                 (fight-pause-active? fight)))
                               (define stepping-pause-revision (pause-control-revision
                                                                pause-control))
                               (define batch-remainder remainder-ms)
                               (define executed 0)
                               (define (same-turn?)
                                 (and (eq? scene stepping-scene)
                                      (eqv? stepping-revision (and campaign
                                                                   (campaign-revision campaign)))
                                      (= stepping-attract-generation
                                         (attract-session-generation attract))
                                      (eq? stepping-fight-pause (and fight
                                                                     (fight-pause-active? fight)))
                                      (= stepping-pause-revision (pause-control-revision
                                                                  pause-control))
                                      (= callback-clock-revision clock-revision)))
                               (for ([i (in-range steps)] #:break (not (same-turn?)))
                                 (set! executed (add1 executed))
                                 (define capturing? (capture-active?))
                                 (define intent (service-single-step!))
                                 ;; Drop older intents at a participant change,
                                 ;; but keep a shared bonus sound promoted on
                                 ;; the service that completed the previous turn.
                                 (unless (same-turn?) (set! latest #f))
                                 (when intent
                                   (define due (if (same-turn?)
                                                   (- now batch-remainder (* (- steps i
                                                                                1) step-ms))
                                                   now))
                                   (define suppress? (or capturing? (not sounds?)))
                                   (when audio-trace-state
                                     (audio-trace-program!
                                      audio-trace-state (effects-engine-generation effects) intent
                                      (if suppress? 'suppressed-output 'programmed) due))
                                   (unless suppress?
                                     (set! latest intent)
                                     (set! latest-due due))))
                               (when (and (> executed 1) (= callback-clock-revision
                                                            clock-revision))
                                 (set! extra-catch-up-ticks (+ extra-catch-up-ticks (sub1
                                                                                     executed)))
                                 (set! catch-up-bursts (add1 catch-up-bursts)))
                               (when (and sounds? (not (capture-active?)))
                                 (when (eq? (effects-engine-status effects) 'idle)
                                   (effects-start! effects))
                                 (when (and latest (eq? scene stepping-scene)
                                            (= stepping-effect-generation
                                               (effects-engine-generation effects))
                                            (not fight-error))
                                   (define audio-start (and trace-state
                                                            (current-inexact-milliseconds)))
                                   (effects-submit! effects latest latest-due)
                                   (when trace-state
                                     (trace-gui-span! trace-state 'audio-submit
                                                      audio-start
                                                      (current-inexact-milliseconds)))))
                               (request-frame!))))
                         (unless (or failed? closed?) (maybe-refresh-labels!))
                         (when (= callback-clock-revision clock-revision)
                           (set! previous-ms now))
                         (when trace-state
                           (trace-gui-span! trace-state 'timer-notify
                                            trace-start
                                            (current-inexact-milliseconds))))])))

  ; ticker-ref : -> (or/c #f (is-a?/c timer%))
  ;   Returns the GUI timer driving input polling, simulation and frame requests.
  (define (ticker-ref) ticker)

  ; ticker-set! : (or/c #f (is-a?/c timer%)) -> void?
  ;   Replaces the GUI timer driving input polling, simulation and frame requests.
  (define (ticker-set! value) (set! ticker value)))
