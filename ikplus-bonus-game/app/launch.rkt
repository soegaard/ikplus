#lang racket

;;; Application / Per-Window Composition

;; Assembles the complete desktop application from Racket units, creating a fresh set of state owners
;; for every window. It is the public programmatic launch boundary used by the command line and
;; native integration tests.
;;
;; Launch arguments become a configuration@ unit implementing configuration^. The remaining units
;; import/export the signatures in interfaces.rkt, allowing scene, input, presentation and lifecycle
;; callbacks to refer to one another without global storage. Controller and score-store factories,
;; frame inspection and test controls are injectable; normal callers use their production defaults.
;;
;; launch validates configuration, links the units and then calls start-game!, returning the native
;; frame. Resource acquisition happens only after linking, with startup rollback handled by
;; startup/lifecycle. Renderer, fullscreen, scene, audio and player options therefore reach the same
;; initialization path in tests and normal play.

(require racket/unit "interfaces.rkt" "options.rkt" "../game/players.rkt"
         "../input/controller.rkt" "../highscore/store.rkt"
         "clock.rkt"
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
(define (launch [renderer 'auto] [backend 'auto] [event-trace-path #f]
                [start-fullscreen? #f] [auto-periscope-capture? #f]
                [initial-ambient #f] [auto-ambient-capture? #f]
                [auto-bird-capture? #f] [auto-pacman-capture? #f]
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
  (check-christmas-options initial-christmas? initial-ambient
                           auto-periscope-capture? auto-ambient-capture?)
  (validate-player-options initial-player-count controller-mode
                           (or skip-title? direct-bomb? initial-ambient
                               auto-periscope-capture? auto-ambient-capture?))
  (when (and (not (if (eq? renderer 'auto) (eq? (system-type 'os) 'macosx)
                      (eq? renderer 'gpu)))
             (not (eq? backend 'auto)))
    (error 'launch "--backend requires the GPU renderer"))
  (let ([renderer-argument renderer]
        [backend-argument backend]
        [event-trace-path-argument event-trace-path]
        [start-fullscreen?-argument start-fullscreen?]
        [auto-periscope-capture?-argument auto-periscope-capture?]
        [initial-ambient-argument initial-ambient]
        [auto-ambient-capture?-argument auto-ambient-capture?]
        [auto-bird-capture?-argument auto-bird-capture?]
        [auto-pacman-capture?-argument auto-pacman-capture?]
        [auto-leaf-capture?-argument auto-leaf-capture?]
        [audio-trace-path-argument audio-trace-path]
        [audio-gain-argument audio-gain]
        [initial-music?-argument initial-music?]
        [music-gain-argument music-gain]
        [sound?-argument sound?]
        [initial-christmas?-argument initial-christmas?]
        [skip-title?-argument skip-title?]
        [direct-fight?-argument direct-fight?]
        [direct-demo?-argument direct-demo?]
        [initial-fight-speed-argument initial-fight-speed]
        [fight-seed-argument fight-seed]
        [direct-highscores?-argument direct-highscores?]
        [score-file-argument score-file]
        [direct-bomb?-argument direct-bomb?]
        [bomb-difficulty-argument bomb-difficulty]
        [bomb-seed-argument bomb-seed]
        [initial-player-count-argument initial-player-count]
        [controller-mode-argument controller-mode]
        [controller-guid-argument controller-guid]
        [controller-mappings-argument controller-mappings]
        [on-attract-event-argument on-attract-event]
        [inspect-frame-argument inspect-frame]
        [trace-ms-argument trace-ms]
        [open-game-controller-argument open-game-controller]
        [start-score-store-argument start-score-store])
    (define-unit configuration@
      (import)
      (export configuration^)
      (define renderer renderer-argument)
      (define backend backend-argument)
      (define event-trace-path event-trace-path-argument)
      (define start-fullscreen? start-fullscreen?-argument)
      (define auto-periscope-capture? auto-periscope-capture?-argument)
      (define initial-ambient initial-ambient-argument)
      (define auto-ambient-capture? auto-ambient-capture?-argument)
      (define auto-bird-capture? auto-bird-capture?-argument)
      (define auto-pacman-capture? auto-pacman-capture?-argument)
      (define auto-leaf-capture? auto-leaf-capture?-argument)
      (define audio-trace-path audio-trace-path-argument)
      (define audio-gain audio-gain-argument)
      (define initial-music? initial-music?-argument)
      (define music-gain music-gain-argument)
      (define sound? sound?-argument)
      (define initial-christmas? initial-christmas?-argument)
      (define skip-title? skip-title?-argument)
      (define direct-fight? direct-fight?-argument)
      (define direct-demo? direct-demo?-argument)
      (define initial-fight-speed initial-fight-speed-argument)
      (define fight-seed fight-seed-argument)
      (define direct-highscores? direct-highscores?-argument)
      (define score-file score-file-argument)
      (define direct-bomb? direct-bomb?-argument)
      (define bomb-difficulty bomb-difficulty-argument)
      (define bomb-seed bomb-seed-argument)
      (define initial-player-count initial-player-count-argument)
      (define controller-mode controller-mode-argument)
      (define controller-guid controller-guid-argument)
      (define controller-mappings controller-mappings-argument)
      (define on-attract-event on-attract-event-argument)
      (define inspect-frame inspect-frame-argument)
      (define trace-ms trace-ms-argument)
      (define open-game-controller open-game-controller-argument)
      (define start-score-store start-score-store-argument))
    (define-values/invoke-unit/infer
      (export startup^ pause^)
      (link configuration@ clock@
            audio@
            scenes@
            scores@
            input@
            pause@
            lifecycle@
            theme@
            scenery@
            timing@
            trace@
            periscope@
            ambient@
            captures@
            diagnostics@
            presenter@
            scenery-render@
            ball-render@
            window@
            service@
            startup@))
    (when test-controls (test-controls change-pause!))
    (start-game!)))
