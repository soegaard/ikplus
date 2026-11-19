#lang racket/base

;;; Application / Unit Signatures and State Ownership

;; Declares the private interfaces used to link one game's application units. Signatures make
;; callback dependencies and mutable-state ownership explicit, including the circular relationships
;; between scene transitions, input, rendering and shutdown.
;;
;; Each exported name ending in ^ is a Racket signature, not a running service. configuration^
;; carries launch values and injectable factories. Component signatures group commands with
;; owner-supplied name-ref/name-set! pairs; state-link.rkt turns those pairs into lexical aliases
;; inside consumers. Clock, audio, scenes, scores, input, pause, scenery and presentation retain
;; their own state rather than a global application record.
;;
;; launch.rkt links units against these signatures and calls startup^ only after their callbacks are
;; connected. Renderer/capture/diagnostic signatures expose specialized painters and lifecycle
;; operations without moving resource ownership into their callers.

(require racket/unit)
(provide configuration^ clock^ audio^ scores^ input^ pause^ lifecycle^ theme^ scenery^
         timing^ trace^ periscope^ ambient^ captures^ diagnostics^ window^ presenter^
         scenery-render^ ball-render^ service^ scenes^ startup^)

; configuration^ : signature
;   Launch options and injectable controller/store factories shared by application units.
(define-signature configuration^
  (renderer backend event-trace-path start-fullscreen?
            auto-periscope-capture? initial-ambient
            auto-ambient-capture? auto-bird-capture?
            auto-pacman-capture? auto-leaf-capture?
            audio-trace-path audio-gain initial-music?
            music-gain sound? initial-christmas? skip-title?
            direct-fight? direct-demo?
            initial-fight-speed fight-seed
            direct-highscores? score-file direct-bomb?
            bomb-difficulty bomb-seed initial-player-count
            controller-mode controller-guid
            controller-mappings on-attract-event
            inspect-frame trace-ms
            open-game-controller start-score-store))

; clock^ : signature
;   Elapsed-time accumulation and restart generations used by the 50 Hz catch-up loop.
(define-signature clock^
  (clock-revision-ref clock-revision-set! previous-ms-ref previous-ms-set! remainder-ms-ref
                      remainder-ms-set! reset-clock!))

; audio^ : signature
;   Audio-engine access, playback toggles and synchronization with application pause state.
(define-signature audio^
  (audio-status effects-ref effects-set! eventspace-ref eventspace-set! music?-ref
                music?-set! sounds?-ref sounds?-set! sync-audio-pause! toggle-music!
                toggle-sounds!))

; scores^ : signature
;   Top-50 scene transitions, initials submission and asynchronous score-store state.
(define-signature scores^
  (ensure-score-store! enter-highscores! finalize-highscore! highscore-single-step!
                       leave-highscores! score-assets-ref score-assets-set! score-closing?-ref
                       score-closing?-set! score-displaced?-ref score-displaced?-set!
                       score-error-ref
                       score-error-set! score-handoff-ref score-handoff-set! score-origin-ref
                       score-origin-set! score-serial-ref score-serial-set! score-session-ref
                       score-session-set! score-source-ref score-source-set!
                       score-store-ref score-store-set!))

; input^ : signature
;   Keyboard/controller polling, per-player device assignments and reconnect recovery.
(define-signature input^
  (close-controller! consume-scene-input! controller-disconnected?-ref
                     controller-disconnected?-set! ensure-controller-paused! input-ref input-set!
                     input-source keyboard-action! match-sources-ref match-sources-set!
                     missing-match-slots note-game-activation! open-game-input! pad-ref pad-sample
                     pad-set! recovery-slot-ref recovery-slot-set! select-recovery-slot!
                     select-solo-pad! service-controller! solo-pad-ref solo-pad-set!))

; pause^ : signature
;   Manual freezing, animated fight pause, single stepping and pause-HUD timing.
(define-signature pause^
  (advance-one! cancel-fight-pause-request! change-pause! fight-pause-phase?-ref
                fight-pause-phase?-set! fight-pause-start-ms-ref fight-pause-start-ms-set!
                fight-pause-tick next-spawn! pause-control-ref pause-control-set! paused?-ref
                paused?-set! reset-pause! reset-pause-hud! toggle-pause!))

