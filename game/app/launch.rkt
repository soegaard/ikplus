#lang racket

;;; Application / Per-Window Composition

;; Assembles one desktop application from ordinary module constructors. Each call creates fresh scene,
;; input, timing, presentation and lifecycle state. launch is the public entry point used by the
;; command line and native integration tests.
;;
;; Constructors take explicit keyword configuration and callback arguments and return immutable
;; records of procedures. The procedures close over private mutable state; queries read current values
;; rather than copies taken during construction. The coordinator in actions.rkt sequences user
;; commands across owners. No component imports another application component to obtain its instance.
;;
;; Already constructed components supply their procedures directly. A lambda delays access to a
;; component constructed later, allowing runtime callback cycles without a cyclic require graph or a
;; global service registry. These forwarding callbacks must not run during construction. Their fixed
;; argument lists preserve optional and keyword protocols without allocating argument lists on every
;; tick.
;;
;; launch validates configuration, constructs the records in dependency order, then calls start-game!
;; only after every callback target exists. Startup acquires native resources and rolls back on
;; failure; lifecycle handles normal shutdown. Controller and score-store factories, frame inspection
;; and pause controls remain injectable for tests.

(require "options.rkt"
         "../game/players.rkt"
         "../input/controller.rkt"
         "../highscore/store.rkt"
         "clock.rkt"
         "actions.rkt"
         "audio.rkt"
         "scenes.rkt"
         "scores.rkt"
         "input.rkt"
         "pause.rkt"
         "lifecycle.rkt"
         "theme.rkt"
         "scenery.rkt"
         "../diagnostics/timing.rkt"
         "../diagnostics/trace-session.rkt"
         "../diagnostics/captures/periscope.rkt"
         "../diagnostics/captures/ambient.rkt"
         "../diagnostics/captures/session.rkt"
         "../diagnostics/window.rkt"
         "presenter.rkt"
         "../scenery/render.rkt"
         "../bonus/ball/render.rkt"
         "window.rkt"
         "service.rkt"
         "startup.rkt")
(provide launch)