; lifecycle^ : signature
;   Window shutdown, resource-retirement gates and renderer-failure handling.
(define-signature lifecycle^
  (close-window! close-window-now! closed?-ref closed?-set! failed?-ref failed?-set!
                 render-error scene-open?))

; theme^ : signature
;   Christmas activation, cosmetic resources and the shared decorative animation clock.
(define-signature theme^
  (christmas-activation-ref christmas-activation-set! christmas-art-ref christmas-art-set!
                            christmas-ref christmas-set! christmas-tick
                            title-content-height toggle-christmas!
                            visible-christmas))

; scenery^ : signature
;   Courtyard animation models, event scheduling and diagnostic preview controls.
(define-signature scenery^
  (ambient-state-ref ambient-state-set! background-animations?-ref
                     background-animations?-set! background-state-ref background-state-set!
                     foam-state-ref
                     foam-state-set! preview-retail-leaf-eater! preview-worm! reset-scenery!
                     scenery-service-step! scenery-state-ref scenery-state-set! scenery?-ref
                     scenery?-set! set-background-animations! water-state-ref water-state-set!))

; timing^ : signature
;   Frame duration, render-gap, catch-up and garbage-collection measurements.
(define-signature timing^
  (callback-rate-ref callback-rate-set! catch-up-bursts-ref catch-up-bursts-set!
                     extra-catch-up-ticks-ref extra-catch-up-ticks-set! format-milliseconds
                     fps-start-ms-ref
                     fps-start-ms-set! frame-count-ref frame-count-set! frame-gap-count-ref
                     frame-gap-count-set! gc-baseline-ms-ref gc-baseline-ms-set!
                     last-render-finished-ms-ref last-render-finished-ms-set! last-render-ms-ref
                     last-render-ms-set! long-gaps-with-gc-ref long-gaps-with-gc-set!
                     max-timer-gap-ms-ref max-timer-gap-ms-set! recent-frame-gap-stats
                     record-render! reset-timing-diagnostics!))

; trace^ : signature
;   Bounded GUI/audio recording sessions and scene-specific event writers.
(define-signature trace^
  (audio-trace-state-ref audio-trace-state-set! record-attract! save-event-trace!
                         start-event-trace-session! trace-bonus-sound!
                         trace-campaign-event! trace-fight-event!
                         trace-highscore! trace-input! trace-restart! trace-state-ref
                         trace-state-set!
                         trace-title-span!))

; periscope^ : signature
;   Periscope showcase playback, frame recording and deferred PNG export.
(define-signature periscope^
  (begin-periscope-export! cancel-periscope-capture! periscope-capture-status-ref
                           periscope-capture-status-set! periscope-export-timer-ref
                           periscope-export-timer-set!
                           periscope-recorded-count-ref periscope-recorded-count-set!
                           periscope-recording-ref
                           periscope-recording-set! periscope-showcase-state-ref
                           periscope-showcase-state-set!
                           preview-periscope!))

; ambient^ : signature
;   Ambient-creature showcase playback, panel backgrounds, recording and deferred PNG export.
(define-signature ambient^
  (ambient-capture-status-ref ambient-capture-status-set! ambient-capture-target-ref
                              ambient-capture-target-set! ambient-export-timer-ref
                              ambient-export-timer-set!
                              ambient-panel-order-ref ambient-panel-order-set!
                              ambient-recorded-count-ref
                              ambient-recorded-count-set! ambient-recording-ref
                              ambient-recording-set!
                              ambient-showcase-state-ref ambient-showcase-state-set!
                              begin-ambient-export!
                              cancel-ambient-capture! leaf-panel-backgrounds-ref
                              leaf-panel-backgrounds-set!
                              preview-ambient!))

; captures^ : signature
;   Query indicating whether a showcase recording or export currently owns presentation.
(define-signature captures^
  (capture-active?))