; launch : [(or/c 'auto 'gpu 'raster)] [(or/c 'auto 'metal 'opengl 'direct3d)] [(or/c #f
;     path-string?)] [boolean?] [boolean?] [(or/c #f 'fish 'spider 'crawler 'leaf-eater 'bird
;     'pacman)] [boolean?] [boolean?] [boolean?] [boolean?] [#:audio-trace (or/c #f path-string?)]
;     [#:audio-gain (real-in 0 1)] [#:music? boolean?] [#:music-gain (real-in 0 1)] [#:sound?
;     boolean?] [#:christmas? boolean?] [#:skip-title? boolean?] [#:fight? boolean?] [#:demo?
;     boolean?] [#:fight-speed (integer-in 0 4)] [#:fight-seed (integer-in 0 #xffffffff)]
;     [#:high-scores? boolean?] [#:high-scores-file path-string?] [#:bomb? boolean?]
;     [#:bomb-difficulty (integer-in 0 7)] [#:bomb-seed (integer-in 0 #xffffffff)] [#:players
;     (integer-in 1 3)] [#:controller (or/c 'auto 'off)] [#:controller-guid (or/c #f string?)]
;     [#:controller-mappings (or/c #f path-string?)] [#:on-attract-event (or/c #f (-> attract-event?
;     void?))] [#:inspect-frame (or/c #f (-> symbol? christmas-view? boolean? boolean? (or/c #f (->
;     bytes?)) void?))] [#:test-controls (or/c #f (-> (->* (boolean?) (#:reason symbol?) void?)
;     any/c))] [#:trace-ms exact-positive-integer?] [#:open-controller (->* () (#:mode (or/c 'auto
;     'off) #:guid (or/c #f string?) #:mappings (or/c #f path-string?) #:all? boolean?) controller?)]
;     [#:start-score-store (-> path-string? (vectorof score-row?) (-> highscore-update? any/c)
;     async-channel?)] -> (is-a?/c frame%)
;   Creates one independently owned game window; closes acquired resources if startup fails.
(define (launch [renderer 'auto]
                [backend 'auto]
                [event-trace-path #f]
                [start-fullscreen? #f]
                [auto-periscope-capture? #f]
                [initial-ambient #f]
                [auto-ambient-capture? #f]
                [auto-bird-capture? #f]
                [auto-pacman-capture? #f]
                [auto-leaf-capture? #f]
                #:audio-trace [audio-trace-path #f]
                #:audio-gain [audio-gain 1/4]
                #:music? [initial-music? #t]
                #:music-gain [music-gain 1]
                #:sound? [sound? #t]
                #:christmas? [initial-christmas? #f]
                #:skip-title? [skip-title? #f]
                #:fight? [direct-fight? #f]
                #:demo? [direct-demo? #f]
                #:fight-speed [initial-fight-speed 2]
                #:fight-seed [fight-seed #x1988]
                #:high-scores? [direct-highscores? #f]
                #:high-scores-file [score-file (default-highscore-path)]
                #:bomb? [direct-bomb? #f]
                #:bomb-difficulty [bomb-difficulty 0]
                #:bomb-seed [bomb-seed #x1988]
                #:players [initial-player-count 1]
                #:controller [controller-mode 'auto]
                #:controller-guid [controller-guid #f]
                #:controller-mappings [controller-mappings #f]
                #:on-attract-event [on-attract-event #f]
                ;; Test-support hooks for bounded native captures.
                #:inspect-frame [inspect-frame #f]
                #:test-controls [test-controls #f]
                #:trace-ms [trace-ms 5000]
                #:open-controller [open-game-controller open-controller]
                #:start-score-store [start-score-store start-highscore-store])
  (unless (memq renderer '(auto gpu raster))
    (raise-argument-error 'launch "'auto, 'gpu, or 'raster" renderer))
  (unless (memq backend '(auto metal opengl direct3d))
    (raise-argument-error 'launch "'auto, 'metal, 'opengl, or 'direct3d" backend))
  (check-christmas-options initial-christmas?
                           initial-ambient
                           auto-periscope-capture?
                           auto-ambient-capture?)
  (validate-player-options
   initial-player-count
   controller-mode
   (or skip-title? direct-bomb? initial-ambient auto-periscope-capture? auto-ambient-capture?))
  (when (and (not (if (eq? renderer 'auto)
                      (eq? (system-type 'os) 'macosx)
                      (eq? renderer 'gpu)))
             (not (eq? backend 'auto)))
    (error 'launch "--backend requires the GPU renderer"))

  ; clock : game-clock?
  ;   Maintains the elapsed-time accumulator and restart generation for one game timer.
  (define clock (make-game-clock))

  ; actions : game-actions?
  ;   Routes user commands to the owning component and sequences restart input consumption.
  (define actions
    (make-game-actions
     #:advance-one! (lambda () ((pause-controller-advance-one! pause)))
     #:close-window! (lambda () ((game-lifecycle-close-window! lifecycle)))
     #:consume-scene-input! (lambda ([reason 'scene])
                              ((input-controller-consume-scene-input! input) reason))
     #:debug-window-ref (lambda () ((diagnostics-window-debug-window-ref diagnostics)))
     #:deflect-selected! (lambda () ((scene-controller-deflect-selected! scenes)))
     #:enter-bomb! (lambda () ((scene-controller-enter-bomb! scenes)))
     #:enter-bonus! (lambda (#:fallback? [fallback? #f])
                      ((scene-controller-enter-bonus! scenes) #:fallback? fallback?))
     #:enter-highscores!
     (lambda ([source 'keyboard] #:origin [origin 'manual] #:handoff [handoff #f])
       ((score-controller-enter-highscores! scores) source #:origin origin #:handoff handoff))
     #:enter-title! (lambda (#:automatic? [automatic? #f]
                             #:setup [next-setup #f]
                             #:reason [reason 'return-title]
                             #:fresh? [fresh? #f])
                      ((scene-controller-enter-title! scenes) #:automatic? automatic?
                                                              #:setup next-setup
                                                              #:reason reason
                                                              #:fresh? fresh?))
     #:fight-ref (lambda () ((scene-controller-fight-ref scenes)))
     #:next-spawn! (lambda () ((pause-controller-next-spawn! pause)))
     #:refresh-labels! (lambda () ((diagnostics-window-refresh-labels! diagnostics)))
     #:restart-scene! (lambda () ((scene-controller-restart-scene! scenes)))
     #:save-event-trace! (lambda () ((trace-controller-save-event-trace! trace)))
     #:score-session-ref (lambda () ((score-controller-score-session-ref scores)))
     #:select-ball! (lambda (slot) ((scene-controller-select-ball! scenes) slot))
     #:set-fight-speed! (lambda (choice) ((scene-controller-set-fight-speed! scenes) choice))
     #:start-selected-game! (lambda (source) ((scene-controller-start-selected-game! scenes) source))
     #:toggle-collisions! (lambda () ((scene-controller-toggle-collisions! scenes)))
     #:toggle-fps-visible! (lambda () ((game-presenter-toggle-fps-visible! presenter)))
     #:toggle-music! (lambda () ((audio-controller-toggle-music! audio)))
     #:toggle-pause! (lambda () ((pause-controller-toggle-pause! pause)))
     #:toggle-player-hit! (lambda () ((scene-controller-toggle-player-hit! scenes)))
     #:toggle-scenery! (lambda () ((scenery-controller-toggle-scenery! scenery)))
     #:toggle-selection-box! (lambda () ((scene-controller-toggle-selection-box! scenes)))
     #:toggle-sounds! (lambda () ((audio-controller-toggle-sounds! audio)))))

  ; audio : audio-controller?
  ;   Connects application sound/music preferences and pause state to the audio engine.
  (define audio
    (make-audio-controller
     #:audio-gain audio-gain
     #:initial-christmas? initial-christmas?
     #:initial-music? initial-music?
     #:music-gain music-gain
     #:sound? sound?
     #:audio-trace-state-ref (lambda () ((trace-controller-audio-trace-state-ref trace)))
     #:bomb-practice-ref (lambda () ((scene-controller-bomb-practice-ref scenes)))
     #:campaign-ref (lambda () ((scene-controller-campaign-ref scenes)))
     #:capture-active? (lambda () ((capture-status-capture-active? captures)))
     #:closed?-ref (lambda () ((game-lifecycle-closed?-ref lifecycle)))
     #:demo-scene? (lambda () ((scene-controller-demo-scene? scenes)))
     #:failed?-ref (lambda () ((game-lifecycle-failed?-ref lifecycle)))
     #:fight-ref (lambda () ((scene-controller-fight-ref scenes)))
     #:paused?-ref (lambda () ((pause-controller-paused?-ref pause)))
     #:practice-bomb? (lambda () ((scene-controller-practice-bomb? scenes)))
     #:practice-bonus? (lambda () ((scene-controller-practice-bonus? scenes)))
     #:refresh-labels! (lambda () ((diagnostics-window-refresh-labels! diagnostics)))
     #:session-ref (lambda () ((scene-controller-session-ref scenes)))
     #:title-start-ms-ref (lambda () ((scene-controller-title-start-ms-ref scenes)))
     #:title-start-ms-set! (lambda (value) ((scene-controller-title-start-ms-set! scenes) value))))

  ; scenes : scene-controller?
  ;   Creates and switches title, fight, bonus and setup models and coordinates campaign restarts.
  (define scenes
    (make-scene-controller
     #:auto-ambient-capture? auto-ambient-capture?
     #:auto-periscope-capture? auto-periscope-capture?
     #:bomb-difficulty bomb-difficulty
     #:bomb-seed bomb-seed
     #:direct-bomb? direct-bomb?
     #:direct-demo? direct-demo?
     #:direct-fight? direct-fight?
     #:direct-highscores? direct-highscores?
     #:fight-seed fight-seed
     #:initial-ambient initial-ambient
     #:initial-fight-speed initial-fight-speed
     #:initial-player-count initial-player-count
     #:skip-title? skip-title?
     #:audio-trace-state-ref (lambda () ((trace-controller-audio-trace-state-ref trace)))
     #:bomb-renderer-ref (lambda () ((game-presenter-bomb-renderer-ref presenter)))
     #:bomb-renderer-set! (lambda (value) ((game-presenter-bomb-renderer-set! presenter) value))
     #:callback-rate-set! (lambda (value) ((timing-monitor-callback-rate-set! timing) value))
     #:cancel-ambient-capture! (lambda () ((ambient-capture-cancel-ambient-capture! ambient)))
     #:cancel-periscope-capture! (lambda () ((periscope-capture-cancel-periscope-capture! periscope)))
     #:change-pause! (lambda (pause? #:reason [reason 'manual])
                       ((pause-controller-change-pause! pause) pause? #:reason reason))
     #:close-title-presentation! (lambda () ((game-presenter-close-title-presentation! presenter)))
     #:consume-scene-input! (lambda ([reason 'scene])
                              ((input-controller-consume-scene-input! input) reason))
     #:effects-ref (audio-controller-effects-ref audio)
     #:ensure-score-store! (lambda () ((score-controller-ensure-score-store! scores)))
     #:fight-renderer-ref (lambda () ((game-presenter-fight-renderer-ref presenter)))
     #:fight-renderer-set! (lambda (value) ((game-presenter-fight-renderer-set! presenter) value))
     #:fps-start-ms-set! (lambda (value) ((timing-monitor-fps-start-ms-set! timing) value))
     #:frame-count-set! (lambda (value) ((timing-monitor-frame-count-set! timing) value))
     #:gpu?-ref (lambda () ((game-presenter-gpu?-ref presenter)))
     #:leave-highscores! (lambda () ((score-controller-leave-highscores! scores)))
     #:match-sources-ref (lambda () ((input-controller-match-sources-ref input)))
     #:match-sources-set! (lambda (value) ((input-controller-match-sources-set! input) value))
     #:pad-sample (lambda (id) ((input-controller-pad-sample input) id))
     #:paused?-ref (lambda () ((pause-controller-paused?-ref pause)))
     #:record-attract! (lambda (kind [detail #f])
                         ((trace-controller-record-attract! trace) kind detail))
     #:recovery-slot-set! (lambda (value) ((input-controller-recovery-slot-set! input) value))
     #:refresh-labels! (lambda () ((diagnostics-window-refresh-labels! diagnostics)))
     #:request-frame! (lambda () ((game-presenter-request-frame! presenter)))
     #:reset-clock! (game-clock-reset-clock! clock)
     #:reset-pause! (lambda () ((pause-controller-reset-pause! pause)))
     #:reset-pause-hud! (lambda () ((pause-controller-reset-pause-hud! pause)))
     #:reset-scenery! (lambda () ((scenery-controller-reset-scenery! scenery)))
     #:reset-timing-diagnostics! (lambda () ((timing-monitor-reset-timing-diagnostics! timing)))
     #:scene-open? (lambda () ((game-lifecycle-scene-open? lifecycle)))
     #:scenery-state-ref (lambda () ((scenery-controller-scenery-state-ref scenery)))
     #:score-error-ref (lambda () ((score-controller-score-error-ref scores)))
     #:score-session-ref (lambda () ((score-controller-score-session-ref scores)))
     #:select-solo-pad! (lambda (sample) ((input-controller-select-solo-pad! input) sample))
     #:selection-box-control-ref
     (lambda () ((diagnostics-window-selection-box-control-ref diagnostics)))
     #:sounds?-ref (audio-controller-sounds?-ref audio)
     #:start-event-trace-session! (lambda () ((trace-controller-start-event-trace-session! trace)))
     #:title-renderer-set! (lambda (value) ((game-presenter-title-renderer-set! presenter) value))
     #:trace-input! (lambda (name
                             detail
                             [began #f]
                             [finished #f]
                             #:code [code #f]
                             #:codes [codes #f]
                             #:slot [slot #f]
                             #:device [id #f])
                      ((trace-controller-trace-input! trace) name
                                                             detail
                                                             began
                                                             finished
                                                             #:code code
                                                             #:codes codes
                                                             #:slot slot
                                                             #:device id))
     #:trace-restart! (lambda () ((trace-controller-trace-restart! trace)))
     #:trace-state-ref (lambda () ((trace-controller-trace-state-ref trace)))
     #:trace-title-span! (lambda (name start end)
                           ((trace-controller-trace-title-span! trace) name start end))
     #:update-scene-controls! (lambda () ((diagnostics-window-update-scene-controls! diagnostics)))
     #:window-ref (lambda () ((game-window-window-ref window)))))

  ; scores : score-controller?
  ;   Connects the Top-50 presentation and initials entry to the asynchronous persistent store.
  (define scores
    (make-score-controller
     #:fight-seed fight-seed
     #:score-file score-file
     #:start-score-store start-score-store
     #:attract-ref (scene-controller-attract-ref scenes)
     #:cancel-attract! (scene-controller-cancel-attract! scenes)
     #:close-title-presentation! (lambda () ((game-presenter-close-title-presentation! presenter)))
     #:close-window-now! (lambda () ((game-lifecycle-close-window-now! lifecycle)))
     #:closed?-ref (lambda () ((game-lifecycle-closed?-ref lifecycle)))
     #:discard-campaign! (scene-controller-discard-campaign! scenes)
     #:effects-ref (audio-controller-effects-ref audio)
     #:ensure-fight-art! (scene-controller-ensure-fight-art! scenes)
     #:enter-title! (scene-controller-enter-title! scenes)
     #:eventspace-ref (audio-controller-eventspace-ref audio)
     #:fail-attract! (scene-controller-fail-attract! scenes)
     #:fight-bank-ref (scene-controller-fight-bank-ref scenes)
     #:fight-renderer-ref (lambda () ((game-presenter-fight-renderer-ref presenter)))
     #:fight-speed-choice-ref (scene-controller-fight-speed-choice-ref scenes)
     #:finish-scene-change! (scene-controller-finish-scene-change! scenes)
     #:highscore-scene? (scene-controller-highscore-scene? scenes)
     #:input-ref (lambda () ((input-controller-input-ref input)))
     #:pad-ref (lambda () ((input-controller-pad-ref input)))
     #:pad-sample (lambda (id) ((input-controller-pad-sample input) id))
     #:record-attract! (lambda (kind [detail #f])
                         ((trace-controller-record-attract! trace) kind detail))
     #:refresh-labels! (lambda () ((diagnostics-window-refresh-labels! diagnostics)))
     #:request-frame! (lambda () ((game-presenter-request-frame! presenter)))
     #:reset-clock! (game-clock-reset-clock! clock)
     #:reset-pause-hud! (lambda () ((pause-controller-reset-pause-hud! pause)))
     #:reset-scenery! (lambda () ((scenery-controller-reset-scenery! scenery)))
     #:scene-open? (lambda () ((game-lifecycle-scene-open? lifecycle)))
     #:scenery-service-step!
     (lambda ([context #f]) ((scenery-controller-scenery-service-step! scenery) context))
     #:select-solo-pad! (lambda (sample) ((input-controller-select-solo-pad! input) sample))
     #:solo-pad-ref (lambda () ((input-controller-solo-pad-ref input)))
     #:trace-highscore! (lambda (event detail [id #f])
                          ((trace-controller-trace-highscore! trace) event detail id))
     #:trace-state-ref (lambda () ((trace-controller-trace-state-ref trace)))))

  ; input : input-controller?
  ;   Routes keyboard/controller input to assigned players and manages device-loss recovery.
  (define input
    (make-input-controller
     #:auto-ambient-capture? auto-ambient-capture?
     #:auto-periscope-capture? auto-periscope-capture?
     #:controller-guid controller-guid
     #:controller-mappings controller-mappings
     #:controller-mode controller-mode
     #:open-game-controller open-game-controller
     #:attract-active? (scene-controller-attract-active? scenes)
     #:attract-playback? (scene-controller-attract-playback? scenes)
     #:campaign-ref (scene-controller-campaign-ref scenes)
     #:cancel-fight-pause-request! (lambda () ((pause-controller-cancel-fight-pause-request! pause)))
     #:capture-active? (lambda () ((capture-status-capture-active? captures)))
     #:change-pause! (lambda (pause? #:reason [reason 'manual])
                       ((pause-controller-change-pause! pause) pause? #:reason reason))
     #:choose-player-count! (scene-controller-choose-player-count! scenes)
     #:christmas-activation-ref (lambda () ((theme-controller-christmas-activation-ref theme)))
     #:closed?-ref (lambda () ((game-lifecycle-closed?-ref lifecycle)))
     #:dispatch-scene-action! (game-actions-dispatch-scene-action! actions)
     #:enter-highscores! (score-controller-enter-highscores! scores)
     #:enter-title! (scene-controller-enter-title! scenes)
     #:failed?-ref (lambda () ((game-lifecycle-failed?-ref lifecycle)))
     #:fight-ref (scene-controller-fight-ref scenes)
     #:highscore-scene? (scene-controller-highscore-scene? scenes)
     #:pause-control-ref (lambda () ((pause-controller-pause-control-ref pause)))
     #:paused?-ref (lambda () ((pause-controller-paused?-ref pause)))
     #:player-count-ref (scene-controller-player-count-ref scenes)
     #:refresh-labels! (lambda () ((diagnostics-window-refresh-labels! diagnostics)))
     #:replace-setup! (scene-controller-replace-setup! scenes)
     #:request-frame! (lambda () ((game-presenter-request-frame! presenter)))
     #:scene-open? (lambda () ((game-lifecycle-scene-open? lifecycle)))
     #:scene-ref (scene-controller-scene-ref scenes)
     #:score-closing?-ref (score-controller-score-closing?-ref scores)
     #:score-session-ref (score-controller-score-session-ref scores)
     #:score-source-ref (score-controller-score-source-ref scores)
     #:setup-action! (scene-controller-setup-action! scenes)
     #:setup-ref (scene-controller-setup-ref scenes)
     #:start-selected-game! (scene-controller-start-selected-game! scenes)
     #:title-scene? (scene-controller-title-scene? scenes)
     #:trace-input! (lambda (name
                             detail
                             [began #f]
                             [finished #f]
                             #:code [code #f]
                             #:codes [codes #f]
                             #:slot [slot #f]
                             #:device [id #f])
                      ((trace-controller-trace-input! trace) name
                                                             detail
                                                             began
                                                             finished
                                                             #:code code
                                                             #:codes codes
                                                             #:slot slot
                                                             #:device id))
     #:trace-state-ref (lambda () ((trace-controller-trace-state-ref trace)))))

  ; pause : pause-controller?
  ;   Coordinates manual freezes, animated fight pause and audio/clock/input synchronization.
  (define pause
    (make-pause-controller
     #:bomb-scene? (scene-controller-bomb-scene? scenes)
     #:bonus-scene? (scene-controller-bonus-scene? scenes)
     #:campaign-ref (scene-controller-campaign-ref scenes)
     #:consume-scene-input! (input-controller-consume-scene-input! input)
     #:controller-disconnected?-set! (input-controller-controller-disconnected?-set! input)
     #:fight-ref (scene-controller-fight-ref scenes)
     #:fight-scene? (scene-controller-fight-scene? scenes)
     #:highscore-scene? (scene-controller-highscore-scene? scenes)
     #:last-render-finished-ms-set!
     (lambda (value) ((timing-monitor-last-render-finished-ms-set! timing) value))
     #:pause-button-ref (lambda () ((diagnostics-window-pause-button-ref diagnostics)))
     #:practice-bonus? (scene-controller-practice-bonus? scenes)
     #:recovery-slot-ref (input-controller-recovery-slot-ref input)
     #:refresh-labels! (lambda () ((diagnostics-window-refresh-labels! diagnostics)))
     #:request-frame! (lambda () ((game-presenter-request-frame! presenter)))
     #:reset-clock! (game-clock-reset-clock! clock)
     #:score-origin-ref (score-controller-score-origin-ref scores)
     #:score-session-ref (score-controller-score-session-ref scores)
     #:service-single-step! (lambda () ((game-service-service-single-step! service)))
     #:session-ref (scene-controller-session-ref scenes)
     #:simulation-ref (scene-controller-simulation-ref scenes)
     #:step-without-playback! (lambda () ((game-service-step-without-playback! service)))
     #:sync-audio-pause! (audio-controller-sync-audio-pause! audio)
     #:title-scene? (scene-controller-title-scene? scenes)
     #:title-start-ms-set! (scene-controller-title-start-ms-set! scenes)
     #:trace-state-ref (lambda () ((trace-controller-trace-state-ref trace)))))

  ; lifecycle : game-lifecycle?
  ;   Coordinates deferred score saving, window shutdown and native resource cleanup.
  (define lifecycle
    (make-game-lifecycle
     #:auto-ambient-capture? auto-ambient-capture?
     #:auto-periscope-capture? auto-periscope-capture?
     #:cancel-ambient-capture! (lambda () ((ambient-capture-cancel-ambient-capture! ambient)))
     #:cancel-attract! (scene-controller-cancel-attract! scenes)
     #:cancel-periscope-capture! (lambda () ((periscope-capture-cancel-periscope-capture! periscope)))
     #:christmas-activation-ref (lambda () ((theme-controller-christmas-activation-ref theme)))
     #:christmas-art-ref (lambda () ((theme-controller-christmas-art-ref theme)))
     #:close-controller! (input-controller-close-controller! input)
     #:close-presentation-surfaces!
     (lambda () ((game-presenter-close-presentation-surfaces! presenter)))
     #:close-scene-renderers! (lambda () ((game-presenter-close-scene-renderers! presenter)))
     #:debug-window-ref (lambda () ((diagnostics-window-debug-window-ref diagnostics)))
     #:discard-campaign! (scene-controller-discard-campaign! scenes)
     #:effects-ref (audio-controller-effects-ref audio)
     #:finalize-highscore! (score-controller-finalize-highscore! scores)
     #:gpu?-ref (lambda () ((game-presenter-gpu?-ref presenter)))
     #:refresh-labels! (lambda () ((diagnostics-window-refresh-labels! diagnostics)))
     #:save-event-trace! (lambda () ((trace-controller-save-event-trace! trace)))
     #:score-closing?-ref (score-controller-score-closing?-ref scores)
     #:score-closing?-set! (score-controller-score-closing?-set! scores)
     #:score-handoff-set! (score-controller-score-handoff-set! scores)
     #:score-serial-ref (score-controller-score-serial-ref scores)
     #:score-store-ref (score-controller-score-store-ref scores)
     #:ticker-ref (lambda () ((game-service-ticker-ref service)))
     #:view-ref (lambda () ((game-window-view-ref window)))
     #:window-ref (lambda () ((game-window-window-ref window)))))

  ; theme : theme-controller?
  ;   Manages Christmas activation, decorative resources and the shared weather clock.
  (define theme
    (make-theme-controller #:initial-ambient initial-ambient
                           #:initial-christmas? initial-christmas?
                           #:capture-active? (lambda () ((capture-status-capture-active? captures)))
                           #:effects-ref (audio-controller-effects-ref audio)
                           #:refresh-labels!
                           (lambda () ((diagnostics-window-refresh-labels! diagnostics)))
                           #:request-frame! (lambda () ((game-presenter-request-frame! presenter)))
                           #:sounds?-ref (audio-controller-sounds?-ref audio)
                           #:trace-input! (lambda (name
                                                   detail
                                                   [began #f]
                                                   [finished #f]
                                                   #:code [code #f]
                                                   #:codes [codes #f]
                                                   #:slot [slot #f]
                                                   #:device [id #f])
                                            ((trace-controller-trace-input! trace) name
                                                                                   detail
                                                                                   began
                                                                                   finished
                                                                                   #:code code
                                                                                   #:codes codes
                                                                                   #:slot slot
                                                                                   #:device id))))

  ; scenery : scenery-controller?
  ;   Owns courtyard animation models and services the shared scenery-event scheduler.
  (define scenery
    (make-scenery-controller
     #:initial-ambient initial-ambient
     #:background-animation-control-ref
     (lambda () ((diagnostics-window-background-animation-control-ref diagnostics)))
     #:bomb-practice-ref (scene-controller-bomb-practice-ref scenes)
     #:bomb-scene? (scene-controller-bomb-scene? scenes)
     #:bonus-scene? (scene-controller-bonus-scene? scenes)
     #:capture-active? (lambda () ((capture-status-capture-active? captures)))
     #:practice-bomb? (scene-controller-practice-bomb? scenes)
     #:practice-bonus? (scene-controller-practice-bonus? scenes)
     #:refresh-labels! (lambda () ((diagnostics-window-refresh-labels! diagnostics)))
     #:request-frame! (lambda () ((game-presenter-request-frame! presenter)))
     #:session-ref (scene-controller-session-ref scenes)
     #:trace-state-ref (lambda () ((trace-controller-trace-state-ref trace)))))

  ; timing : timing-monitor?
  ;   Collects bounded frame-gap and catch-up measurements for one game window.
  (define timing (make-timing-monitor #:paused?-ref (pause-controller-paused?-ref pause)))

  ; trace : trace-controller?
  ;   Starts, annotates and saves bounded GUI/audio trace sessions for one game window.
  (define trace
    (make-trace-controller #:audio-trace-path audio-trace-path
                           #:bomb-difficulty bomb-difficulty
                           #:event-trace-path event-trace-path
                           #:on-attract-event on-attract-event
                           #:trace-ms trace-ms
                           #:attract-playback? (scene-controller-attract-playback? scenes)
                           #:attract-ref (scene-controller-attract-ref scenes)
                           #:bomb-current-ref (scene-controller-bomb-current-ref scenes)
                           #:bomb-scene? (scene-controller-bomb-scene? scenes)
                           #:bonus-scene? (scene-controller-bonus-scene? scenes)
                           #:campaign-ref (scene-controller-campaign-ref scenes)
                           #:christmas-ref (theme-controller-christmas-ref theme)
                           #:effects-ref (audio-controller-effects-ref audio)
                           #:fight-ref (scene-controller-fight-ref scenes)
                           #:fight-scene? (scene-controller-fight-scene? scenes)
                           #:input-ref (input-controller-input-ref input)
                           #:input-source (input-controller-input-source input)
                           #:match-sources-ref (input-controller-match-sources-ref input)
                           #:pad-sample (input-controller-pad-sample input)
                           #:scene-ref (scene-controller-scene-ref scenes)
                           #:score-session-ref (score-controller-score-session-ref scores)
                           #:score-source-ref (score-controller-score-source-ref scores)
                           #:session-ref (scene-controller-session-ref scenes)
                           #:setup-ref (scene-controller-setup-ref scenes)
                           #:solo-pad-ref (input-controller-solo-pad-ref input)
                           #:title-ref (scene-controller-title-ref scenes)))

  ; periscope : periscope-capture?
  ;   Records the eight periscope showcases and exports their frozen frames with matching water
  ;   effects.
  (define periscope
    (make-periscope-capture
     #:auto-periscope-capture? auto-periscope-capture?
     #:ambient-button-ref (lambda () ((diagnostics-window-ambient-button-ref diagnostics)))
     #:ambient-export-timer-ref (lambda () ((ambient-capture-ambient-export-timer-ref ambient)))
     #:ambient-recording-ref (lambda () ((ambient-capture-ambient-recording-ref ambient)))
     #:bird-button-ref (lambda () ((diagnostics-window-bird-button-ref diagnostics)))
     #:close-window! (game-lifecycle-close-window! lifecycle)
     #:closed?-ref (game-lifecycle-closed?-ref lifecycle)
     #:cpu-art-ref (lambda () ((game-presenter-cpu-art-ref presenter)))
     #:draw-periscope-location-numbers
     (lambda (canvas font views)
       ((scenery-painter-draw-periscope-location-numbers scenery-render) canvas font views))
     #:draw-periscope-views
     (lambda (canvas effects views)
       ((scenery-painter-draw-periscope-views scenery-render) canvas effects views))
     #:draw-water-effects
     (lambda (canvas art [recorded-frame #f] #:shore? [shore? #t] #:reflection? [reflection? #t])
       ((scenery-painter-draw-water-effects scenery-render) canvas
                                                            art
                                                            recorded-frame
                                                            #:shore? shore?
                                                            #:reflection? reflection?))
     #:effects-ref (audio-controller-effects-ref audio)
     #:pacman-button-ref (lambda () ((diagnostics-window-pacman-button-ref diagnostics)))
     #:paused?-ref (pause-controller-paused?-ref pause)
     #:periscope-button-ref (lambda () ((diagnostics-window-periscope-button-ref diagnostics)))
     #:practice-bonus? (scene-controller-practice-bonus? scenes)
     #:refresh-labels! (lambda () ((diagnostics-window-refresh-labels! diagnostics)))
     #:request-frame! (lambda () ((game-presenter-request-frame! presenter)))
     #:reset-clock! (game-clock-reset-clock! clock)
     #:scenery?-set! (scenery-controller-scenery?-set! scenery)
     #:set-background-animations! (scenery-controller-set-background-animations! scenery)
     #:ticker-ref (lambda () ((game-service-ticker-ref service)))
     #:toggle-pause! (pause-controller-toggle-pause! pause)))

  ; ambient : ambient-capture?
  ;   Records ambient showcase panels and exports their frozen frames without advancing live
  ;   animation.
  (define ambient
    (make-ambient-capture
     #:auto-ambient-capture? auto-ambient-capture?
     #:ambient-button-ref (lambda () ((diagnostics-window-ambient-button-ref diagnostics)))
     #:bird-button-ref (lambda () ((diagnostics-window-bird-button-ref diagnostics)))
     #:close-window! (game-lifecycle-close-window! lifecycle)
     #:closed?-ref (game-lifecycle-closed?-ref lifecycle)
     #:cpu-art-ref (lambda () ((game-presenter-cpu-art-ref presenter)))
     #:draw-ambient-location-numbers
     (lambda (canvas font views)
       ((scenery-painter-draw-ambient-location-numbers scenery-render) canvas font views))
     #:draw-ambient-views (lambda (canvas art views)
                            ((scenery-painter-draw-ambient-views scenery-render) canvas art views))
     #:draw-leaf-parts (lambda (canvas effects parts)
                         ((scenery-painter-draw-leaf-parts scenery-render) canvas effects parts))
     #:draw-water-effects
     (lambda (canvas art [recorded-frame #f] #:shore? [shore? #t] #:reflection? [reflection? #t])
       ((scenery-painter-draw-water-effects scenery-render) canvas
                                                            art
                                                            recorded-frame
                                                            #:shore? shore?
                                                            #:reflection? reflection?))
     #:effects-ref (audio-controller-effects-ref audio)
     #:leaf-button-ref (lambda () ((diagnostics-window-leaf-button-ref diagnostics)))
     #:pacman-button-ref (lambda () ((diagnostics-window-pacman-button-ref diagnostics)))
     #:paused?-ref (pause-controller-paused?-ref pause)
     #:periscope-button-ref (lambda () ((diagnostics-window-periscope-button-ref diagnostics)))
     #:periscope-export-timer-ref (periscope-capture-periscope-export-timer-ref periscope)
     #:periscope-recording-ref (periscope-capture-periscope-recording-ref periscope)
     #:practice-bonus? (scene-controller-practice-bonus? scenes)
     #:refresh-labels! (lambda () ((diagnostics-window-refresh-labels! diagnostics)))
     #:request-frame! (lambda () ((game-presenter-request-frame! presenter)))
     #:reset-clock! (game-clock-reset-clock! clock)
     #:scenery?-set! (scenery-controller-scenery?-set! scenery)
     #:set-background-animations! (scenery-controller-set-background-animations! scenery)
     #:ticker-ref (lambda () ((game-service-ticker-ref service)))
     #:toggle-pause! (pause-controller-toggle-pause! pause)))

  ; captures : capture-status?
  ;   Combines ambient and periscope activity into the shared capture-busy query.
  (define captures
    (make-capture-status
     #:ambient-export-timer-ref (ambient-capture-ambient-export-timer-ref ambient)
     #:ambient-recording-ref (ambient-capture-ambient-recording-ref ambient)
     #:periscope-export-timer-ref (periscope-capture-periscope-export-timer-ref periscope)
     #:periscope-recording-ref (periscope-capture-periscope-recording-ref periscope)))

  ; diagnostics : diagnostics-window?
  ;   Builds the optional diagnostics window and refreshes its controls and measurements.
  (define diagnostics
    (make-diagnostics-window
     #:audio-trace-path audio-trace-path
     #:event-trace-path event-trace-path
     #:score-file score-file
     #:active-fps-visible? (lambda () ((game-presenter-active-fps-visible? presenter)))
     #:advance-one! (pause-controller-advance-one! pause)
     #:ambient-capture-status-ref (ambient-capture-ambient-capture-status-ref ambient)
     #:ambient-capture-status-set! (ambient-capture-ambient-capture-status-set! ambient)
     #:ambient-capture-target-ref (ambient-capture-ambient-capture-target-ref ambient)
     #:ambient-recorded-count-ref (ambient-capture-ambient-recorded-count-ref ambient)
     #:ambient-showcase-state-ref (ambient-capture-ambient-showcase-state-ref ambient)
     #:ambient-state-ref (scenery-controller-ambient-state-ref scenery)
     #:attract-error-ref (scene-controller-attract-error-ref scenes)
     #:attract-playback? (scene-controller-attract-playback? scenes)
     #:attract-ref (scene-controller-attract-ref scenes)
     #:audio-status (audio-controller-audio-status audio)
     #:background-animations?-ref (scenery-controller-background-animations?-ref scenery)
     #:background-state-ref (scenery-controller-background-state-ref scenery)
     #:bomb-current-ref (scene-controller-bomb-current-ref scenes)
     #:bomb-scene? (scene-controller-bomb-scene? scenes)
     #:bonus-scene? (scene-controller-bonus-scene? scenes)
     #:callback-rate-ref (timing-monitor-callback-rate-ref timing)
     #:campaign-ref (scene-controller-campaign-ref scenes)
     #:catch-up-bursts-ref (timing-monitor-catch-up-bursts-ref timing)
     #:christmas-ref (theme-controller-christmas-ref theme)
     #:close-window! (game-lifecycle-close-window! lifecycle)
     #:collisions?-ref (scene-controller-collisions?-ref scenes)
     #:current-scale-ref (lambda () ((game-presenter-current-scale-ref presenter)))
     #:deflect-selected! (scene-controller-deflect-selected! scenes)
     #:demo-scene? (scene-controller-demo-scene? scenes)
     #:extra-catch-up-ticks-ref (timing-monitor-extra-catch-up-ticks-ref timing)
     #:failed?-ref (game-lifecycle-failed?-ref lifecycle)
     #:fight-error-ref (scene-controller-fight-error-ref scenes)
     #:fight-ref (scene-controller-fight-ref scenes)
     #:fight-scene? (scene-controller-fight-scene? scenes)
     #:format-milliseconds (timing-monitor-format-milliseconds timing)
     #:fps-visible?-ref (lambda () ((game-presenter-fps-visible?-ref presenter)))
     #:frame-gap-count-ref (timing-monitor-frame-gap-count-ref timing)
     #:gc-baseline-ms-ref (timing-monitor-gc-baseline-ms-ref timing)
     #:gpu?-ref (lambda () ((game-presenter-gpu?-ref presenter)))
     #:highscore-scene? (scene-controller-highscore-scene? scenes)
     #:input-ref (input-controller-input-ref input)
     #:input-source (input-controller-input-source input)
     #:last-render-ms-ref (timing-monitor-last-render-ms-ref timing)
     #:long-gaps-with-gc-ref (timing-monitor-long-gaps-with-gc-ref timing)
     #:match-sources-ref (input-controller-match-sources-ref input)
     #:max-timer-gap-ms-ref (timing-monitor-max-timer-gap-ms-ref timing)
     #:next-spawn! (pause-controller-next-spawn! pause)
     #:pad-ref (input-controller-pad-ref input)
     #:pad-sample (input-controller-pad-sample input)
     #:pause-control-ref (pause-controller-pause-control-ref pause)
     #:paused?-ref (pause-controller-paused?-ref pause)
     #:periscope-capture-status-ref (periscope-capture-periscope-capture-status-ref periscope)
     #:periscope-capture-status-set! (periscope-capture-periscope-capture-status-set! periscope)
     #:periscope-recorded-count-ref (periscope-capture-periscope-recorded-count-ref periscope)
     #:periscope-showcase-state-ref (periscope-capture-periscope-showcase-state-ref periscope)
     #:player-count-ref (scene-controller-player-count-ref scenes)
     #:player-hit?-ref (scene-controller-player-hit?-ref scenes)
     #:practice-bonus? (scene-controller-practice-bonus? scenes)
     #:preview-ambient! (ambient-capture-preview-ambient! ambient)
     #:preview-periscope! (periscope-capture-preview-periscope! periscope)
     #:preview-retail-leaf-eater! (scenery-controller-preview-retail-leaf-eater! scenery)
     #:preview-worm! (scenery-controller-preview-worm! scenery)
     #:progress-ref (scene-controller-progress-ref scenes)
     #:recent-frame-gap-stats (timing-monitor-recent-frame-gap-stats timing)
     #:request-frame! (lambda () ((game-presenter-request-frame! presenter)))
     #:restart! (game-actions-restart! actions)
     #:save-event-trace! (trace-controller-save-event-trace! trace)
     #:scene-ref (scene-controller-scene-ref scenes)
     #:scenery-state-ref (scenery-controller-scenery-state-ref scenery)
     #:score-error-ref (score-controller-score-error-ref scores)
     #:score-origin-ref (score-controller-score-origin-ref scores)
     #:score-session-ref (score-controller-score-session-ref scores)
     #:selected-slot-ref (scene-controller-selected-slot-ref scenes)
     #:selection-box?-ref (scene-controller-selection-box?-ref scenes)
     #:session-ref (scene-controller-session-ref scenes)
     #:set-background-animations! (scenery-controller-set-background-animations! scenery)
     #:set-fps-visible! (lambda (enabled?) ((game-presenter-set-fps-visible! presenter) enabled?))
     #:set-selection-box! (scene-controller-set-selection-box! scenes)
     #:setup-ref (scene-controller-setup-ref scenes)
     #:simulation-ref (scene-controller-simulation-ref scenes)
     #:solo-pad-ref (input-controller-solo-pad-ref input)
     #:title-ref (scene-controller-title-ref scenes)
     #:title-scene? (scene-controller-title-scene? scenes)
     #:toggle-collisions! (scene-controller-toggle-collisions! scenes)
     #:toggle-music! (audio-controller-toggle-music! audio)
     #:toggle-pause! (pause-controller-toggle-pause! pause)
     #:toggle-player-hit! (scene-controller-toggle-player-hit! scenes)
     #:toggle-scenery! (scenery-controller-toggle-scenery! scenery)
     #:toggle-sounds! (audio-controller-toggle-sounds! audio)
     #:trace-state-ref (trace-controller-trace-state-ref trace)
     #:view-ref (lambda () ((game-window-view-ref window)))))

  ; presenter : game-presenter?
  ;   Owns CPU/GPU drawing resources and presents logical scenes in the game canvas.
  (define presenter
    (make-game-presenter
     #:inspect-frame inspect-frame
     #:renderer renderer
     #:assigned-source-name (diagnostics-window-assigned-source-name diagnostics)
     #:bomb-current-ref (scene-controller-bomb-current-ref scenes)
     #:bomb-scene? (scene-controller-bomb-scene? scenes)
     #:bonus-scene? (scene-controller-bonus-scene? scenes)
     #:callback-rate-ref (timing-monitor-callback-rate-ref timing)
     #:campaign-ref (scene-controller-campaign-ref scenes)
     #:christmas-art-ref (theme-controller-christmas-art-ref theme)
     #:christmas-ref (theme-controller-christmas-ref theme)
     #:closed?-ref (game-lifecycle-closed?-ref lifecycle)
     #:controller-action-available? (diagnostics-window-controller-action-available? diagnostics)
     #:controller-disconnected?-ref (input-controller-controller-disconnected?-ref input)
     #:draw-courtyard! (lambda (canvas art context holiday #:animate? [animate? #t])
                         ((scenery-painter-draw-courtyard! scenery-render) canvas
                                                                           art
                                                                           context
                                                                           holiday
                                                                           #:animate? animate?))
     #:draw-scene (lambda (canvas art [context #f])
                    ((ball-painter-draw-scene ball-render) canvas art context))
     #:failed?-ref (game-lifecycle-failed?-ref lifecycle)
     #:fight-error-ref (scene-controller-fight-error-ref scenes)
     #:fight-pause-phase?-ref (pause-controller-fight-pause-phase?-ref pause)
     #:fight-ref (scene-controller-fight-ref scenes)
     #:fight-scene? (scene-controller-fight-scene? scenes)
     #:fps-control-ref (diagnostics-window-fps-control-ref diagnostics)
     #:highscore-scene? (scene-controller-highscore-scene? scenes)
     #:mark-fight-error! (lambda (e) ((game-service-mark-fight-error! service) e))
     #:match-sources-ref (input-controller-match-sources-ref input)
     #:missing-match-slots (input-controller-missing-match-slots input)
     #:pad-ref (input-controller-pad-ref input)
     #:paused?-ref (pause-controller-paused?-ref pause)
     #:player-count-ref (scene-controller-player-count-ref scenes)
     #:practice-bomb? (scene-controller-practice-bomb? scenes)
     #:record-render! (timing-monitor-record-render! timing)
     #:recovery-slot-ref (input-controller-recovery-slot-ref input)
     #:render-error (game-lifecycle-render-error lifecycle)
     #:scene-ref (scene-controller-scene-ref scenes)
     #:score-assets-ref (score-controller-score-assets-ref scores)
     #:score-displaced?-ref (score-controller-score-displaced?-ref scores)
     #:score-error-ref (score-controller-score-error-ref scores)
     #:score-origin-ref (score-controller-score-origin-ref scores)
     #:score-session-ref (score-controller-score-session-ref scores)
     #:setup-ref (scene-controller-setup-ref scenes)
     #:sounds?-ref (audio-controller-sounds?-ref audio)
     #:title-content-height (theme-controller-title-content-height theme)
     #:title-ref (scene-controller-title-ref scenes)
     #:title-scene? (scene-controller-title-scene? scenes)
     #:title-start-ms-set! (scene-controller-title-start-ms-set! scenes)
     #:trace-state-ref (trace-controller-trace-state-ref trace)
     #:trace-title-span! (trace-controller-trace-title-span! trace)
     #:view-ref (lambda () ((game-window-view-ref window)))
     #:visible-christmas (theme-controller-visible-christmas theme)))

  ; scenery-render : scenery-painter?
  ;   Provides common courtyard, water and creature painters for gameplay and reference captures.
  (define scenery-render
    (make-scenery-painter
     #:ambient-panel-order-ref (ambient-capture-ambient-panel-order-ref ambient)
     #:ambient-showcase-state-ref (ambient-capture-ambient-showcase-state-ref ambient)
     #:ambient-state-ref (scenery-controller-ambient-state-ref scenery)
     #:background-state-ref (scenery-controller-background-state-ref scenery)
     #:christmas-tick (theme-controller-christmas-tick theme)
     #:foam-state-ref (scenery-controller-foam-state-ref scenery)
     #:periscope-showcase-state-ref (periscope-capture-periscope-showcase-state-ref periscope)
     #:scenery-state-ref (scenery-controller-scenery-state-ref scenery)
     #:water-state-ref (scenery-controller-water-state-ref scenery)))

  ; ball-render : ball-painter?
  ;   Composes the ball bonus at logical resolution using shared art, scenery and diagnostic settings.
  (define ball-render
    (make-ball-painter #:background-animations?-ref
                       (scenery-controller-background-animations?-ref scenery)
                       #:callback-rate-ref (timing-monitor-callback-rate-ref timing)
                       #:campaign-ref (scene-controller-campaign-ref scenes)
                       #:draw-courtyard! (scenery-painter-draw-courtyard! scenery-render)
                       #:fight-fps-visible?-ref (game-presenter-fight-fps-visible?-ref presenter)
                       #:fight-renderer-ref (game-presenter-fight-renderer-ref presenter)
                       #:fps-visible?-ref (game-presenter-fps-visible?-ref presenter)
                       #:paused-frame (game-presenter-paused-frame presenter)
                       #:paused?-ref (pause-controller-paused?-ref pause)
                       #:progress-ref (scene-controller-progress-ref scenes)
                       #:scenery?-ref (scenery-controller-scenery?-ref scenery)
                       #:selected-slot-ref (scene-controller-selected-slot-ref scenes)
                       #:selection-box?-ref (scene-controller-selection-box?-ref scenes)
                       #:session-ref (scene-controller-session-ref scenes)
                       #:simulation-ref (scene-controller-simulation-ref scenes)
                       #:visible-christmas (theme-controller-visible-christmas theme)))

  ; window : game-window?
  ;   Builds the native game frame and input canvas and connects their callbacks to application
  ;   services.
  (define window
    (make-game-window #:backend backend
                      #:initial-ambient initial-ambient
                      #:attract-active? (scene-controller-attract-active? scenes)
                      #:capture-active? (capture-status-capture-active? captures)
                      #:christmas-activation-ref (theme-controller-christmas-activation-ref theme)
                      #:close-window! (game-lifecycle-close-window! lifecycle)
                      #:closed?-ref (game-lifecycle-closed?-ref lifecycle)
                      #:consume-scene-input! (input-controller-consume-scene-input! input)
                      #:ensure-controller-paused! (input-controller-ensure-controller-paused! input)
                      #:gpu?-ref (game-presenter-gpu?-ref presenter)
                      #:highscore-scene? (scene-controller-highscore-scene? scenes)
                      #:input-ref (input-controller-input-ref input)
                      #:keyboard-action! (input-controller-keyboard-action! input)
                      #:missing-match-slots (input-controller-missing-match-slots input)
                      #:note-game-activation! (input-controller-note-game-activation! input)
                      #:paint-raster (game-presenter-paint-raster presenter)
                      #:paused?-ref (pause-controller-paused?-ref pause)
                      #:recovery-slot-ref (input-controller-recovery-slot-ref input)
                      #:render-error (game-lifecycle-render-error lifecycle)
                      #:render-gpu (game-presenter-render-gpu presenter)
                      #:replace-setup! (scene-controller-replace-setup! scenes)
                      #:scene-open? (game-lifecycle-scene-open? lifecycle)
                      #:scene-ref (scene-controller-scene-ref scenes)
                      #:score-closing?-ref (score-controller-score-closing?-ref scores)
                      #:select-ball! (scene-controller-select-ball! scenes)
                      #:select-recovery-slot! (input-controller-select-recovery-slot! input)
                      #:setup-ref (scene-controller-setup-ref scenes)
                      #:simulation-ref (scene-controller-simulation-ref scenes)
                      #:start-selected-game! (scene-controller-start-selected-game! scenes)
                      #:title-content-height (theme-controller-title-content-height theme)
                      #:title-scene? (scene-controller-title-scene? scenes)
                      #:toggle-christmas! (theme-controller-toggle-christmas! theme)
                      #:window-title (scene-controller-window-title scenes)))

  ; service : game-service?
  ;   Runs the 50 Hz timer/catch-up loop and dispatches services to the active scene.
  (define service
    (make-game-service
     #:ambient-capture-target-ref (ambient-capture-ambient-capture-target-ref ambient)
     #:ambient-panel-order-ref (ambient-capture-ambient-panel-order-ref ambient)
     #:ambient-recorded-count-ref (ambient-capture-ambient-recorded-count-ref ambient)
     #:ambient-recorded-count-set! (ambient-capture-ambient-recorded-count-set! ambient)
     #:ambient-recording-ref (ambient-capture-ambient-recording-ref ambient)
     #:ambient-showcase-state-ref (ambient-capture-ambient-showcase-state-ref ambient)
     #:ambient-showcase-state-set! (ambient-capture-ambient-showcase-state-set! ambient)
     #:attract-ref (scene-controller-attract-ref scenes)
     #:audio-trace-state-ref (trace-controller-audio-trace-state-ref trace)
     #:background-animations?-ref (scenery-controller-background-animations?-ref scenery)
     #:begin-ambient-export! (ambient-capture-begin-ambient-export! ambient)
     #:begin-periscope-export! (periscope-capture-begin-periscope-export! periscope)
     #:bomb-current-set! (scene-controller-bomb-current-set! scenes)
     #:bomb-practice-ref (scene-controller-bomb-practice-ref scenes)
     #:bomb-renderer-ref (game-presenter-bomb-renderer-ref presenter)
     #:bomb-scene? (scene-controller-bomb-scene? scenes)
     #:bonus-scene? (scene-controller-bonus-scene? scenes)
     #:campaign-ref (scene-controller-campaign-ref scenes)
     #:capture-active? (capture-status-capture-active? captures)
     #:catch-up-bursts-ref (timing-monitor-catch-up-bursts-ref timing)
     #:catch-up-bursts-set! (timing-monitor-catch-up-bursts-set! timing)
     #:christmas-ref (theme-controller-christmas-ref theme)
     #:clock-revision-ref (game-clock-clock-revision-ref clock)
     #:closed?-ref (game-lifecycle-closed?-ref lifecycle)
     #:collisions?-ref (scene-controller-collisions?-ref scenes)
     #:consume-scene-input! (input-controller-consume-scene-input! input)
     #:demo-scene? (scene-controller-demo-scene? scenes)
     #:effects-ref (audio-controller-effects-ref audio)
     #:enter-bonus! (scene-controller-enter-bonus! scenes)
     #:enter-demo! (scene-controller-enter-demo! scenes)
     #:enter-highscores! (score-controller-enter-highscores! scores)
     #:enter-title! (scene-controller-enter-title! scenes)
     #:extra-catch-up-ticks-ref (timing-monitor-extra-catch-up-ticks-ref timing)
     #:extra-catch-up-ticks-set! (timing-monitor-extra-catch-up-ticks-set! timing)
     #:fail-attract! (scene-controller-fail-attract! scenes)
     #:failed?-ref (game-lifecycle-failed?-ref lifecycle)
     #:fight-error-ref (scene-controller-fight-error-ref scenes)
     #:fight-error-set! (scene-controller-fight-error-set! scenes)
     #:fight-pause-phase?-ref (pause-controller-fight-pause-phase?-ref pause)
     #:fight-pause-phase?-set! (pause-controller-fight-pause-phase?-set! pause)
     #:fight-pause-start-ms-ref (pause-controller-fight-pause-start-ms-ref pause)
     #:fight-pause-tick (pause-controller-fight-pause-tick pause)
     #:fight-ref (scene-controller-fight-ref scenes)
     #:fight-scene? (scene-controller-fight-scene? scenes)
     #:finish-scene-change! (scene-controller-finish-scene-change! scenes)
     #:highscore-scene? (scene-controller-highscore-scene? scenes)
     #:highscore-single-step! (score-controller-highscore-single-step! scores)
     #:input-ref (input-controller-input-ref input)
     #:install-bonus-session! (scene-controller-install-bonus-session! scenes)
     #:leaf-panel-backgrounds-ref (ambient-capture-leaf-panel-backgrounds-ref ambient)
     #:match-sources-ref (input-controller-match-sources-ref input)
     #:max-timer-gap-ms-ref (timing-monitor-max-timer-gap-ms-ref timing)
     #:max-timer-gap-ms-set! (timing-monitor-max-timer-gap-ms-set! timing)
     #:maybe-refresh-labels! (diagnostics-window-maybe-refresh-labels! diagnostics)
     #:music?-ref (audio-controller-music?-ref audio)
     #:pause-control-ref (pause-controller-pause-control-ref pause)
     #:paused?-ref (pause-controller-paused?-ref pause)
     #:periscope-recorded-count-ref (periscope-capture-periscope-recorded-count-ref periscope)
     #:periscope-recorded-count-set! (periscope-capture-periscope-recorded-count-set! periscope)
     #:periscope-recording-ref (periscope-capture-periscope-recording-ref periscope)
     #:periscope-showcase-state-ref (periscope-capture-periscope-showcase-state-ref periscope)
     #:periscope-showcase-state-set! (periscope-capture-periscope-showcase-state-set! periscope)
     #:player-hit?-ref (scene-controller-player-hit?-ref scenes)
     #:practice-bomb? (scene-controller-practice-bomb? scenes)
     #:practice-bonus? (scene-controller-practice-bonus? scenes)
     #:previous-ms-ref (game-clock-previous-ms-ref clock)
     #:previous-ms-set! (game-clock-previous-ms-set! clock)
     #:record-attract! (trace-controller-record-attract! trace)
     #:refresh-labels! (diagnostics-window-refresh-labels! diagnostics)
     #:remainder-ms-ref (game-clock-remainder-ms-ref clock)
     #:remainder-ms-set! (game-clock-remainder-ms-set! clock)
     #:request-frame! (game-presenter-request-frame! presenter)
     #:reset-clock! (game-clock-reset-clock! clock)
     #:restart-trace-pending?-ref (scene-controller-restart-trace-pending?-ref scenes)
     #:restart-trace-pending?-set! (scene-controller-restart-trace-pending?-set! scenes)
     #:restart-until-ms-ref (scene-controller-restart-until-ms-ref scenes)
     #:restart-until-ms-set! (scene-controller-restart-until-ms-set! scenes)
     #:scene-ref (scene-controller-scene-ref scenes)
     #:scenery-service-step! (scenery-controller-scenery-service-step! scenery)
     #:score-closing?-ref (score-controller-score-closing?-ref scores)
     #:service-controller! (input-controller-service-controller! input)
     #:session-ref (scene-controller-session-ref scenes)
     #:solo-pad-ref (input-controller-solo-pad-ref input)
     #:sounds?-ref (audio-controller-sounds?-ref audio)
     #:sync-audio-pause! (audio-controller-sync-audio-pause! audio)
     #:title-ref (scene-controller-title-ref scenes)
     #:title-scene? (scene-controller-title-scene? scenes)
     #:title-start-ms-ref (scene-controller-title-start-ms-ref scenes)
     #:title-start-ms-set! (scene-controller-title-start-ms-set! scenes)
     #:title-unavailable?-set! (scene-controller-title-unavailable?-set! scenes)
     #:trace-bonus-sound! (trace-controller-trace-bonus-sound! trace)
     #:trace-campaign-event! (trace-controller-trace-campaign-event! trace)
     #:trace-fight-event! (trace-controller-trace-fight-event! trace)
     #:trace-input! (trace-controller-trace-input! trace)
     #:trace-restart! (trace-controller-trace-restart! trace)
     #:trace-state-ref (trace-controller-trace-state-ref trace)
     #:trace-title-span! (trace-controller-trace-title-span! trace)
     #:water-state-ref (scenery-controller-water-state-ref scenery)))

  ; startup : game-startup?
  ;   Loads initial resources and opens the selected scene before starting the game timer.
  (define startup
    (make-game-startup
     #:audio-gain audio-gain
     #:auto-ambient-capture? auto-ambient-capture?
     #:auto-bird-capture? auto-bird-capture?
     #:auto-leaf-capture? auto-leaf-capture?
     #:auto-pacman-capture? auto-pacman-capture?
     #:auto-periscope-capture? auto-periscope-capture?
     #:direct-demo? direct-demo?
     #:initial-ambient initial-ambient
     #:music-gain music-gain
     #:start-fullscreen? start-fullscreen?
     #:ambient-state-ref (scenery-controller-ambient-state-ref scenery)
     #:attract-ref (scene-controller-attract-ref scenes)
     #:capture-active? (capture-status-capture-active? captures)
     #:close-window-now! (game-lifecycle-close-window-now! lifecycle)
     #:closed?-ref (game-lifecycle-closed?-ref lifecycle)
     #:debug-window-ref (diagnostics-window-debug-window-ref diagnostics)
     #:effects-ref (audio-controller-effects-ref audio)
     #:ensure-score-store! (score-controller-ensure-score-store! scores)
     #:enter-demo! (scene-controller-enter-demo! scenes)
     #:enter-title! (scene-controller-enter-title! scenes)
     #:failed?-ref (game-lifecycle-failed?-ref lifecycle)
     #:fight-scene? (scene-controller-fight-scene? scenes)
     #:highscore-scene? (scene-controller-highscore-scene? scenes)
     #:initialize-scenes! (scene-controller-initialize-scenes! scenes)
     #:load-game-art! (game-presenter-load-game-art! presenter)
     #:make-game-timer! (game-service-make-game-timer! service)
     #:music?-ref (audio-controller-music?-ref audio)
     #:open-diagnostics-window! (diagnostics-window-open-diagnostics-window! diagnostics)
     #:open-game-input! (input-controller-open-game-input! input)
     #:open-game-window! (game-window-open-game-window! window)
     #:prepare-attract-assets! (scene-controller-prepare-attract-assets! scenes)
     #:preview-ambient! (ambient-capture-preview-ambient! ambient)
     #:preview-periscope! (periscope-capture-preview-periscope! periscope)
     #:preview-retail-leaf-eater! (scenery-controller-preview-retail-leaf-eater! scenery)
     #:record-attract! (trace-controller-record-attract! trace)
     #:refresh-labels! (diagnostics-window-refresh-labels! diagnostics)
     #:reset-clock! (game-clock-reset-clock! clock)
     #:setup-ref (scene-controller-setup-ref scenes)
     #:sounds?-ref (audio-controller-sounds?-ref audio)
     #:ticker-ref (game-service-ticker-ref service)
     #:title-scene? (scene-controller-title-scene? scenes)
     #:title-start-ms-set! (scene-controller-title-start-ms-set! scenes)
     #:view-ref (game-window-view-ref window)
     #:window-ref (game-window-window-ref window)))

  (when test-controls
    (test-controls (pause-controller-change-pause! pause)))
  ((game-startup-start-game! startup)))