; diagnostics^ : signature
;   Diagnostics-window construction, control availability and throttled label updates.
(define-signature diagnostics^
  (ambient-button-ref ambient-button-set! assigned-source-name
                      background-animation-control-ref background-animation-control-set!
                      bird-button-ref
                      bird-button-set! controller-action-available? debug-window-ref
                      debug-window-set!
                      fps-control-ref fps-control-set! leaf-button-ref leaf-button-set!
                      maybe-refresh-labels! open-diagnostics-window! pacman-button-ref
                      pacman-button-set! pause-button-ref pause-button-set! periscope-button-ref
                      periscope-button-set! refresh-labels! selection-box-control-ref
                      selection-box-control-set! update-scene-controls!))

; window^ : signature
;   Native game-frame/canvas construction and access to the current window objects.
(define-signature window^
  (open-game-window! view-ref view-set! window-ref window-set!))

; presenter^ : signature
;   CPU/GPU render resources, frame requests, scene scaling and FPS-overlay controls.
(define-signature presenter^
  (active-fps-visible? bomb-renderer-ref bomb-renderer-set! close-title-presentation!
                       cpu-art-ref cpu-art-set! current-scale-ref current-scale-set!
                       fight-fps-visible?-ref
                       fight-fps-visible?-set! fight-renderer-ref fight-renderer-set!
                       fps-visible?-ref
                       fps-visible?-set! gpu-art-ref gpu-art-set! gpu-scene-ref
                       gpu-scene-set! gpu?-ref
                       gpu?-set! load-game-art! paint-raster paused-frame present-scene
                       raster-present-ref raster-present-set! raster-scene-ref raster-scene-set!
                       raster-title-ref raster-title-set! render-gpu request-frame! set-fps-visible!
                       title-renderer-ref title-renderer-set! toggle-fps-visible!))

; scenery-render^ : signature
;   Courtyard, water, leaves and creature painters shared by gameplay and capture export.
(define-signature scenery-render^
  (draw-ambient-location-numbers draw-ambient-views draw-courtyard! draw-leaf-parts
                                 draw-periscope-location-numbers draw-periscope-views
                                 draw-water-effects))

; ball-render^ : signature
;   Logical-resolution ball-bonus scene painter used by the application presenter.
(define-signature ball-render^
  (draw-scene))

; service^ : signature
;   GUI timer creation and single-tick simulation entry points, including manual stepping.
(define-signature service^
  (make-game-timer! mark-fight-error! service-single-step! step-without-playback!
                    ticker-ref ticker-set!))

; scenes^ : signature
;   Scene models, campaign/practice transitions, player setup and restart behavior.
(define-signature scenes^
  (attract-active? attract-error-ref attract-error-set! attract-playback? attract-ref
                   attract-set! bomb-current-ref bomb-current-set! bomb-practice-ref
                   bomb-practice-set!
                   bomb-scene? bonus-scene? campaign-ref campaign-set! cancel-attract!
                   choose-player-count! collisions?-ref collisions?-set! deflect-selected!
                   demo-scene?
                   discard-campaign! ensure-fight-art! enter-bomb! enter-bonus! enter-demo!
                   enter-title! fail-attract! fight-bank-ref fight-bank-set! fight-error-ref
                   fight-error-set! fight-ref fight-scene? fight-set! fight-speed-choice-ref
                   fight-speed-choice-set! finish-scene-change! highscore-scene?
                   initialize-scenes! install-bonus-session! player-count-ref
                   player-count-set! player-hit?-ref player-hit?-set! practice-bomb?
                   practice-bonus? prepare-attract-assets! progress-ref progress-set!
                   replace-setup! restart! restart-trace-pending?-ref
                   restart-trace-pending?-set! restart-until-ms-ref
                   restart-until-ms-set! scene-ref scene-set! selected-slot-ref
                   selected-slot-set! selection-box?-ref selection-box?-set!
                   session-ref session-set! set-selection-box! setup-action!
                   setup-ref setup-set! simulation-ref simulation-set!
                   start-selected-game! title-ref title-scene? title-set!
                   title-start-ms-ref title-start-ms-set!
                   title-unavailable?-ref title-unavailable?-set!
                   toggle-collisions! toggle-player-hit!
                   toggle-selection-box! window-title))

; startup^ : signature
;   Final startup entry point called after the application units have been linked.
(define-signature startup^
  (start-game!))
