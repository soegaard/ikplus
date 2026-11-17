#lang racket

;; IK+ Amiga title, three-fighter game and ball-and-shield bonus.
;; A 50 Hz service clock drives the models. Both renderers draw at 320x200.
;; The ball bonus uses the Stage 28 separate fighter and shield masks.

(require racket/class
         racket/cmdline
         racket/file
         racket/format
         racket/gui/base
         racket/list
         racket/runtime-path
         racket/string
         (except-in skia make-font)
         skia/bitmap
         skia/gpu
         skia/gpu-gui
         "attract/session.rkt" "attract/scenes.rkt"
         "christmas/activation.rkt" "christmas/render.rkt" "christmas/state.rkt"
         "game/players.rkt"
         "game/pause-control.rkt"
         "game/service-context.rkt"
         "gui-event-trace.rkt"
         "input/actions.rkt"
         "input/controller.rkt"
         "input/players.rkt"
         "input/profiles.rkt"
         (only-in "input/state.rkt" controls-up? controls-down?)
         "title/bank.rkt"
         "title/model.rkt"
         "title/player-setup.rkt"
         "title/player-setup-render.rkt"
         "title/render.rkt"
         "title/scene-control.rkt"
         "fight/bank.rkt"
         "fight/contact.rkt"
         (only-in "fight/math.rkt" bcd->integer)
         "fight/render.rkt"
         "fight/session.rkt"
         "campaign/session.rkt"
         "highscore/bank.rkt" "highscore/render.rkt" "highscore/session.rkt"
         "highscore/store.rkt" "highscore/table.rkt"
         "bomb/bank.rkt" "bomb/contact.rkt" "bomb/session.rkt" "bomb/render.rkt"
         (only-in "fight/state.rkt" fight-state-tick fight-state-master set-fight-state-master!
                  fight-display fight-display-hud fight-hud fight-hud-phase fight-hud-scores)
         "audio/audio-trace.rkt"
         "audio/effects-engine.rkt"
         "audio/protocol.rkt"
         "background-animations.rkt"
         "ambient-animations.rkt"
         "foam-animations.rkt"
         "water-animations.rkt"
         "scenery/session.rkt"
         "physics/ikplus-ball-core.rkt"
         "physics/ikplus-bonus-score.rkt"
         "physics/ikplus-bonus-session.rkt"
         "physics/ikplus-hit-reaction.rkt"
         "physics/ikplus-sound.rkt"
         "physics/ikplus-shield.rkt"
         "physics/ikplus-shield-collision.rkt"
         "physics/ikplus-shadows.rkt")

(define-runtime-path atlas-path "assets/balls_and_head_atlas.png")
(define-runtime-path background-path "assets/game_background.png")
(define-runtime-path background-effects-path "assets/background_effects.png")
(define-runtime-path ambient-effects-path "assets/retail_ambient_atlas.png")
(define-runtime-path foam-palette-path "assets/retail_foam_palette.png")
(define-runtime-path water-effects-path "assets/retail_water_atlas.png")
(define-runtime-path font-atlas-path "assets/font/font_atlas_128x32.png")
(define-runtime-path shield-left-path "assets/shields/side_left.png")
(define-runtime-path shield-front-path "assets/shields/front_small_logo.png")
(define-runtime-path shield-right-path "assets/shields/side_right.png")
(define-runtime-path fighter-directory "assets/fighters")
(define-runtime-path periscope-capture-root "periscope-captures")
(define-runtime-path periscope-viewer-path "periscope-viewer.html")
(define-runtime-path ambient-capture-root "ambient-captures")
(define-runtime-path ambient-viewer-path "ambient-viewer.html")
(define-runtime-path bird-capture-root "bird-captures")
(define-runtime-path bird-viewer-path "bird-viewer.html")
(define-runtime-path pacman-capture-root "pacman-captures")
(define-runtime-path pacman-viewer-path "pacman-viewer.html")
(define-runtime-path leaf-capture-root "leaf-captures")
(define-runtime-path leaf-viewer-path "leaf-viewer.html")

(define scene-width 320)
(define scene-height 200)
(define title-height (+ scene-height 16))
(define step-ms 20.0) ; Exactly 50 updates per simulated second.
;; In the reference, the score's first note leads the particles by about
;; 250 ms. Stage 2 draws the first particles on the fourth title tick.
(define title-start-after-music-ms (- 250.0 (* 4 step-ms)))
(define title-audio-timeout-ms 4000.0)
(define diagnostics-refresh-ms 250.0) ; Four diagnostic refreshes per second.
(define frame-gap-capacity 256) ; Roughly five seconds at the target 50 Hz.
(define max-trail-points 120)
(define periscope-capture-length 512) ; Slowest retail script ends by tick 411.
(define periscope-export-batch 4) ; Batch CPU PNG saves on GUI idle callbacks.
(define ambient-capture-length 1024) ; Longest retail crawler completes at tick 960.
(define pacman-capture-length 256) ; Longest 8-row PAC pass ends at tick 160.
(define leaf-capture-length 768) ; Leaf-crossing site 3 ends at tick 720.
(define ambient-export-batch 2) ; Four 320x200 diagnostic panels per PNG.
(define standard-ambient-panels '(fish-left fish-right spider crawler))
(define bird-ambient-panels '(bird-0 bird-1 bird-2 bird-3))
(define pacman-ambient-panels '(pacman-0 pacman-1 pacman-2 pacman-3))
(define leaf-ambient-panels '(leaf-0 leaf-1 leaf-2 leaf-3))
(define leaf-ambient-sites '(3 6 4 7))
(define variant-labels
  '#("Blue / red" "Red / white" "Red / dark" "Blue / yellow"
     "White / black" "White / gray" "Blue / navy" "Rolling head"))

(struct art-set (atlas background effects water shields fighters font ambient foam))
(struct captured-periscope-frame (views reflection shore) #:transparent)
(struct captured-ambient-frame (panels reflection shore leaf-parts) #:transparent)

;; The retail game uses a 64-slot, six-bit character set, not ASCII.
;; Source: exact 512-byte glyph table at runtime address $8E9E.
(define (retail-character-index char)
  (define code (char->integer (char-upcase char)))
  (cond [(<= 48 code 57) (- code 48)]
        [(<= 65 code 90) (- code 48)]
        [(char=? char #\space) 10]
        [(char=? char #\+) 11]
        [(char=? char #\:) 13]
        [(char=? char #\?) 15]
        [(char=? char #\-) 44]
        [(char=? char #\/) 45]
        [else (error 'draw-retail-text "unsupported retail glyph: ~s" char)]))

(define (draw-retail-text canvas font-atlas str x y)
  ;; One 8x8 atlas tile per character. No antialiasing or font substitution.
  (define glyphs (map retail-character-index (string->list str)))
  (draw-atlas canvas font-atlas
              (for/list ([code (in-list glyphs)] [i (in-naturals)])
                (make-atlas-transform (+ x (* 8 i)) y))
              (for/list ([code (in-list glyphs)])
                (list (* 8 (remainder code 16))
                      (* 8 (quotient code 16)) 8 8))
              #:sampling 'nearest))

(define (raw-fixed-integer fixed)
  ;; Bonus-object shadows consume the integer byte only ($C1EA/$C21E): their
  ;; horizontal position intentionally ignores the visible sprite's half-pixel
  ;; fraction.
  (bitwise-and (arithmetic-shift fixed -8) #xff))

(define (draw-shadow-runs canvas runs paint)
  ;; Each run is an exact one-pixel-high span from the retail one-bit mask.
  ;; Keeping the output as integer rects preserves nearest-neighbour pixels on
  ;; both the permanent CPU scene and the 320x200 GPU scene.
  (for ([run (in-list runs)])
    (draw-rect canvas (first run) (second run) (third run) 1 paint)))

(define (close-art-set! art)
  (when art
    (skia-close! (art-set-atlas art))
    (skia-close! (art-set-background art))
    (skia-close! (art-set-effects art))
    (skia-close! (art-set-water art))
    (skia-close! (art-set-font art))
    (skia-close! (art-set-ambient art))
    (skia-close! (art-set-foam art))
    (for ([im (in-vector (art-set-shields art))]) (skia-close! im))
    (for ([im (in-hash-values (art-set-fighters art))]) (skia-close! im))))

(define (upload-art-set context art)
  ;; Called once, on the GPU canvas's first frame, within its active context.
  ;; All GPU textures are retained until window shutdown; CPU originals remain
  ;; available to the explicitly selected raster renderer.
  (define uploaded '())
  (define (upload im)
    (define gpu-image (gpu-upload-image context im))
    (set! uploaded (cons gpu-image uploaded))
    gpu-image)
  (with-handlers ([exn:fail?
                   (lambda (e)
                     ;; If one upload fails, its predecessors must not keep
                     ;; the presenter context alive and block safe closure.
                     (for ([im (in-list uploaded)]) (skia-close! im))
                     (raise e))])
    (art-set (upload (art-set-atlas art))
             (upload (art-set-background art))
             (upload (art-set-effects art))
             (upload (art-set-water art))
             (for/vector ([im (in-vector (art-set-shields art))])
               (upload im))
             (for/hash ([(frame im) (in-hash (art-set-fighters art))])
               (values frame (upload im)))
             (upload (art-set-font art))
             (upload (art-set-ambient art))
             (upload (art-set-foam art)))))

(define (check-christmas-options enabled? preview? periscope? ambient?)
  (when (and enabled? (or preview? periscope? ambient?))
    (raise-user-error 'ikplus "--christmas conflicts with scenery previews and reference captures")))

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
                #:trace-ms [trace-ms 5000]
                #:open-controller [open-game-controller open-controller]
                #:start-score-store [start-score-store start-highscore-store])
  ;; Called on the GUI eventspace thread. Skia resources are GUI-thread-owned.
  (unless (memq renderer '(auto gpu raster))
    (raise-argument-error 'launch "'auto, 'gpu, or 'raster" renderer))
  (unless (memq backend '(auto metal opengl direct3d))
    (raise-argument-error 'launch "'auto, 'metal, 'opengl, or 'direct3d" backend))
  (check-christmas-options initial-christmas? initial-ambient
                           auto-periscope-capture? auto-ambient-capture?)
  (validate-player-options initial-player-count controller-mode
                           (or skip-title? direct-bomb? initial-ambient
                               auto-periscope-capture? auto-ambient-capture?))
  (define direct-setup? (and direct-fight? (> initial-player-count 1)))
  (define player-count initial-player-count)
  (define setup (and direct-setup? (make-player-setup player-count)))
  (define match-sources #f)
  (define recovery-slot #f)
  ;; macOS starts on Metal. Other systems default to the portable raster mode;
  ;; explicitly request --renderer gpu for their native GPU presenter.
  (define gpu? (if (eq? renderer 'auto) (eq? (system-type 'os) 'macosx)
                   (eq? renderer 'gpu)))
  (when (and (not gpu?) (not (eq? backend 'auto)))
    (error 'launch "--backend requires the GPU renderer"))
  ;; Trace collection is opt-in.  It begins only after R, so startup and the
  ;; restart's deliberate GC cannot displace the five-second measurement.
  (define trace-state #f)
  (define trace-output-path #f)
  (define trace-auto-save-timer #f)
  (define audio-trace-state #f)
  (define christmas (make-christmas-state initial-christmas?))
  (define christmas-activation (make-christmas-activation))
  (define christmas-art (and initial-christmas? (make-christmas-renderer)))
  (define cpu-art
    (art-set (image-from-file atlas-path)
             (image-from-file background-path)
             (image-from-file background-effects-path)
             (image-from-file water-effects-path)
             (vector (image-from-file shield-left-path)
                     (image-from-file shield-front-path)
                     (image-from-file shield-right-path))
             (for/hash ([pose (in-list (append '(24 34 35 58) reaction-pose-ids))])
               (values pose
                       (image-from-file
                        (build-path fighter-directory
                                    (format "fighter_~a.png"
                                            (~r pose #:min-width 3 #:pad-string "0"))))))
             (image-from-file font-atlas-path)
             (image-from-file ambient-effects-path)
             (image-from-file foam-palette-path)))
  (define gpu-art #f)
  (define gpu-scene #f) ; 320x200 GPU surface, created in the first frame
  (define raster-scene (and (not gpu?) (make-surface scene-width scene-height)))
  (define raster-title #f)
  (define raster-present #f) ; cached, window-sized raster surface
  (define raster-present-size #f)
  (define collision-buffers (load-visible-collision-masks))
  (define sounds? sound?)
  (define music? initial-music?)
  (define music-available? #t)
  (define scene
    (cond [direct-bomb? 'bomb]
          [direct-highscores? 'highscores]
          [direct-demo? 'fight]
          [else (initial-scene skip-title? auto-periscope-capture? auto-ambient-capture?
                               initial-ambient (and direct-fight? (not direct-setup?)))]))
  (define title #f)
  (define title-unavailable? #f)
  (define title-renderer #f)
  ;; Cold start only. The worker's playback timestamp can shorten this deadline.
  (define title-start-ms #f)
  (define (title-scene?) (eq? scene 'title))
  (define (fight-scene?) (eq? scene 'fight))
  (define (bonus-scene?) (eq? scene 'bonus))
  (define (bomb-scene?) (eq? scene 'bomb))
  (define (highscore-scene?) (eq? scene 'highscores))
  (define attract (make-attract-session fight-seed))
  (define attract-error #f)
  (define (attract-active?) (not (eq? (attract-session-phase attract) 'inactive)))
  (define (attract-playback?) (memq (attract-session-phase attract) '(demo scores)))
  (define (demo-scene?) (and (fight-scene?) (eq? (attract-session-phase attract) 'demo)))
  (define (practice-bonus?) (and (bonus-scene?) (not campaign)))
  (define (practice-bomb?) (and (bomb-scene?) (not campaign)))
  (define campaign #f)
  (define fight #f)
  (define fight-bank #f)
  (define fight-renderer #f)
  (define bomb-bank #f)
  (define bomb-renderer #f)
  (define bomb-practice #f)
  (define bomb-current #f)
  (define fight-error #f)
  (define score-assets #f)
  (define score-store #f)
  (define score-table #f)
  (define score-session #f)
  (define score-handoff #f)
  (define score-origin 'manual)
  (define score-source 'solo)
  (define score-serial 0)
  (define score-error #f)
  (define score-displaced? #f)
  (define score-closing? #f)
  (define fight-speed-choice initial-fight-speed)
  (define fight-fps-visible? #f)
  (define fight-pause-start-ms #f)
  (define fight-pause-phase? #f)

  (define (ensure-fight-art!)
    (unless fight-bank (set! fight-bank (load-fight-bank)))
    (unless fight-renderer (set! fight-renderer (make-fight-renderer fight-bank))))

  (define (prepare-fight-model! [count (if match-sources player-count 1)])
    (with-handlers ([exn:fail?
                     (lambda (e)
                       (set! fight-error (exn-message e))
                       (eprintf "IK+ could not prepare the fight: ~a\n" fight-error)
                       #f)])
      (ensure-fight-art!)
      (unless bomb-bank (set! bomb-bank (load-bomb-bank)))
      (unless bomb-renderer (set! bomb-renderer (make-bomb-renderer)))
      (cond [campaign
             (fight-set-speed! fight fight-speed-choice)
             (campaign-reset! campaign)]
            [else
             (set! campaign (make-campaign-session fight-bank collision-buffers
                                                   #:seed fight-seed #:speed fight-speed-choice
                                                   #:master (if title (title-state-master title) 0)
                                                   #:humans (player-roster count) #:rules (player-rules count)
                                                   #:sound? sounds? #:bomb-bank bomb-bank))
             (set! fight (campaign-fight campaign))])
      (set! fight-error #f)
      #t))
  (define (prepare-title-model!)
    (unless (or title title-unavailable?)
      (with-handlers ([exn:fail?
                       (lambda (e)
                         (set! title-unavailable? #t)
                         (eprintf "IK+ title unavailable: ~a. Starting the bonus round.\n"
                                  (exn-message e)))])
        (set! title (make-title-state (load-title-bank)))
        (set! title-renderer (make-title-renderer))))
    (and (not title-unavailable?) title))
  (cond [(and (fight-scene?) (not direct-demo?)) (prepare-fight-model!)]
        [(bomb-scene?) (prepare-fight-model!)
                       (when bomb-bank
                         (set! bomb-practice
                               (make-bomb-session bomb-bank fight-bank #:seed bomb-seed
                                                  #:difficulty bomb-difficulty #:sound? sounds?))
                         (set! bomb-current bomb-practice)
                         (set! campaign #f) (set! fight #f))]
        [(and (title-scene?) (not (prepare-title-model!))) (set! scene 'bonus)])
  (define session (make-bonus-session collision-buffers #:sound? sounds?))
  (define simulation (bonus-session-world session))
  (define background-state (make-background-world #:seed #x1988))
  (define ambient-state (make-ambient-world #:seed #x1992))
  (define water-state (make-water-world))
  (define foam-state (make-foam-world #:seed #x18f44))
  (define scenery-state (make-scenery-world background-state ambient-state))
  (define selected-slot 0)
  (define paused? #f)
  (define pause-control (make-pause-control))
  (define trails? #f) ; normal play starts without projectile traces
  (define selection-box? #f) ; or an outline around the selected ball
  (define fps-visible? #t) ; game HUD, independently toggled with F
  (define title-fps-visible? #f)
  (define scenery? #t)
  (define background-animations? #t)
  (define collisions? #t)
  (define player-hit? #t)
  (define progress (bonus-session-score session))
  (define closed? #f)
  (define failed? #f)
  (define (scene-open?) (not (or closed? failed? score-closing?)))
  (define eventspace (current-eventspace))
  (define effects
    (make-effects-engine
     #:gain (if sounds? audio-gain 0)
     #:music? music? #:music-gain music-gain
     #:christmas? initial-christmas?
     #:report
     (lambda (kind value)
       (case kind
         [(unavailable) (eprintf "IK+ audio unavailable: ~a\n" value)]
         [(music-unavailable) (eprintf "IK+ music unavailable: ~a\n" value)]
         [(christmas-music-unavailable) (eprintf "IK+ Christmas music unavailable: ~a\n" value)]
         [(restart-prefill-timeout)
          (eprintf "IK+ audio disabled after restart reserve timed out\n")]
         [(shutdown-timeout) (eprintf "IK+ audio worker exceeded its shutdown deadline\n")])
       (parameterize ([current-eventspace eventspace])
         (queue-callback
          (lambda ()
            (unless closed?
              (case kind
                [(event)
                 (when (and audio-trace-state
                            (= (effects-engine-generation effects)
                               (play-effect-generation (audio-output-event-play value))))
                   (audio-trace-output! audio-trace-state value))]
                [(music-unavailable)
                 (set! music-available? #f)
                 (set! title-start-ms #f)
                 (refresh-labels!)]
                [(music-started)
                 (when title-start-ms
                   (set! title-start-ms (min title-start-ms (+ value title-start-after-music-ms))))]
                [(unavailable restart-prefill-timeout)
                 (set! title-start-ms #f)
                 (refresh-labels!)]
                [(ready) (refresh-labels!)])))
          #f)))))
  (define histories (make-vector 4 '()))
  (define last-objects (make-vector 4 #f))
  (define input (make-player-input))
  (define pad #f)
  (define solo-pad #f)
  (define solo-pad-guid #f)
  (define controller-disconnected? #f)
  (define remainder-ms 0.0)
  (define previous-ms (current-inexact-monotonic-milliseconds))
  (define restart-until-ms #f)
  (define restart-trace-pending? #f)
  (define audio-paused? #f)
  (define ticker #f)
  (define view #f)
  (define pause-button #f)
  (define pause-effects-control #f)
  (define restart-button #f)
  (define bonus-controls-panel #f)
  (define practice-controls-panel #f)
  (define trails-control #f)
  (define selection-box-control #f)
  (define fps-control #f)
  (define background-animation-control #f)
  (define tick-label #f)
  (define ball-label #f)
  (define shield-label #f)
  (define help-label #f)
  (define controller-label #f)
  (define controller-help-label #f)
  (define background-label #f)
  (define scenery-label #f)
  (define periscope-capture-label #f)
  (define periscope-button #f)
  (define ambient-capture-label #f)
  (define ambient-button #f)
  (define bird-button #f)
  (define pacman-button #f)
  (define leaf-button #f)
  (define perf-label #f)
  (define window #f)
  (define debug-window #f)
  (define last-render-ms 0.0)
  (define frame-count 0)
  (define fps-start-ms (current-inexact-monotonic-milliseconds))
  (define callback-rate 0.0)
  (define current-scale 1)
  (define last-diagnostics-refresh-ms -inf.0)
  ;; Preallocated ring: one O(1) write per render, even with Diagnostics hidden.
  ;; Sample statistics are sorted only when the Diagnostics window is refreshed.
  (define frame-gaps (make-vector frame-gap-capacity 0.0))
  (define frame-gap-count 0)
  (define frame-gap-next 0)
  (define last-render-finished-ms #f)
  (define gc-baseline-ms (current-gc-milliseconds))
  (define last-render-gc-ms gc-baseline-ms)
  (define long-gaps-with-gc 0)
  (define max-timer-gap-ms 0.0)
  (define extra-catch-up-ticks 0)
  (define catch-up-bursts 0)
  (define periscope-showcase-state #f)
  (define periscope-recording #f) ; #f, or vector of 512 immutable snapshots.
  (define periscope-recorded-count 0)
  (define periscope-export-directory #f)
  (define periscope-export-index 0)
  (define periscope-export-surface #f)
  (define periscope-export-timer #f)
  (define periscope-capture-status "Periscope capture: idle")
  (define ambient-showcase-state #f)
  (define ambient-recording #f) ; #f or captured 50 Hz snapshots.
  (define ambient-capture-target ambient-capture-length)
  (define ambient-recorded-count 0)
  (define ambient-export-directory #f)
  (define ambient-export-index 0)
  (define ambient-export-surface #f)
  (define ambient-export-timer #f)
  (define ambient-capture-status "Ambient capture: idle")
  (define ambient-panel-order standard-ambient-panels)
  (define leaf-panel-backgrounds #f)

  (define (stop-trace-auto-save!)
    (when trace-auto-save-timer
      (send trace-auto-save-timer stop)
      (set! trace-auto-save-timer #f)))

  (define (next-trace-output-path path)
    ;; A repeated restart must preserve already captured evidence.  Keep the
    ;; requested name for the first capture, then add -2, -3, and so on.
    (define base-path (if (path? path) path (string->path path)))
    (define file-name (path->string (file-name-from-path base-path)))
    (define name-parts (regexp-match #rx"^(.+)(\\.[^.]+)$" file-name))
    (define stem (if name-parts (cadr name-parts) file-name))
    (define extension (if name-parts (caddr name-parts) ""))
    (define directory (or (path-only base-path) (current-directory)))
    (let loop ([index 1])
      (define candidate
        (if (= index 1)
            base-path
            (build-path directory (format "~a-~a~a" stem index extension))))
      (if (file-exists? candidate)
          (loop (add1 index))
          candidate)))

  (define (start-event-trace-session!)
    (define audio-scene? (or (bonus-scene?) (bomb-scene?) (fight-scene?)))
    (when (or event-trace-path (and audio-trace-path audio-scene?))
      ;; Restart replaces an unfinished attempt rather than mixing its events
      ;; with the new round.  No partial CSV is written for the discarded run.
      (stop-trace-auto-save!)
      (when trace-state
        (discard-gui-event-tracer! trace-state)
        (set! trace-state #f))
      (when event-trace-path
        (set! trace-output-path (next-trace-output-path event-trace-path))
        (set! trace-state (start-gui-event-tracer trace-output-path))
        (trace-input! 'christmas-state (christmas-state-enabled? christmas))
        (eprintf "IK+ event trace started: ~a (auto-save in ~a s)\n"
                 trace-output-path (/ trace-ms 1000)))
      (when audio-trace-state
        (set! audio-trace-state #f)
        (effects-trace! effects #f))
      (when (and audio-trace-path audio-scene?)
        (set! audio-trace-state (make-audio-trace #:scene scene))
        (effects-trace! effects #t))
      (set! trace-auto-save-timer
            (new timer%
                 [notify-callback
                  (lambda ()
                    (set! trace-auto-save-timer #f)
                    (save-event-trace!))]))
      (send trace-auto-save-timer start trace-ms #t)))

  (define (reset-timing-diagnostics!)
    ;; The explicit full GC on R is not an in-gameplay timing outlier.
    (set! frame-gap-count 0)
    (set! frame-gap-next 0)
    (set! last-render-finished-ms #f)
    (set! gc-baseline-ms (current-gc-milliseconds))
    (set! last-render-gc-ms gc-baseline-ms)
    (set! long-gaps-with-gc 0)
    (set! max-timer-gap-ms 0.0)
    (set! extra-catch-up-ticks 0)
    (set! catch-up-bursts 0))

  (define (recent-frame-gap-stats)
    (if (zero? frame-gap-count)
        (values #f #f)
        (let* ([ordered (sort (for/list ([i (in-range frame-gap-count)])
                                (vector-ref frame-gaps i)) <)]
               [p95-index (sub1 (inexact->exact
                                 (ceiling (* 0.95 frame-gap-count))))])
          (values (list-ref ordered p95-index) (last ordered)))))

  (define (format-milliseconds value)
    (if value (real->decimal-string value 1) "n/a"))

  (define (record-render! started)
    (define finished (current-inexact-monotonic-milliseconds))
    (define gc-now (current-gc-milliseconds))
    (when (and (not paused?) last-render-finished-ms)
      (define gap (max 0.0 (- finished last-render-finished-ms)))
      (vector-set! frame-gaps frame-gap-next gap)
      (set! frame-gap-next (modulo (add1 frame-gap-next) frame-gap-capacity))
      (set! frame-gap-count (min frame-gap-capacity (add1 frame-gap-count)))
      ;; A correlation, not proof that GC caused the long callback interval.
      (when (and (> gap 30.0) (> gc-now last-render-gc-ms))
        (set! long-gaps-with-gc (add1 long-gaps-with-gc))))
    ;; Explicit paused/manual frames are not samples of a running game.
    (set! last-render-finished-ms (and (not paused?) finished))
    (set! last-render-gc-ms gc-now)
    (set! last-render-ms (- finished started))
    (set! frame-count (add1 frame-count))
    (define elapsed (- finished fps-start-ms))
    (when (>= elapsed 1000.0)
      (set! callback-rate (/ (* 1000.0 frame-count) elapsed))
      (set! frame-count 0)
      (set! fps-start-ms finished)))

  (define (request-frame!)
    (when (and view (not closed?) (not failed?))
      (when trace-state
        (define moment (current-inexact-milliseconds))
        (trace-gui-span! trace-state 'request-render moment moment))
      (if gpu? (send view request-gpu-render) (send view refresh))))

  (define clock-revision 0)
  (define (reset-clock!)
    (set! clock-revision (add1 clock-revision))
    (set! remainder-ms 0.0)
    (set! previous-ms (current-inexact-monotonic-milliseconds)))

  (define (capture-active?)
    (or periscope-recording periscope-export-timer ambient-recording ambient-export-timer))

  (define (visible-christmas)
    (and (christmas-state-enabled? christmas) (not initial-ambient)
         (not (capture-active?)) christmas-art))

  (define (christmas-tick)
    (christmas-view-weather-tick (christmas-snapshot christmas)))

  (define (toggle-christmas!)
    (define enable? (not (christmas-state-enabled? christmas)))
    (with-handlers ([exn:fail? (lambda (e) (eprintf "IK+ Christmas artwork: ~a\n" (exn-message e)))])
      (when (and enable? (not christmas-art))
        (set! christmas-art (make-christmas-renderer)))
      (christmas-set-enabled! christmas enable?)
      (effects-set-christmas! effects enable?)
      (trace-input! 'christmas-toggle (list enable? sounds?))
      (refresh-labels!)
      (request-frame!)))

  (define (input-source slot)
    (cond [match-sources (vector-ref match-sources slot)]
          [setup (vector-ref (player-setup-sources setup) slot)]
          [(attract-playback?) #f]
          [else (and (= slot 0) (or solo-pad 'keyboard))]))

  (define (pad-sample id)
    (and pad id (findf (lambda (s) (eqv? (controller-sample-id s) id)) (controller-samples pad))))

  (define (trace-input! name detail [began #f] [finished #f]
                        #:code [code #f] #:codes [codes #f] #:slot [slot #f] #:device [id #f])
    (when trace-state
      (define now (or finished (current-inexact-milliseconds)))
      (define source (or id (and slot (input-source slot))))
      (define sample (pad-sample source))
      (define slots (or match-sources (and setup (player-setup-sources setup))
                        (and (attract-playback?) '#(#f #f #f))))
      (trace-gui-span! trace-state name (or began now) now
                       #:input (list scene
                                     (and sample (controller-sample-sequence sample))
                                     (and sample (controller-sample-generation sample))
                                     code
                                     (and code sample (player-input-pad-ready? input source)
                                          (- (current-inexact-monotonic-milliseconds)
                                             (controller-sample-time-ms sample)))
                                     detail (and slot (add1 slot)) (and (number? source) source)
                                     (or slots (vector 'keyboard solo-pad))
                                     (and codes (vector-ref codes 0))
                                     (and codes (vector-ref codes 1))
                                     (and codes (vector-ref codes 2))
                                     (and codes
                                          (for/vector #:length 3 ([i (in-range 3)])
                                            (define s (pad-sample (input-source i)))
                                            (and s (controller-sample-generation s))))))))

  (define (ensure-controller-paused! disconnected?)
    (unless (or (attract-active?) (title-scene?) (capture-active?) (not (scene-open?)))
      (when disconnected? (set! controller-disconnected? #t))
      (cond [(not paused?)
             (cancel-fight-pause-request!)
             (change-pause! #t #:reason (if disconnected? 'controller-loss 'focus-loss))]
            [disconnected?
             (pause-control-freeze! pause-control 'controller-loss)
             (request-frame!)])))

  (define (note-game-activation! active?)
    (unless (eq? active? (player-input-focused? input))
      (player-input-focus! input active? #:consume-keys? (or (attract-active?) (highscore-scene?)))
      (unless active?
        (christmas-reset-prefix! christmas-activation)
        (when (or (highscore-scene?)
                  (if match-sources (ormap number? (vector->list match-sources)) solo-pad))
          (ensure-controller-paused! #f)))
      (trace-input! 'controller-focus (if active? 'active 'inactive))))

  (define (select-solo-pad! sample)
    (set! solo-pad (controller-sample-id sample))
    (set! solo-pad-guid (controller-device-guid (controller-sample-device sample))))

  (define (update-solo-pad! samples lost)
    (cond [(and solo-pad (memv solo-pad lost))
           (set! solo-pad #f)
           #t]
          [(not solo-pad)
           (define sample
             (findf (lambda (s) (or (not solo-pad-guid)
                                    (equal? solo-pad-guid (controller-device-guid (controller-sample-device s)))))
                    samples))
           (when sample (select-solo-pad! sample))
           #f]
          [else #f]))

  (define (missing-match-slots)
    (if match-sources (missing-source-slots player-count match-sources) '()))

  (define (select-recovery-slot! slot)
    (when (memv slot (missing-match-slots))
      (set! recovery-slot slot)
      (request-frame!)))

  (define (claim-player-source! source)
    (and recovery-slot (not (source-slot match-sources source))
         (let ([slot recovery-slot])
           (set! match-sources (set-player-source match-sources slot source))
           (set! recovery-slot (first-missing-match-slot))
           (consume-scene-input! 'player-reconnect)
           (trace-input! 'controller-action 'rejoin #:slot slot #:device (and (number? source) source))
           (refresh-labels!)
           (request-frame!)
           #t)))

  (define (first-missing-match-slot)
    (define missing (missing-match-slots))
    (and (pair? missing) (car missing)))

  (define (service-match-controllers! edges lost solo-lost?)
    (define before match-sources)
    (when match-sources (set! match-sources (remove-player-sources match-sources lost)))
    (cond
      [(if match-sources (not (eq? before match-sources)) solo-lost?)
       (set! recovery-slot (first-missing-match-slot))
       (ensure-controller-paused! (not match-sources))]
      [else
       (define assigned (or match-sources (vector solo-pad)))
       (define command (controller-action-for-players
                        edges assigned scene (or paused? (and fight (fight-pause-active? fight)))))
       (cond [(and command (eq? (car command) 'title))
              (trace-input! 'controller-action 'title #:device (cdr command)
                            #:slot (source-slot assigned (cdr command)))
              (enter-title!)]
             [recovery-slot
              (for/or ([edge (in-list edges)]
                       #:unless (source-slot assigned (source-edge-id edge))
                       #:when (eq? 'confirm (controller-setup-action (source-edge-observation edge))))
                (claim-player-source! (source-edge-id edge)))]
             [command
              (trace-input! 'controller-action (car command) #:device (cdr command)
                            #:slot (source-slot assigned (cdr command)))
              (dispatch-scene-action! (car command))])]))

  (define (service-score-controller! edges solo-lost?)
    (unless (eq? score-source 'keyboard)
      (cond [solo-lost? (ensure-controller-paused! #t)]
            [else
             (for/or ([edge (in-list edges)] #:when (eqv? solo-pad (source-edge-id edge)))
               (define action (controller-highscore-action
                               (source-edge-observation edge)
                               (highscore-browsing? score-session) paused?))
               (and action
                    (begin
                      (trace-input! 'controller-action action #:device solo-pad #:slot 0)
                      (dispatch-scene-action! action)
                      #t)))])))

  (define (service-attract-controller! edges)
    (define command (controller-action-for-attract edges))
    (when command
      (case (car command)
        [(title) (enter-title! #:reason (cdr command))]
        [(play) (start-selected-game! (cdr command))])))

  (define (service-controller!)
    (cond
      [score-closing? (void)]
      [(capture-active?) (player-input-rearm! input)]
      [(and pad (not closed?) (not failed?)
            (memq (controller-state pad) '(waiting connected disconnected)))
       (define began (and trace-state (current-inexact-milliseconds)))
       (define old-state (controller-state pad))
       (define samples (controller-poll-all! pad))
       (define batch (player-input-observe! input samples))
       (define lost (input-batch-lost batch))
       (define solo-lost? (update-solo-pad! samples lost))
       (define state (controller-state pad))
       (when (and (eq? state 'unavailable) (not (eq? state old-state)))
         (eprintf "IK+ controller: ~a\n" (controller-error pad)))
       (when trace-state
         (define end (current-inexact-milliseconds))
         (define discovery (controller-discovery-ms pad))
         (trace-input! (if discovery 'controller-discovery 'controller-poll)
                       (and discovery (list 'enumeration-open-ms discovery)) began end))
       (when (input-batch-changed? batch)
         (trace-input! 'controller-connection (list state lost (map controller-sample-id samples)))
         (request-frame!))
       (cond [(title-scene?) (service-title-controllers! (input-batch-edges batch) lost)]
             [(attract-playback?) (service-attract-controller! (input-batch-edges batch))]
             [(highscore-scene?) (service-score-controller! (input-batch-edges batch) solo-lost?)]
             [else (service-match-controllers! (input-batch-edges batch) lost solo-lost?)])]))

  (define (close-controller!)
    (when pad
      (with-handlers ([exn:fail? (lambda (e) (eprintf "IK+ controller: ~a\n" (exn-message e)))])
        (controller-close! pad))
      (player-input-observe! input '())))

  (define (audio-status)
    (cond [(not sounds?) "OFF"]
          [(capture-active?) "muted for capture"]
          [else (case (effects-engine-status effects)
                  [(ready) (if (and music? music-available?)
                               "music + original samples" "original samples")]
                  [(unavailable stopped) "unavailable (see terminal)"]
                  [else "starting"])]))

  ;; Some Racket GUI versions reject multiline message% labels. Use one
  ;; native message% per line, updating only those whose text has changed.
  (define (make-diagnostic-lines parent count)
    (for/vector ([_ (in-range count)])
      (new message% [parent parent] [label " "] [auto-resize #t])))

  (define (set-diagnostic-lines! controls content)
    (define lines (string-split content "\n" #:trim? #f))
    (when (> (length lines) (vector-length controls))
      (error 'set-diagnostic-lines! "too many diagnostic lines: ~a" (length lines)))
    (define displayed
      (append lines (make-list (- (vector-length controls) (length lines)) " ")))
    (for ([control (in-vector controls)] [line (in-list displayed)])
      (define visible-line (if (string=? line "") " " line))
      (unless (string=? (send control get-label) visible-line)
        (send control set-label visible-line))))

  (define (diagnostics-visible?)
    (and debug-window (send debug-window is-shown?)))

  (define (update-scene-controls!)
    (send bonus-controls-panel enable (bonus-scene?))
    (send practice-controls-panel enable (practice-bonus?))
    (send restart-button set-label
          (cond [(title-scene?) "Restart title (R)"]
                [(attract-playback?) "Restart idle loop (R)"]
                [(or campaign (fight-scene?) (highscore-scene?)) "Restart campaign (R)"]
                [else "Restart practice (R)"]))
    (send fps-control set-value (active-fps-visible?))
    (set-diagnostic-lines!
     help-label
     (case scene
       [(title)
        "LEFT/RIGHT: player count\nENTER/SPACE or click: select\nB: ball-and-shield practice\nO: bomb practice  H: Top 50\nP: pause  N: step when paused\nR: restart title  Esc: back or quit\nF: FPS  F1: diagnostics\nM: audio  F3: music  L: save trace"]
       [(highscores)
        (if (eq? score-origin 'attract)
            "UP/DOWN: browse the Top 50\nENTER/SPACE: start game\nEsc: title  R: restart idle loop\nP: pause  N: step when paused"
            "LEFT/RIGHT: choose a letter\nSPACE: accept a letter\nUP/DOWN: browse the Top 50\nENTER or SPACE: finish browsing\nP: pause  R: new solo campaign\nEsc: finish and return to title")]
       [(fight)
        (if (demo-scene?)
            "ENTER/SPACE: start game\nEsc: title  R: restart idle loop\nP: animated pause  S: pause effects\nF6–F10: speed  B: belt rank\nM: audio  F3: music\nF: FPS  F1: diagnostics\nL: save trace"
            (string-append
             "ARROWS: direction  SPACE: Fire\nP: animated pause  S: pause effects\nSPACE: resume while dancing\nF6–F10: speed  B: belt rank\n"
             "F1: diagnostics  F: FPS\nM: audio  F3: music\nR: new campaign / 5 s trace\nL: save early  Esc: title"))]
       [(bomb)
        "ARROWS: move  DOWN: footsweep\nRelease and press DOWN to kick again\nSPACE: Fire  P: pause  N: step\nR: restart  Esc: title\nF1: diagnostics  F: FPS\nM: audio  F3: music  L: trace"]
       [else
        (if campaign
            (string-append "ARROWS: move shield\nP: pause  N: step when paused\n"
                           "R: new campaign / 5 s trace\nEsc: title  L: save early\n"
                           "F1: diagnostics  F: FPS\nM: audio  F3: music")
            (string-append
             "ARROWS: move shield\n0–3: select ball; click to inspect\nP/Space: pause  N: tick  S: spawn\n"
             "T: traces  O: ball outline  F: FPS\nF1: diagnostics  F3: music\n"
             "C: collisions  H: fighter hits\nM: audio  D: debug deflection\n"
             "R: new 5 s trace; L: save early\nEsc: return to title"))])))

  (define (attract-status)
    (format "Idle loop: ~a / generation ~a\nCycles: ~a   Seed: $~x"
            (attract-session-phase attract) (attract-session-generation attract)
            (attract-session-cycles attract) (attract-session-seed attract)))

  (define (refresh-title-labels!)
    (set-diagnostic-lines!
     tick-label
     (format "TITLE~a\nStage ~a: ~a\nStage tick: ~a\nPAL services: ~a\nPreview frames: ~a\nAudio: ~a\n~a~a"
             (if paused? " (PAUSED)" "")
             (title-state-stage title) (title-stage-name title)
             (title-state-tick title) (title-state-service-count title)
             (title-state-preview-frame title) (audio-status) (attract-status)
             (if attract-error (format "\nDemo unavailable. R to retry.\n~s" attract-error) "")))
    (for ([labels (in-list (list shield-label ball-label background-label
                                 periscope-capture-label ambient-capture-label))])
      (set-diagnostic-lines! labels "")))

  (define (refresh-labels!)
    ;; Diagnostic labels share the GUI eventspace with the game. When hidden,
    ;; skip *all* string formatting, message% updates and layout work.
    (when (diagnostics-visible?)
      (set! last-diagnostics-refresh-ms
            (current-inexact-monotonic-milliseconds))
      (when pause-effects-control
        (send pause-effects-control enable (and fight (fight-pause-active? fight) (not paused?)))
        (send pause-effects-control set-value (and fight (fight-pause-effects? fight) #t)))
      (set-diagnostic-lines!
       scenery-label
       (format "SCENERY  event ~a / tick ~a / draws ~a~nMaster ~a  Mode ~a  Border ~a~nRequests ~a~nPause ~a"
               (scenery-world-event scenery-state) (scenery-world-tick scenery-state)
               (scenery-world-draws scenery-state)
               (cond [score-session (highscore-session-master score-session)]
                     [campaign (campaign-master campaign)]
                     [fight (fight-state-master fight)]
                     [title (title-state-master title)] [else 0])
               (cond [(title-scene?) 8] [(highscore-scene?) 4] [(bomb-scene?) 7]
                     [(bonus-scene?) 5] [(and fight (fight-pause-active? fight)) 6]
                     [(fight-scene?) 1] [else 0])
               (and score-session (highscore-session-border-ticks score-session) #t)
               (vector->list (scenery-world-requests scenery-state))
               (list (pause-control-mode pause-control (and fight (fight-pause-active? fight)))
                     (pause-control-reason pause-control)
                     (and fight (fight-pause-diagnostics fight)))))
      (case scene
        [(title) (refresh-title-labels!)]
        [(highscores)
         (set-diagnostic-lines!
          tick-label
          (format "TOP 50~a\n~a\nPAL services: ~a\n~s~a"
                  (if paused? " (PAUSED)" "")
                  (if score-session (highscore-session-phase score-session) "Loading scores")
                  (if score-session (highscore-session-tick score-session) 0)
                  (or score-error score-file)
                  (if (eq? score-origin 'attract) (string-append "\n" (attract-status)) "")))
         (for ([labels (in-list (list shield-label ball-label background-label
                                      periscope-capture-label ambient-capture-label))])
           (set-diagnostic-lines! labels ""))]
        [(fight) (refresh-fight-labels!)]
        [(bonus) (refresh-bonus-labels!)]
        [(bomb) (refresh-bomb-labels!)])
      (refresh-controller-labels!)
      (when perf-label
        (let-values ([(gap-p95 gap-max) (recent-frame-gap-stats)])
          (define holiday (christmas-snapshot christmas))
          (set-diagnostic-lines! perf-label
                (format "RENDERER\n~a / ~a\nNative: 320 x 200\nScale: ~ax\nCallback: ~a ms\nCallbacks/s: ~a\nGap samples: ~a / 256\nGap p95: ~a ms\nGap max: ~a ms\nTimer gap max: ~a ms\nCatch-up ticks: ~a (~a bursts)\nGC CPU since R: ~a ms\nLong gaps + GC: ~a\nChristmas: ~a  Weather: ~a"
                        (if gpu? "GPU" "CPU")
                        (if gpu? (send view get-gpu-backend) "raster")
                        current-scale
                        (real->decimal-string last-render-ms 2)
                        (real->decimal-string callback-rate 1)
                        frame-gap-count
                        (format-milliseconds gap-p95)
                        (format-milliseconds gap-max)
                        (format-milliseconds max-timer-gap-ms)
                        extra-catch-up-ticks catch-up-bursts
                        (- (current-gc-milliseconds) gc-baseline-ms)
                        long-gaps-with-gc
                        (if (christmas-view-enabled? holiday) "ON" "OFF")
                        (christmas-view-weather-tick holiday)))))))

  (define (controller-action-available? accessor)
    (and pad
         (for/or ([sample (in-list (controller-samples pad))]
                  #:when (or (title-scene?) (attract-playback?)
                             (if match-sources (source-slot match-sources (controller-sample-id sample))
                                 (eqv? (controller-sample-id sample) solo-pad))))
           (pad-pressed? (controller-sample-available sample)
                         (accessor (controller-sample-profile sample))))))

  (define (assigned-source-name source)
    (cond [(eq? source 'keyboard) "Keyboard"]
          [(pad-sample source) => (lambda (sample) (controller-device-name (controller-sample-device sample)))]
          [else "Controller"]))

  (define (refresh-controller-labels!)
    (when (and pad controller-label controller-help-label)
      (define state (controller-state pad))
      (define inventory (controller-inventory pad))
      (set-diagnostic-lines!
       controller-label
       (string-join
        (cons (format "SDL ~a  /  ~a mapped  /  poll ~a ms" state (length (controller-samples pad))
                      (format-milliseconds (controller-poll-ms pad)))
              (for/list ([slot (in-range (cond [setup (player-setup-count setup)]
                                               [match-sources player-count]
                                               [(attract-playback?) 0] [else 1]))])
                (define source (input-source slot))
                (define sample (pad-sample source))
                (cond [sample
                       (format "P~a  ~a #~a/g~a  ~a"
                               (add1 slot) (assigned-source-name source) source
                               (controller-sample-generation sample)
                               (if (player-input-pad-ready? input source)
                                   (pad-buttons (controller-sample-buttons sample)) "release controls"))]
                      [source (format "P~a  ~a" (add1 slot) (assigned-source-name source))]
                      [else (format "P~a  ~a" (add1 slot) (if setup "waiting to join" "disconnected"))])))
        "\n"))
      (set-diagnostic-lines!
       controller-help-label
       (if (pair? (controller-samples pad))
           (string-join
            (filter values
                    (list
                     (cond [(attract-playback?)
                            (if (highscore-scene?) "D-pad: scroll  A/B: start game" "A/B: start game")]
                           [else
                            (case scene
                              [(title) (and (controller-action-available? pad-profile-fire)
                                            "D-pad: players  A/B: select or join")]
                              [(highscores) "D-pad: initials or scroll  A/B: Fire"]
                              [(bonus) "D-pad: move shield"]
                              [else (if (controller-action-available? pad-profile-fire)
                                        "D-pad + face button: Fire moves" "D-pad: direction")])])
                     (and (controller-action-available? pad-profile-start)
                          (if (or (title-scene?) (attract-playback?))
                              "Start: start game" "Start: pause or resume"))
                     (and (controller-action-available? pad-profile-select)
                          (cond [(title-scene?) (and (not setup) "Select: Top 50")]
                                [(or (attract-playback?) (highscore-browsing? score-session))
                                 "Select: return to title"]
                                [else "Select while paused: return to title"]))))
            "\n")
           ""))))

  (define (refresh-fight-labels!)
    (for ([labels (in-list (list background-label
                                 periscope-capture-label ambient-capture-label))])
      (set-diagnostic-lines! labels ""))
    (cond
      [fight-error
       (set-diagnostic-lines! shield-label "")
       (set-diagnostic-lines! ball-label "")
       (set-diagnostic-lines! tick-label (format "FIGHT stopped~n~s~nR: retry" fight-error))]
      [fight
       (match-define (list tick phase frame wait round time slots) (fight-session-diagnostics fight))
       (set-diagnostic-lines!
        tick-label
        (format "~a~a (~a)~nPAL service: ~a~nPublished frame byte: ~a~nService ticks since swap: ~a~nRound ~a   Time ~a~nSpeed: ~a / 4~nAudio: ~a~a"
                (if (demo-scene?) "DEMO" "FIGHT") (if paused? " (PAUSED)" "") phase tick frame wait
                (bcd->integer round) (bcd->integer time) (fight-speed fight) (audio-status)
                (if (demo-scene?) (string-append "\n" (attract-status)) "")))
       (set-diagnostic-lines!
        shield-label
        (string-join
         (for/list ([s (in-list slots)])
           (match-define (list slot request move pose x facing hold hit wait points score) s)
           (format "~a   ~a pips   ~a score~n  req $~x move $~x pose $~x   X ~a / facing ~a~n  hold ~a recovery ~a + ~a"
                   (vector-ref '#("White" "Red" "Blue") slot) points (bcd->integer score)
                   request move pose x facing hold hit wait))
         "\n"))
       (define hit (fight-last-contact fight))
       (set-diagnostic-lines!
        ball-label
        (if hit
            (format "LAST CONTACT~nAttacker ~a to target ~a   Class ~a~nAttack ~a, lane ~a, geometry ~a   Reach ~a / ~a"
                    (fight-contact-attacker hit) (fight-contact-target hit) (fight-contact-class hit)
                    (fight-contact-attack-index hit) (fight-contact-lane hit) (fight-contact-geometry hit)
                    (fight-contact-delta hit) (fight-contact-width hit))
            ""))]))

  (define (refresh-bonus-labels!)
    (cond [fight-error
           (set-diagnostic-lines! tick-label (format "CAMPAIGN stopped~n~s~nR: retry" fight-error))
           (for ([labels (in-list (list shield-label ball-label background-label))])
             (set-diagnostic-lines! labels ""))]
          [else (refresh-bonus-detail!)]))

  (define (refresh-bomb-labels!)
    (define s bomb-current)
    (define live
      (and s (for/sum ([slot (in-vector (bomb-session-slots s))])
               (if (positive? (ball-flags (bomb-slot-motion slot))) 1 0))))
    (set-diagnostic-lines!
     tick-label
     (if s
         (format "BOMB BONUS~a~nPhase: ~a  Hold: ~a~nPAL service: ~a~nDifficulty: ~a~nBorn: ~a / 32~nObserved active: ~a~nLive flags: ~a / 10~nKicks: ~a  Points: ~a~nHit: ~a  Complete: ~a~nAudio: ~a"
                 (if paused? " (PAUSED)" "") (bomb-session-phase s) (bomb-session-hold s)
                 (bomb-session-tick s) (bomb-session-difficulty s)
                 (bomb-session-spawned s) (bomb-session-active-count s) live
                 (bomb-session-kicks s) (bomb-session-points s)
                 (bomb-session-hit? s) (bomb-session-complete? s) (audio-status))
         (format "BOMB stopped~n~a~nR: retry" fight-error)))
    (when s
      (define slot-index
        (for/first ([slot (in-vector (bomb-session-slots s))] [index (in-naturals)]
                    #:when (positive? (ball-flags (bomb-slot-motion slot)))) index))
      (define data (bomb-diagnostics s))
      (set-diagnostic-lines!
       ball-label
       (if slot-index
           (let* ([slot (vector-ref (bomb-session-slots s) slot-index)]
                  [b (bomb-slot-motion slot)])
             (format "OBJECT ~a~nState: ~a  Flags: $~x~nX: $~x  Y: $~x~nVX: ~a  VY: ~a~nFuse: ~a  Wait: ~a~nSpawn interval: ~a~nCountdown: ~a~nWait base: ~a~nMask generation: ~a"
                     slot-index (bomb-slot-state slot) (ball-flags b)
                     (ball-x b) (ball-y b) (ball-vx b) (ball-vy b)
                     (bomb-slot-fuse slot) (bomb-slot-wait slot)
                     (list-ref data 5) (list-ref data 6) (list-ref data 7)
                     (bomb-contacts-generation (bomb-session-contacts s))))
           (format "NO ACTIVE OBJECT~nSpawn interval: ~a~nCountdown: ~a~nWait base: ~a~nMask generation: ~a"
                   (list-ref data 5) (list-ref data 6) (list-ref data 7)
                   (bomb-contacts-generation (bomb-session-contacts s))))))
    (for ([labels (in-list (list shield-label background-label
                                 periscope-capture-label ambient-capture-label))])
      (set-diagnostic-lines! labels "")))

  (define (refresh-bonus-detail!)
    (when tick-label
      (set-diagnostic-lines! tick-label
            (format "PAL tick: ~a\n~a\nSpawned: ~a / 64\nLive: ~a / 4\nNext speed (8.8 hex): $~a\nGravity: ~a / 256\nShield deflections: ~a\nBonus score: ~a pts\nAudio: ~a\nMode: ~a"
                    (world-frame simulation)
                    (if campaign
                        (format "Round ~a   ~a   Difficulty ~a"
                                (bcd->integer (campaign-round-number campaign))
                                (if (eqv? (campaign-participant campaign) 1) "Red" "White")
                                (campaign-ball-difficulty campaign))
                        (format "Elapsed: ~a s" (real->decimal-string (/ (world-frame simulation) 50.0) 2)))
                    (world-spawned simulation)
                    (length (world-snapshot simulation))
                    (number->string (world-speed simulation) 16)
                    (world-gravity simulation)
                    (bonus-score-deflections progress)
                    (bonus-score-points progress)
                    (audio-status)
                    (cond [failed? "rendering failed"]
                          [paused? "PAUSED"]
                          [campaign
                           (if (eq? (campaign-phase campaign) 'bonus-play)
                               (bonus-session-phase session)
                               (format "~a (~a ticks left)" (campaign-phase campaign)
                                       (campaign-hold campaign)))]
                          [(and (world-hit? simulation) (bonus-finished? session))
                           "ROUND OVER (HIT) — press R"]
                          [(world-hit? simulation) "HIT — remaining objects in play"]
                          [(bonus-score-survival-awarded? progress) "SURVIVED! +5000 points"]
                          [(bonus-finished? session) "FINISHED"]
                          [else "RUNNING"]))))
    (when shield-label
      (define defender (bonus-session-defender session))
      (define fighter (bonus-fighter session))
      (define shield (bonus-shield session))
      (set-diagnostic-lines! shield-label
            (format "SHIELD & FIGHTER\nPose: ~a / 6\nShield view: ~a\nShield screen: ~a\nFighter frame: ~a\nMirrored: ~a\nPixel collisions: ~a\nFighter hits: ~a"
                    (shield-state defender)
                    (if shield (vector-ref '#("left side" "front" "right side")
                                           (shield-placement-view shield)) "gone")
                    (if shield (format "(~a, ~a)" (shield-placement-x shield)
                                       (shield-placement-y shield)) "-")
                    (fighter-placement-pose fighter)
                    (if (fighter-placement-mirrored? fighter) "yes" "no")
                    (if (or campaign collisions?) "on (retail 1-bit model)" "off")
                    (if (or campaign player-hit?) "on (scene masks provisional)" "off"))))
    (when ball-label
      (define b (vector-ref (world-balls simulation) selected-slot))
      (set-diagnostic-lines! ball-label
            (if b
                (format "SLOT ~a\nPosition: (~a, ~a)\nX raw: ~a\nY raw: ~a\nVX raw: ~a\nVY raw: ~a\nVariant: ~a\nPhase: ~a / 8\nFlags (hex): $~a\nBounces: ~a"
                        selected-slot (ball-screen-x b) (ball-screen-y b)
                        (ball-x b) (ball-y b)
                        (ball-vx b) (ball-vy b)
                        (vector-ref variant-labels (ball-sprite b))
                        (ball-phase b)
                        (number->string (ball-flags b) 16)
                        (ball-bounces b))
                (format "SLOT ~a\nEmpty" selected-slot))))
    (when background-label
      (set-diagnostic-lines!
         background-label
         (format "BACKGROUND (~a)\nFalling: ~a  Settled: ~a / 30\nWorm: ~a\nPeriscope: ~a\nRetail ambient: ~a"
                 (if background-animations? "ON" "OFF")
                 (length (background-world-flying background-state))
                 (length (background-world-grounded background-state))
                 (if (background-world-worm-x background-state) "ACTIVE" "idle")
                 (if periscope-showcase-state
                     "8 RETAIL SCRIPTS"
                     (or (background-periscope-frame background-state)
                         "idle"))
                 (let ([view (ambient-current-view ambient-state)])
                   (if view (format "~a / site ~a / pose ~a"
                                    (ambient-view-kind view)
                                    (ambient-view-location view)
                                    (ambient-view-frame view))
                       "idle")))))
    (when periscope-capture-label
      (set-diagnostic-lines! periscope-capture-label periscope-capture-status))
    (when ambient-capture-label
      (set-diagnostic-lines! ambient-capture-label ambient-capture-status)))

  (define (maybe-refresh-labels!)
    ;; The 50 Hz timer calls this, but GUI diagnostics only update at 4 Hz.
    ;; Explicit user actions still refresh immediately when the window is open.
    (when (and (diagnostics-visible?)
               (>= (- (current-inexact-monotonic-milliseconds)
                      last-diagnostics-refresh-ms)
                   diagnostics-refresh-ms))
      (define began (and trace-state (current-inexact-milliseconds)))
      (when periscope-showcase-state
        (set! periscope-capture-status
              (format "Recording: ~a / ~a (50 Hz)"
                      periscope-recorded-count periscope-capture-length)))
      (when ambient-showcase-state
        (set! ambient-capture-status
              (format "Ambient recording: ~a / ~a (50 Hz)"
                      ambient-recorded-count ambient-capture-target)))
      (refresh-labels!)
      (when trace-state
        (trace-gui-span! trace-state 'diagnostics-refresh
                         began (current-inexact-milliseconds)))))

  (define (remember-positions!)
    (for ([slot (in-range 4)])
      (define b (vector-ref (world-balls simulation) slot))
      ;; A slot may be freed and immediately reused by a different ball.
      ;; Compare object identity to avoid drawing a false connecting segment.
      (define previous-points
        (if (eq? b (vector-ref last-objects slot))
            (vector-ref histories slot)
            '()))
      (vector-set! histories slot
                   (if b
                       (take (cons (cons (ball-screen-x b) (ball-screen-y b))
                                   previous-points)
                             (min max-trail-points (add1 (length previous-points))))
                       '()))
      (vector-set! last-objects slot b)))

  (define (scenery-service-step! [context #f])
    (define mode (cond [(bomb-scene?) 7] [(bonus-scene?) 5] [else 1]))
    (define master
      (bitwise-and #xff
                   (add1 (cond [(practice-bomb?) (bomb-session-master bomb-practice)]
                               [(practice-bonus?) (bonus-session-tick session)]
                               [else (scenery-world-tick scenery-state)]))))
    (define actual (or context (service-context master mode #f)))
    (if (or (capture-active?) initial-ambient)
        (begin (water-step! water-state (service-context-master actual))
               (foam-step! foam-state water-state (service-context-master actual))
               (when initial-ambient
                 (if (eq? initial-ambient 'leaf-eater)
                     (background-step! background-state)
                     (ambient-step-active! ambient-state
                                           (add1 (ambient-world-tick ambient-state))
                                           (service-context-master actual)
                                           (vector-ref (water-world-phases water-state) 17)))))
        (scenery-service! scenery-state actual water-state foam-state
                          #:trace (and trace-state
                                       (lambda (kind detail)
                                         (define at (current-inexact-milliseconds))
                                         (trace-gui-span! trace-state kind at at detail))))))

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
      (unless (bonus-finished? session) (remember-positions!))
      intent))

  (define (trace-title-span! name start end)
    (trace-gui-span! trace-state name start end
                     (list 'title (title-state-stage title) (title-state-tick title)
                           (title-state-preview-frame title) (title-frame-revision title))))

  (define (title-single-step!)
    (with-handlers ([exn:fail?
                     (lambda (e)
                       (set! title-unavailable? #t)
                       (eprintf "IK+ title stopped: ~a. Starting the bonus round.\n" (exn-message e))
                       (enter-bonus!))])
      (define started (and trace-state (current-inexact-milliseconds)))
      (when (title-finished? title) (title-reset! title))
      (define transition (attract-title-step! attract title))
      (when trace-state (trace-title-span! 'title-step started (current-inexact-milliseconds)))
      (when (eq? transition 'begin-demo)
        (record-attract! 'attract-complete 'title)
        (enter-demo!))))

  (define (mark-fight-error! e)
    (unless fight-error
      (set! fight-error (exn-message e))
      (effects-reset! effects)
      (eprintf "IK+ campaign stopped: ~a\n" fight-error)
      (refresh-labels!)
      (request-frame!)))

  (define (trace-bonus-sound! phase id context source slot impact deflection delay)
    (audio-trace-model! audio-trace-state
                        (cond [campaign (campaign-tick campaign)]
                              [(bomb-scene?) (bomb-session-tick bomb-current)]
                              [else (bonus-session-tick session)])
                        (effects-engine-generation effects)
                        phase id context source slot impact deflection delay))

  (define (trace-campaign-event! kind detail)
    (if (memq kind '(publication round-phase contact sound))
        (trace-fight-event! kind detail)
        (when trace-state
          (define now (current-inexact-milliseconds))
          (match-define (list generation tick round nominal played difficulty slot phase totals
                              ball-difficulty bomb-difficulty payload)
            detail)
          (trace-gui-span! trace-state kind now now
                           #:campaign (list generation tick (bcd->integer round) nominal played
                                            difficulty slot phase (map bcd->integer totals)
                                            ball-difficulty bomb-difficulty payload)))))

  (define (campaign-single-step! codes)
    (and (not fight-error) campaign
         (with-handlers ([exn:fail? (lambda (e) (mark-fight-error! e) #f)])
           (define result
             (campaign-step! campaign codes
                             #:scenery-step! scenery-service-step!
                             #:trace (and (or trace-state audio-trace-state) trace-campaign-event!)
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
              (finish-scene-change! 'fight #:automatic? #t)]
             [else (when (and (bonus-scene?) (not (bonus-finished? session)))
                     (remember-positions!))])
           (campaign-service-intent result))))

  (define (trace-fight-event! kind detail)
    (when trace-state
      (define at (current-inexact-milliseconds))
      (case kind
        [(publication)
         (match-define (list tick frame phase) detail)
         (trace-gui-span! trace-state 'fight-publication at at
                          #:fight (list tick frame phase #f #f #f #f #f))]
        [(round-phase)
         (match-define (list phase round ticks id) detail)
         (trace-gui-span! trace-state 'fight-phase at at
                          #:fight (list (fight-state-tick fight) #f phase round #f #f #f #f))]
        [(contact)
         (trace-gui-span! trace-state 'fight-contact at at
                          #:fight (list (fight-state-tick fight) #f #f #f
                                        (fight-contact-attacker detail) (fight-contact-target detail)
                                        (fight-contact-attack-index detail) (fight-contact-class detail)))]
        [(pause-entered pause-resumed)
         (trace-gui-span! trace-state kind at at detail)]))
    (when (and audio-trace-state (eq? kind 'sound))
      (match-define (list phase id lane source slot delay) detail)
      (audio-trace-model! audio-trace-state (if campaign (campaign-tick campaign) (fight-state-tick fight))
                          (effects-engine-generation effects) phase id lane source slot #f #f delay)))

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

  (define (game-single-step!)
    (cond
      [(highscore-scene?) (highscore-single-step!) #f]
      [(demo-scene?) (demo-single-step!)]
      [campaign
       (define codes
         (if match-sources
             (for/vector #:length 3 ([source (in-vector match-sources)])
               (controls-fight-code (player-input-controls input source)))
             (vector (controls-fight-code (player-input-controls input 'keyboard solo-pad)) #x0f #x0f)))
       (when trace-state
         (define slot (campaign-participant campaign))
         (trace-input! 'input-tick #f #:slot (or slot (and (not match-sources) 0))
                       #:code (vector-ref codes (or slot 0)) #:codes codes))
       (campaign-single-step! codes)]
      [else
       (define c (player-input-controls input 'keyboard solo-pad))
       (define code (if (practice-bonus?) (controls-shield-nibble c) (controls-fight-code c)))
       (trace-input! 'input-tick #f #:slot 0 #:code code #:codes (and trace-state (vector code #x0f #x0f)))
       (cond [(practice-bomb?)
              (scenery-service-step!)
              (bomb-step! bomb-practice code #:trace (and audio-trace-state trace-bonus-sound!))]
             [(practice-bonus?) (bonus-single-step! code)]
             [else #f])]))

  ;; Live catch-up and explicit single-stepping use the same service boundary.
  (define (service-single-step!)
    (unless (capture-active?)
      (christmas-step! christmas #:weather? background-animations?))
    (if (title-scene?)
        (begin (title-single-step!) #f)
        (game-single-step!)))

  (define (step-without-playback!)
    (define intent (service-single-step!))
    (when (and intent audio-trace-state)
      (audio-trace-program! audio-trace-state (effects-engine-generation effects)
                            intent 'suppressed-output #f)))

  (define (cancel-fight-pause-request!)
    (when fight
      (define cancelled (fight-cancel-pause-request! fight))
      (when (and cancelled trace-state)
        (define at (current-inexact-milliseconds))
        (trace-gui-span! trace-state 'pause-cancelled at at
                         (list cancelled (fight-state-tick fight))))))

  (define (toggle-pause!)
    (unless (and paused? recovery-slot)
      (cond [paused? (change-pause! #f)]
            [(and (fight-scene?) fight
                  (or (fight-pause-active? fight)
                      (eq? (fight-hud-phase (fight-display-hud (fight-presented-frame fight))) 'fight)))
             (when (fight-request-pause! fight)
               (when trace-state
                 (define at (current-inexact-milliseconds))
                 (trace-gui-span! trace-state 'pause-requested at at
                                  (list (fight-state-tick fight) (fight-pause-active? fight))))
               (consume-scene-input! 'pause)
               (when pause-button
                 (send pause-button set-label (if (fight-pause-active? fight) "Pause" "Resume")))
               (request-frame!))]
            [else (change-pause! #t)])))

  (define (change-pause! pause? #:reason [reason 'manual])
    (set! paused? pause?)
    (if pause?
        (pause-control-freeze! pause-control reason)
        (pause-control-resume! pause-control))
    (when pause? (cancel-fight-pause-request!))
    (consume-scene-input! (if paused? 'pause 'resume))
    (highscore-disarm! score-session)
    (unless paused? (set! controller-disconnected? #f))
    (reset-pause-hud!)
    (sync-audio-pause!)
    ;; Do not treat an intentional pause as a missed render callback.
    (set! last-render-finished-ms #f)
    (reset-clock!)
    (when pause-button
      (send pause-button set-label (if paused? "Resume" "Pause")))
    (refresh-labels!)
    (request-frame!))

  (define (advance-one!)
    (cond
      [(title-scene?)
       (when paused?
         (set! title-start-ms #f)
         (service-single-step!))]
      [(and (not recovery-slot) (or paused? (practice-bonus?)))
       (unless paused? (toggle-pause!))
       (step-without-playback!)])
    (refresh-labels!)
    (request-frame!))

  (define (next-spawn!)
    (when (practice-bonus?)
      (unless paused? (toggle-pause!))
      (define previous-count (world-spawned simulation))
      (let loop ([remaining 2000])
        (when (and (positive? remaining)
                   (= previous-count (world-spawned simulation))
                   (not (bonus-finished? session)))
          (step-without-playback!)
          (loop (sub1 remaining))))
      (refresh-labels!)
      (request-frame!)))

  (define (reset-scenery!)
    (set! background-state (make-background-world #:seed #x1988))
    (set! ambient-state (make-ambient-world #:seed #x1992))
    (set! water-state (make-water-world))
    (set! foam-state (make-foam-world #:seed #x18f44))
    (set! scenery-state (make-scenery-world background-state ambient-state)))

  (define (install-bonus-session! next)
    (set! session next)
    (set! simulation (and next (bonus-session-world next)))
    (set! histories (make-vector 4 '()))
    (set! last-objects (make-vector 4 #f))
    (set! progress (and next (bonus-session-score next)))
    (set! selected-slot 0))

  (define (reset-bonus-session!)
    (install-bonus-session! (make-bonus-session collision-buffers #:sound? sounds?))
    (reset-scenery!))

  (define (reset-pause!)
    (set! paused? (and recovery-slot #t))
    (pause-control-reset! pause-control (and recovery-slot 'controller-loss))
    (set! controller-disconnected? #f)
    (reset-pause-hud!)
    (when pause-button (send pause-button set-label (if paused? "Resume" "Pause")))
    (sync-audio-pause!))

  (define (fight-pause-tick)
    (cond [(and campaign (or (bonus-scene?) (bomb-scene?))) (campaign-tick campaign)]
          [(and (fight-scene?) fight) (fight-state-master fight)]
          [(and (highscore-scene?) (eq? score-origin 'attract) score-session)
           (highscore-session-master score-session)]
          [else #f]))

  (define (reset-pause-hud!)
    (define base (and paused? (fight-pause-tick)))
    (set! fight-pause-start-ms (and base (current-inexact-monotonic-milliseconds)))
    (set! fight-pause-phase? (and base (bitwise-bit-set? base 4))))

  (define (reset-scene-timing!)
    (reset-timing-diagnostics!)
    (set! frame-count 0)
    (set! callback-rate 0.0)
    (set! fps-start-ms (current-inexact-monotonic-milliseconds)))

  (define (window-title)
    (format "IK+ — ~a (~a)" (case scene
                              [(title) "Amiga Title"]
                              [(fight) (if (demo-scene?) "Amiga Demo" "Amiga Fight")]
                              [(highscores) "Amiga Top 50"]
                              [(bonus) (if campaign "Amiga Ball Bonus" "Ball Bonus Practice")]
                              [(bomb) (if campaign "Amiga Bomb Bonus" "Bomb Bonus Practice")])
            (if gpu? "GPU" "CPU")))

  (define (consume-scene-input! [reason 'scene])
    (christmas-reset-prefix! christmas-activation)
    (player-input-consume! input)
    (trace-input! 'input-boundary reason))

  (define (record-attract! kind [detail #f])
    (when (or trace-state on-attract-event)
      (define phase (attract-session-phase attract))
      (define generation (attract-session-generation attract))
      (define cycles (attract-session-cycles attract))
      (define seed (attract-session-seed attract))
      (define tick (case scene
                     [(title) (and title (title-state-service-count title))]
                     [(fight) (and fight (fight-state-tick fight))]
                     [(highscores) (and score-session (highscore-session-tick score-session))]
                     [else #f]))
      (trace-input! kind (list phase generation cycles tick seed detail)
                    #:device (and (memq kind '(attract-start attract-cancel)) (number? detail) detail))
      (when on-attract-event
        (on-attract-event (attract-event kind phase generation cycles scene tick seed detail)))))

  (define (cancel-attract! reason)
    (when (attract-active?)
      (attract-cancel! attract)
      (record-attract! 'attract-cancel reason)))

  (define (finish-scene-change! next #:automatic? [automatic? #f])
    (set! scene next)
    (when audio-trace-state (set-audio-trace-scene! audio-trace-state next))
    (consume-scene-input!)
    (cond [automatic? (reset-pause-hud!)]
          [else
           (set! restart-trace-pending? #f)
           (set! restart-until-ms #f)
           (reset-pause!)])
    (reset-scene-timing!)
    (reset-clock!)
    (send window set-label (window-title))
    (update-scene-controls!)
    (when trace-state
      (define now (current-inexact-milliseconds))
      (if (title-scene?) (trace-title-span! 'scene-change now now)
          (trace-gui-span! trace-state 'scene-change now now (list scene #f #f #f #f))))
    (refresh-labels!)
    (request-frame!)
    (when (attract-active?) (record-attract! 'attract-scene)))

  (define (trace-highscore! event detail [id #f])
    (when trace-state
      (define entry (and score-session (highscore-session-entry score-session)))
      (trace-input! event (list (or id (and entry (initials-entry-id entry))) detail)
                    #:slot (and entry (initials-entry-slot entry))
                    #:device (and score-source (not (eq? score-source 'keyboard)) solo-pad))))

  (define (receive-score-update! update)
    (when (and (not closed?) (>= (highscore-update-serial update) score-serial))
      (define error (highscore-update-error update))
      (when (and error (not (equal? error score-error))) (eprintf "IK+ Top 50: ~a\n" error))
      (set! score-error error)
      (set! score-table (highscore-update-table update))
      (trace-highscore! 'highscore-store (or error (highscore-update-rank update))
                        (highscore-update-id update))
      (when (and (highscore-scene?) (scene-open?))
        (unless score-session (initialize-highscore-session!))
        (when score-session
          (define entry (highscore-session-entry score-session))
          (highscore-refresh-table! score-session score-table)
          (when (and entry (eq? (initials-entry-outcome entry) 'qualified)
                     (equal? (initials-entry-id entry) (highscore-update-id update)))
            (set! score-displaced? (not (or error (highscore-update-rank update))))))
        (refresh-labels!)
        (request-frame!)))
    (when (highscore-update-closing? update) (close-window-now!)))

  (define (ensure-score-store!)
    (unless score-store
      (with-handlers ([exn:fail? (lambda (e)
                                  (set! score-error (exn-message e))
                                  (eprintf "IK+ Top 50: ~a\n" score-error))])
        (set! score-assets (load-highscore-bank))
        (set! score-store
              (start-score-store score-file (make-default-highscore-table score-assets)
                                 (lambda (update)
                                   (parameterize ([current-eventspace eventspace])
                                     (queue-callback
                                      (lambda () (receive-score-update! update)) #f)))))))
    score-store)

  (define (initialize-highscore-session!)
    (or (not score-table)
        (with-handlers ([exn:fail? (lambda (e)
                                    (if (eq? score-origin 'attract)
                                        (fail-attract! 'scores e)
                                        (begin
                                          (set! score-error (exn-message e))
                                          (eprintf "IK+ Top 50: ~a\n" score-error)))
                                    #f)])
          (ensure-fight-art!)
          (define next
            (case score-origin
              [(attract) (and score-handoff (make-attract-browser attract score-handoff score-table))]
              [(campaign)
               (make-highscore-entry score-table (campaign-match-over-presentation score-handoff)
                                     (make-score-id) (campaign-match-over-slot score-handoff)
                                     (campaign-match-over-total score-handoff))]
              [else
               (make-highscore-browser score-table
                (make-fight-session fight-bank #:humans '(0 0 0) #:speed fight-speed-choice
                                    #:seed fight-seed #:effects? #f))]))
          (cond [next
                 (set! score-session next)
                 (set! score-handoff #f)
                 (reset-clock!)
                 (reset-pause-hud!)
                 (define entry (highscore-session-entry next))
                 (when entry
                   (trace-highscore! 'highscore-qualification
                                     (list (initials-entry-outcome entry) (initials-entry-score entry))))
                 #t]
                [else #f]))))

  (define (enter-highscores! [source 'keyboard] #:origin [origin 'manual] #:handoff [handoff #f])
    (when (scene-open?)
      (unless (eq? origin 'attract) (cancel-attract! 'manual-scores))
      (close-title-presentation!)
      (set! score-origin origin)
      (set! score-source
            (cond [(eq? origin 'attract) #f]
                  [(pad-sample source)
                   => (lambda (sample) (select-solo-pad! sample) 'pad)]
                  [else source]))
      (set! score-session #f)
      (set! score-handoff handoff)
      (set! score-displaced? #f)
      (discard-campaign!)
      (effects-reset! effects)
      (when (eq? origin 'manual) (reset-scenery!))
      (cond [(ensure-score-store!)
             (when (and score-error (not (eq? origin 'attract)))
               (highscore-store-retry! score-store score-serial))
             (when (or (initialize-highscore-session!) (not (eq? origin 'attract)))
               (finish-scene-change! 'highscores #:automatic? (not (eq? origin 'manual))))]
            [(eq? origin 'attract) (fail-attract! 'scores score-error)]
            [else (finish-scene-change! 'highscores)])))

  (define (submit-highscore! attempt)
    (set! score-serial (add1 score-serial))
    (set! score-table (apply-highscore-attempt score-table attempt))
    (highscore-refresh-table! score-session score-table)
    (trace-highscore! 'highscore-submit (score-attempt-score attempt))
    (highscore-store-submit! score-store score-serial attempt)
    (reset-clock!))

  (define (finalize-highscore!)
    (define attempt (highscore-finalize! score-session))
    (when attempt (submit-highscore! attempt)))

  (define (leave-highscores!)
    (when (highscore-scene?)
      (finalize-highscore!)
      (trace-highscore! 'highscore-exit (and score-session (highscore-session-phase score-session)))
      (set! score-session #f)
      (when fight-renderer (fight-renderer-close! fight-renderer)))
    (set! score-handoff #f)
    (set! score-origin 'manual))

  (define (browse-direction controls)
    (cond [(controls-up? controls) 'up] [(controls-down? controls) 'down] [else #f]))

  (define (attract-browse-direction)
    (and (player-input-focused? input)
         (or (browse-direction (player-input-controls input 'keyboard))
             (for/or ([sample (in-list (controller-samples pad))])
               (browse-direction (player-input-controls input (controller-sample-id sample)))))))

  (define (highscore-single-step!)
    (when score-session
      (define old-phase (highscore-session-phase score-session))
      (define old-row (highscore-session-displayed-row score-session))
      (define entry (highscore-session-entry score-session))
      (define accepted (and entry (initials-entry-accepted entry)))
      (define outcome
        (cond [(eq? score-origin 'attract)
               (attract-browser-step! attract score-session (attract-browse-direction)
                                     #:scenery-step! scenery-service-step!)]
              [else
               (define controls
                 (case score-source
                   [(keyboard) (player-input-controls input 'keyboard)]
                   [(pad) (player-input-controls input solo-pad)]
                   [else (player-input-controls input 'keyboard solo-pad)]))
               (highscore-step! score-session (controls-fight-code controls) #:scroll (browse-direction controls)
                                #:scenery-step! scenery-service-step!
                                #:armed? (and (player-input-focused? input)
                                              (or (not (eq? score-source 'pad))
                                                  (player-input-pad-ready? input solo-pad))))]))
      (when (and trace-state (not (eq? old-phase (highscore-session-phase score-session))))
        (trace-highscore! 'highscore-phase (highscore-session-phase score-session)))
      (when (and trace-state entry (not (eq? accepted (initials-entry-accepted entry))))
        (trace-highscore! 'highscore-initials (bytes->list (initials-entry-accepted entry))))
      (when (and trace-state (highscore-browsing? score-session)
                 (not (= old-row (highscore-session-displayed-row score-session))))
        (trace-highscore! 'highscore-row (highscore-session-displayed-row score-session)))
      (cond [(eq? outcome 'begin-title)
             (record-attract! 'attract-complete 'scores)
             (enter-title! #:automatic? #t)]
            [(eq? outcome 'title) (enter-title!)]
            [(score-attempt? outcome) (submit-highscore! outcome)])))

  (define (close-title-presentation!)
    (set! title-start-ms #f)
    (when title-renderer (title-renderer-close! title-renderer))
    (when raster-title
      (skia-close! raster-title)
      (set! raster-title #f)))

  (define (suspend-attract! failed-phase detail)
    (set! attract-error (if (exn? detail) (exn-message detail) detail))
    (eprintf "IK+ idle loop (~a): ~a\n" failed-phase attract-error)
    (record-attract! 'attract-error failed-phase)
    (cancel-attract! 'error))

  (define (prepare-attract-assets!)
    (with-handlers ([exn:fail? (lambda (e) (suspend-attract! 'assets e) #f)])
      (ensure-fight-art!)
      (cond [(ensure-score-store!) #t]
            [else (suspend-attract! 'assets score-error) #f])))

  (define (fail-attract! failed-phase detail)
    (suspend-attract! failed-phase detail)
    (enter-title! #:automatic? #t))

  (define (enter-demo!)
    (with-handlers ([exn:fail? (lambda (e) (fail-attract! 'demo e))])
      (define next (make-attract-fight attract fight-bank fight-speed-choice sounds?))
      (when title (set-fight-state-master! next (title-state-master title)))
      (close-title-presentation!)
      (effects-reset! effects)
      (set! fight next)
      (set! fight-error #f)
      (install-bonus-session! #f)
      (finish-scene-change! 'fight #:automatic? #t)))

  (define (enter-bonus! #:fallback? [fallback? #f])
    (when (and (or (title-scene?) fallback?) (scene-open?))
      (cancel-attract! 'ball-practice)
      (leave-highscores!)
      (discard-campaign!)
      (set! match-sources #f)
      (set! recovery-slot #f)
      (set! setup #f)
      (close-title-presentation!)
      (effects-reset! effects)
      (reset-bonus-session!)
      (finish-scene-change! 'bonus)))

  (define (enter-bomb!)
    (when (and (title-scene?) (scene-open?) (prepare-fight-model! 1))
      (cancel-attract! 'bomb-practice)
      (set! setup #f)
      (close-title-presentation!)
      (effects-reset! effects)
      (discard-campaign!)
      (set! bomb-practice
            (make-bomb-session bomb-bank fight-bank #:seed bomb-seed
                               #:difficulty bomb-difficulty #:sound? sounds?))
      (set! bomb-current bomb-practice)
      (reset-scenery!)
      (finish-scene-change! 'bomb)))

  (define (enter-fight! [sources #f])
    (when (and (scene-open?) (or (title-scene?) (attract-playback?)))
      (cancel-attract! 'campaign)
      (leave-highscores!)
      (discard-campaign!)
      (set! match-sources sources)
      (set! recovery-slot #f)
      (set! setup #f)
      (close-title-presentation!)
      (effects-reset! effects)
      (prepare-fight-model!)
      (install-bonus-session! #f)
      (finish-scene-change! 'fight)))

  (define (choose-player-count! action)
    (set! player-count (next-player-count player-count action))
    (request-frame!))

  (define (start-selected-game! source)
    (when (and (scene-open?) (not setup) (or (title-scene?) (attract-playback?)))
      (when (attract-active?) (record-attract! 'attract-start source))
      (cond [(= player-count 1)
             (define sample (pad-sample source))
             (when sample (select-solo-pad! sample))
             (enter-fight!)]
            [else
             (define next (make-player-setup player-count source))
             (if (title-scene?)
                 (begin
                   (cancel-attract! 'player-setup)
                   (replace-setup! next)
                   (when paused? (change-pause! #f))
                   (consume-scene-input! 'player-setup)
                   (reset-clock!))
                 (enter-title! #:setup next #:reason 'player-setup))])))

  (define (replace-setup! next)
    (unless (equal? setup next)
      (set! setup next)
      (trace-input! 'player-assignments 'setup)
      (refresh-labels!)
      (request-frame!)))

  (define (setup-action! source action [can-start? #t])
    (define-values (next start?) (player-setup-act setup source action))
    (replace-setup! next)
    (and start? can-start? (begin (enter-fight! (player-setup-sources setup)) #t)))

  (define (service-title-controllers! edges lost)
    (cond
      [setup
       (replace-setup! (struct-copy player-setup setup
                                    [sources (remove-player-sources (player-setup-sources setup) lost)]))
       (define ready-before? (player-setup-ready? setup))
       (for/or ([edge (in-list edges)]
                #:do [(define action (controller-setup-action (source-edge-observation edge)))]
                #:when action)
         (setup-action! (source-edge-id edge) action ready-before?))]
      [else
       (for/or ([edge (in-list edges)]
                #:do [(define action (controller-title-action (source-edge-observation edge)))]
                #:when action)
         (define id (source-edge-id edge))
         (trace-input! 'controller-action action #:device id)
         (case action
           [(play) (start-selected-game! id)]
           [(highscores) (enter-highscores! id)]
           [else (choose-player-count! action)])
         #t)]))

  (define (enter-title! #:automatic? [automatic? #f] #:setup [next-setup #f]
                        #:reason [reason 'return-title] #:fresh? [fresh? #f])
    (when (scene-open?)
      (define inherited-master
        (if fresh? 0
            (cond [score-session (highscore-session-master score-session)]
                  [campaign (campaign-master campaign)]
                  [fight (fight-state-master fight)]
                  [title (title-state-master title)]
                  [else 0])))
      (cond
        [(prepare-title-model!)
         (unless automatic? (cancel-attract! reason))
         (leave-highscores!)
         (cancel-periscope-capture!)
         (cancel-ambient-capture!)
         (effects-reset! effects)
         (discard-campaign!)
         (set! fight-error #f)
         (set! match-sources #f)
         (set! recovery-slot #f)
         (set! setup next-setup)
         (install-bonus-session! #f)
         (set! bomb-current #f)
         (when fight-renderer (fight-renderer-close! fight-renderer))
         (when bomb-renderer (bomb-renderer-close! bomb-renderer))
         (scenery-cancel-event! scenery-state)
         (title-reset! title #:master inherited-master)
         (when (and (not automatic?) (not setup) (not attract-error) (prepare-attract-assets!))
           (attract-activate! attract))
         (finish-scene-change! 'title #:automatic? automatic?)]
        [else (enter-bonus! #:fallback? #t)])))

  (define (discard-campaign!)
    (when campaign (campaign-abort! campaign))
    (set! campaign #f)
    (set! fight #f))

  (define (trace-restart!)
    (start-event-trace-session!)
    (trace-input! 'input-boundary 'restart)
    (when trace-state
      (if campaign
          (trace-campaign-event! 'game-restart (append (campaign-diagnostics campaign) '(#f)))
          (let ([now (current-inexact-milliseconds)])
            (trace-gui-span! trace-state 'game-restart now now (list scene #f #f #f #f))))))

  (define (restart-bonus!)
    (unless restart-until-ms
      (cancel-periscope-capture!)
      (cancel-ambient-capture!)
      ;; Queue upcoming music across the explicit full collection.
      (define reserve-end (effects-reset! effects #:before-gc? #t))
      (reset-bonus-session!)
      (reset-pause!)
      (collect-garbage)
      (reset-scene-timing!)
      ;; Resume play only once the temporary reserve reaches normal depth.
      (set! restart-until-ms (and reserve-end (- reserve-end 30)))
      (set! restart-trace-pending?
            (and restart-until-ms (> restart-until-ms (current-inexact-monotonic-milliseconds))))
      (unless restart-trace-pending?
        (set! restart-until-ms #f)
        (reset-clock!)
        (trace-restart!))
      (refresh-labels!)
      (request-frame!)))

  (define (restart-fight!)
    ;; The bank and renderer are reused. Restart does not force a full GC.
    (effects-reset! effects)
    (prepare-fight-model!)
    (install-bonus-session! #f)
    (set! bomb-current #f)
    (reset-scenery!)
    (finish-scene-change! 'fight)
    (trace-restart!))

  (define (restart!)
    (consume-scene-input! 'restart)
    (cond
      [(not (scene-open?)) (void)]
      [(or (title-scene?) (attract-playback?))
       (unless setup
         (attract-reset! attract)
         (set! attract-error #f))
       (enter-title! #:setup setup #:fresh? #t)
       (start-event-trace-session!)
       (trace-input! 'input-boundary 'restart)
       (record-attract! 'attract-restart)
       (when (and trace-state (title-scene?))
         (define now (current-inexact-milliseconds))
         (trace-title-span! 'title-restart now now))]
      [(highscore-scene?) (leave-highscores!) (restart-fight!)]
      [(or campaign (fight-scene?)) (restart-fight!)]
      [(bomb-scene?)
       (effects-reset! effects)
       (set! fight-error #f)
       (set! bomb-practice
             (make-bomb-session bomb-bank fight-bank #:seed bomb-seed
                                #:difficulty bomb-difficulty #:sound? sounds?))
       (set! bomb-current bomb-practice)
       (when bomb-renderer (bomb-renderer-close! bomb-renderer))
       (reset-scenery!)
       (reset-pause!)
       (reset-clock!)
       (trace-restart!)
       (refresh-labels!)
       (request-frame!)]
      [else (restart-bonus!)]))

  (define (deflect-selected!)
    ;; Deliberately an injected debug action, NOT a simulated shield collision.
    (when (and (practice-bonus?) (vector-ref (world-balls simulation) selected-slot))
      (world-deflect! simulation selected-slot)
      (refresh-labels!)
      (request-frame!)))

  (define (toggle-collisions!)
    (when (practice-bonus?)
      (set! collisions? (not collisions?))
      (refresh-labels!)
      (request-frame!)))

  (define (toggle-player-hit!)
    (when (practice-bonus?)
      (set! player-hit? (not player-hit?))
      (refresh-labels!)
      (request-frame!)))

  (define (toggle-sounds!)
    (unless (or closed? failed?)
      (set! sounds? (not sounds?))
      (cond [campaign (campaign-set-sound! campaign sounds?)]
            [(demo-scene?) (fight-set-sound! fight sounds?)]
            [(practice-bomb?) (sound-set-enabled! (bomb-session-sound bomb-practice) sounds?)]
            [(practice-bonus?) (sound-set-enabled! (bonus-session-sound session) sounds?)])
      (effects-reset! effects)
      (effects-set-gain! effects (if sounds? audio-gain 0))
      (when (and sounds? (not (capture-active?))) (effects-start! effects))
      (refresh-labels!)))

  (define (toggle-music!)
    (set! music? (not music?))
    (effects-configure-music! effects music? music-gain)
    (when (and music? sounds? (not (capture-active?))) (effects-start! effects))
    (refresh-labels!))

  (define (sync-audio-pause!)
    (define wanted (or paused? (capture-active?)))
    (unless (eq? wanted audio-paused?)
      (set! audio-paused? wanted)
      (effects-pause! effects wanted)))

  (define (set-trails! enabled?)
    (set! trails? enabled?)
    (when trails-control (send trails-control set-value trails?))
    (request-frame!))

  (define (set-selection-box! enabled?)
    (set! selection-box? enabled?)
    (when selection-box-control
      (send selection-box-control set-value selection-box?))
    (request-frame!))

  (define (toggle-trails!) (set-trails! (not trails?)))
  (define (toggle-selection-box!) (set-selection-box! (not selection-box?)))

  (define (active-fps-visible?)
    (cond [(title-scene?) title-fps-visible?]
          [(or campaign (fight-scene?) (bomb-scene?) (highscore-scene?)) fight-fps-visible?]
          [else fps-visible?]))

  (define (set-fps-visible! enabled?)
    (cond
      [(title-scene?) (set! title-fps-visible? enabled?)]
      [(or campaign (fight-scene?) (bomb-scene?) (highscore-scene?)) (set! fight-fps-visible? enabled?)]
      [else (set! fps-visible? enabled?)])
    (when fps-control (send fps-control set-value enabled?))
    (request-frame!))

  (define (toggle-fps-visible!)
    (set-fps-visible! (not (active-fps-visible?))))

  (define (set-background-animations! enabled?)
    (set! background-animations? enabled?)
    (when background-animation-control
      (send background-animation-control set-value background-animations?))
    (refresh-labels!)
    (request-frame!))

  (define (set-periscope-capture-status! message)
    (set! periscope-capture-status message)
    (refresh-labels!))

  (define (stop-periscope-export!)
    (when periscope-export-timer
      (send periscope-export-timer stop)
      (set! periscope-export-timer #f))
    (when periscope-export-surface
      (skia-close! periscope-export-surface)
      (set! periscope-export-surface #f)))

  (define (cancel-periscope-capture!)
    (define busy? (or periscope-recording periscope-export-timer))
    (define exporting? (or periscope-export-timer periscope-export-surface))
    (stop-periscope-export!)
    (set! periscope-showcase-state #f)
    (set! periscope-recording #f)
    (set! periscope-recorded-count 0)
    (set! periscope-export-index 0)
    (when periscope-button (send periscope-button enable #t))
    (when ambient-button (send ambient-button enable #t))
    (when bird-button (send bird-button enable #t))
    (when pacman-button (send pacman-button enable #t))
    (when exporting?
      (reset-clock!)
      (when (and ticker (not closed?)) (send ticker start 16)))
    (when busy?
      ;; Preserve any already written frames: never remove partial captures.
      (set-periscope-capture-status! "Periscope capture: canceled")))

  (define (next-periscope-output-directory)
    (make-directory* periscope-capture-root)
    (let loop ([serial 1])
      (define directory
        (build-path periscope-capture-root
                    (format "periscopes-~a"
                            (~r serial #:min-width 3 #:pad-string "0"))))
      (if (or (directory-exists? directory) (file-exists? directory))
          (loop (add1 serial))
          directory)))

  (define (write-periscope-csv! directory)
    (call-with-output-file (build-path directory "frames.csv")
      (lambda (out)
        (displayln "frame,tick,location,script,draw_x,draw_y,pose,wake" out)
        (for ([i (in-range periscope-capture-length)])
          (define frame (vector-ref periscope-recording i))
          (define poses
            (for/hash ([p (in-list (captured-periscope-frame-views frame))])
              (values (periscope-view-location-index p) p)))
          (for ([location (in-range 8)])
            (define p (hash-ref poses location #f))
            (fprintf out "~a,~a,~a,~a,~a,~a,~a,~a\n"
                     (add1 i) (add1 i) location location
                     (if p (- (periscope-view-x p) 32) "")
                     (if p (periscope-view-y p) "")
                     (cond [(not p) "END"]
                           [(= (periscope-view-frame p) #xfe) "FE"]
                           [else (periscope-view-frame p)])
                     (if p (periscope-view-wake p) "")))))
      #:exists 'error))

  (define (draw-captured-periscope-frame! frame)
    ;; Replay the exact same pre-masked Skia atlas rectangles and recorded
    ;; shoreline/sun variants, onto the 320x200 CPU surface. There is NO
    ;; GPU readback, video timing dependency, or re-simulation of the scripts.
    ;; Hide the fighter and projectiles to expose all eight water positions.
    (define canvas (surface-canvas periscope-export-surface))
    (canvas-clear! canvas "#111822")
    (draw-image-rect canvas (art-set-background cpu-art)
                     0 0 scene-width scene-height #:sampling 'nearest)
    (draw-water-effects canvas cpu-art frame)
    (draw-periscope-views canvas (art-set-effects cpu-art)
                          (captured-periscope-frame-views frame))
    (draw-periscope-location-numbers
     canvas (art-set-font cpu-art)
     (captured-periscope-frame-views frame)))

  (define (finish-periscope-export! [failure #f])
    (define destination periscope-export-directory)
    (stop-periscope-export!)
    (set! periscope-showcase-state #f)
    (set! periscope-recording #f)
    (when periscope-button (send periscope-button enable #t))
    (when ambient-button (send ambient-button enable #t))
    (when bird-button (send bird-button enable #t))
    (when pacman-button (send pacman-button enable #t))
    (unless auto-periscope-capture?
      (reset-clock!)
      (when (and ticker (not closed?)) (send ticker start 16)))
    (if failure
        (begin
          (set-periscope-capture-status! "Capture export FAILED; see terminal")
          (eprintf "IK+ periscope capture incomplete in ~a: ~a\n"
                   destination (exn-message failure)))
        (begin
          (set-periscope-capture-status! "Saved 512 PNGs, frames.csv and view.html")
          (eprintf "IK+ periscope capture ready: ~a\n" destination)))
    (if auto-periscope-capture?
        (begin
          (close-window!)
          (exit (if failure 1 0)))
        (request-frame!)))

  (define (export-periscope-batch!)
    (with-handlers ([exn:fail? (lambda (error)
                                 (finish-periscope-export! error))])
      (for ([_ (in-range periscope-export-batch)]
            #:break (= periscope-export-index periscope-capture-length))
        (define frame
          (vector-ref periscope-recording periscope-export-index))
        (define file
          (build-path periscope-export-directory
                      (format "frame-~a.png"
                              (~r (add1 periscope-export-index)
                                  #:min-width 4 #:pad-string "0"))))
        (draw-captured-periscope-frame! frame)
        (unless (send (surface->bitmap periscope-export-surface)
                      save-file file 'png)
          (error 'periscope-capture "could not write ~a" file))
        (set! periscope-export-index (add1 periscope-export-index)))
      (when (or (= periscope-export-index periscope-capture-length)
                (zero? (modulo periscope-export-index 16)))
        (set-periscope-capture-status!
         (format "Exporting PNGs: ~a / ~a"
                 periscope-export-index periscope-capture-length)))
      (when (= periscope-export-index periscope-capture-length)
        (finish-periscope-export!))))

  (define (begin-periscope-export!)
    ;; Freeze the 50 Hz timer during deferred PNG encoding, then restore it.
    ;; GUI export works in four-frame batches to keep the window responsive.
    (when ticker (send ticker stop))
    (with-handlers ([exn:fail? (lambda (error)
                                 (finish-periscope-export! error))])
      (make-directory periscope-export-directory)
      (write-periscope-csv! periscope-export-directory)
      (copy-file periscope-viewer-path
                 (build-path periscope-export-directory "view.html"))
      (set! periscope-export-surface
            (make-surface scene-width scene-height))
      (set-periscope-capture-status! "Exporting PNGs: 0 / 512")
      (set! periscope-export-timer
            (new timer% [notify-callback export-periscope-batch!]))
      (send periscope-export-timer start 10)))

  (define (preview-periscope!)
    (unless (or (not (practice-bonus?)) periscope-recording periscope-export-timer
                ambient-recording ambient-export-timer)
      (effects-reset! effects)
      (with-handlers ([exn:fail?
                       (lambda (error)
                         (set-periscope-capture-status!
                          "Could not start capture; see terminal")
                         (eprintf "IK+ periscope capture: ~a\n"
                                  (exn-message error))
                         (when auto-periscope-capture?
                           (close-window!)
                           (exit 1)))])
        (set! periscope-export-directory (next-periscope-output-directory))
        (set! periscope-recording (make-vector periscope-capture-length #f))
        (set! periscope-recorded-count 0)
        (set! periscope-export-index 0)
        (set! periscope-showcase-state (make-periscope-showcase))
        (set! scenery? #t)
        (set-background-animations! #t)
        (when paused? (toggle-pause!))
        (when periscope-button (send periscope-button enable #f))
        (when ambient-button (send ambient-button enable #f))
        (when bird-button (send bird-button enable #f))
        (when pacman-button (send pacman-button enable #f))
        (set-periscope-capture-status! "Recording: 0 / 512 (50 Hz)")
        (eprintf "IK+ periscope capture started: 512 ticks (10.24 s) -> ~a\n"
                 periscope-export-directory)
        (request-frame!))))

  (define (set-ambient-capture-status! message)
    (set! ambient-capture-status message)
    (refresh-labels!))

  (define (stop-ambient-export!)
    (when ambient-export-timer
      (send ambient-export-timer stop)
      (set! ambient-export-timer #f))
    (when ambient-export-surface
      (skia-close! ambient-export-surface)
      (set! ambient-export-surface #f)))

  (define (cancel-ambient-capture!)
    (define busy? (or ambient-recording ambient-export-timer))
    (define exporting? (or ambient-export-timer ambient-export-surface))
    (stop-ambient-export!)
    (set! ambient-showcase-state #f)
    (set! ambient-recording #f)
    (set! ambient-recorded-count 0)
    (set! ambient-export-index 0)
    (when ambient-button (send ambient-button enable #t))
    (when bird-button (send bird-button enable #t))
    (when pacman-button (send pacman-button enable #t))
    (when leaf-button (send leaf-button enable #t))
    (when periscope-button (send periscope-button enable #t))
    (set! leaf-panel-backgrounds #f)
    (when exporting?
      (reset-clock!)
      (when (and ticker (not closed?)) (send ticker start 16)))
    (when busy?
      ;; A canceled export never overwrites or deletes its partial files.
      (set-ambient-capture-status! "Ambient capture: canceled")))

  (define (next-ambient-output-directory)
    (define birds? (eq? (car ambient-panel-order) 'bird-0))
    (define pacman? (eq? (car ambient-panel-order) 'pacman-0))
    (define leaf? (eq? (car ambient-panel-order) 'leaf-0))
    (define root (cond [birds? bird-capture-root]
                       [pacman? pacman-capture-root]
                       [leaf? leaf-capture-root]
                       [else ambient-capture-root]))
    (make-directory* root)
    (let loop ([serial 1])
      (define directory
        (build-path root
                    (format "~a-~a"
                            (cond [birds? "birds"]
                                  [pacman? "pacman"]
                                  [leaf? "leaf-eater"]
                                  [else "ambient"])
                            (~r serial #:min-width 3 #:pad-string "0"))))
      (if (or (directory-exists? directory) (file-exists? directory))
          (loop (add1 serial))
          directory)))

  (define (write-ambient-csv! directory)
    (call-with-output-file (build-path directory "frames.csv")
      (lambda (out)
        (displayln
         "frame,tick,panel,location,kind,direction,draw_x,draw_y,pose,cycle,thread_x,thread_start_y,thread_end_y_exclusive"
         out)
        (for ([tick (in-range ambient-capture-target)])
          (define frame (vector-ref ambient-recording tick))
          (for ([panel (in-list ambient-panel-order)]
                [views (in-list (captured-ambient-frame-panels frame))])
            (define locations
              (cond [(memq panel '(fish-left fish-right)) 16]
                    [(memq panel pacman-ambient-panels) 4]
                    [(memq panel leaf-ambient-panels) 1]
                    [else 8]))
            (define poses
              (for/hash ([view (in-list views)])
                (values (ambient-view-location view) view)))
            (for ([location (in-list
                             (if (memq panel leaf-ambient-panels)
                                 (list (list-ref leaf-ambient-sites
                                                 (index-of leaf-ambient-panels panel)))
                                 (range locations)))])
              (define view (hash-ref poses location #f))
              (define silk (and view (ambient-spider-thread view)))
              (fprintf out "~a,~a,~a,~a,~a,~a,~a,~a,~a,~a,~a,~a,~a\n"
                       (add1 tick) (add1 tick) panel location
                       (if view (ambient-view-kind view) "END")
                       (if view (ambient-view-direction view) "")
                       (if view (ambient-view-x view) "")
                       (if view (ambient-view-y view) "")
                       (if view (ambient-view-frame view) "END")
                       (if view (ambient-view-cycle view) "")
                       (if silk (first silk) "")
                       (if silk (second silk) "")
                       (if silk (third silk) ""))))))
      #:exists 'error))

  (define (draw-captured-ambient-frame! frame)
    ;; Four independent 320x200 panels for fish/spiders/crawlers, bird
    ;; silhouettes, or the four retail Pac-Man travel phases.
    (define canvas (surface-canvas ambient-export-surface))
    (canvas-clear! canvas "#111822")
    (for ([panel (in-list ambient-panel-order)]
          [views (in-list (captured-ambient-frame-panels frame))]
          [i (in-naturals)])
      (with-canvas-state canvas
        (canvas-translate! canvas (* scene-width (remainder i 2))
                           (* scene-height (quotient i 2)))
        (canvas-clip-rect! canvas 0 0 scene-width scene-height)
        (draw-image-rect canvas (art-set-background cpu-art)
                         0 0 scene-width scene-height #:sampling 'nearest)
        (draw-water-effects canvas cpu-art frame)
        (when (captured-ambient-frame-leaf-parts frame)
          (draw-leaf-parts canvas (art-set-effects cpu-art)
                           (list-ref (captured-ambient-frame-leaf-parts frame) i)))
        (draw-ambient-views canvas cpu-art views)
        (draw-ambient-location-numbers canvas (art-set-font cpu-art) views)
        (draw-retail-text canvas (art-set-font cpu-art)
                          (case panel
                            [(fish-left) "FISH LEFT"]
                            [(fish-right) "FISH RIGHT"]
                            [(spider) "SPIDERS"]
                            [(crawler) "CRAWLERS"]
                            [(bird-0) "BIRD VARIANT 0"]
                            [(bird-1) "BIRD VARIANT 1"]
                            [(bird-2) "BIRD VARIANT 2"]
                            [(bird-3) "BIRD VARIANT 3"]
                            [(pacman-0) "PAC PATH 0"]
                            [(pacman-1) "PAC PATH 1"]
                            [(pacman-2) "PAC PATH 2"]
                            [(pacman-3) "PAC PATH 3"]
                            [(leaf-0) "LEAF EATER SITE 3"]
                            [(leaf-1) "LEAF EATER SITE 6"]
                            [(leaf-2) "CONTROL SITE 4"]
                            [(leaf-3) "CONTROL SITE 7"])
                          4 2))))

  (define (finish-ambient-export! [failure #f])
    (define destination ambient-export-directory)
    (stop-ambient-export!)
    (set! ambient-showcase-state #f)
    (set! ambient-recording #f)
    (when ambient-button (send ambient-button enable #t))
    (when bird-button (send bird-button enable #t))
    (when pacman-button (send pacman-button enable #t))
    (when leaf-button (send leaf-button enable #t))
    (when periscope-button (send periscope-button enable #t))
    (set! leaf-panel-backgrounds #f)
    (unless auto-ambient-capture?
      (reset-clock!)
      (when (and ticker (not closed?)) (send ticker start 16)))
    (if failure
        (begin
          (set-ambient-capture-status! "Ambient export FAILED; see terminal")
          (eprintf "IK+ ambient capture incomplete in ~a: ~a\n"
                   destination (exn-message failure)))
        (begin
          (set-ambient-capture-status!
           (format "Saved ~a four-panel PNGs, frames.csv and view.html"
                   ambient-capture-target))
          (eprintf "IK+ ambient capture ready: ~a\n" destination)))
    (if auto-ambient-capture?
        (begin (close-window!) (exit (if failure 1 0)))
        (request-frame!)))

  (define (export-ambient-batch!)
    (with-handlers ([exn:fail? (lambda (error)
                                 (finish-ambient-export! error))])
      (for ([_ (in-range ambient-export-batch)]
            #:break (= ambient-export-index ambient-capture-target))
        (define frame (vector-ref ambient-recording ambient-export-index))
        (define file
          (build-path ambient-export-directory
                      (format "frame-~a.png"
                              (~r (add1 ambient-export-index)
                                  #:min-width 4 #:pad-string "0"))))
        (draw-captured-ambient-frame! frame)
        (unless (send (surface->bitmap ambient-export-surface)
                      save-file file 'png)
          (error 'ambient-capture "could not write ~a" file))
        (set! ambient-export-index (add1 ambient-export-index)))
      (when (or (= ambient-export-index ambient-capture-target)
                (zero? (modulo ambient-export-index 16)))
        (set-ambient-capture-status!
         (format "Exporting PNGs: ~a / ~a"
                 ambient-export-index ambient-capture-target)))
      (when (= ambient-export-index ambient-capture-target)
        (finish-ambient-export!))))

  (define (begin-ambient-export!)
    (when ticker (send ticker stop))
    (with-handlers ([exn:fail? (lambda (error)
                                 (finish-ambient-export! error))])
      (make-directory ambient-export-directory)
      (write-ambient-csv! ambient-export-directory)
      (copy-file (case (car ambient-panel-order)
                   [(bird-0) bird-viewer-path]
                   [(pacman-0) pacman-viewer-path]
                   [(leaf-0) leaf-viewer-path]
                   [else ambient-viewer-path])
                 (build-path ambient-export-directory "view.html"))
      (set! ambient-export-surface
            (make-surface (* 2 scene-width) (* 2 scene-height)))
      (set-ambient-capture-status!
       (format "Exporting PNGs: 0 / ~a" ambient-capture-target))
      (set! ambient-export-timer
            (new timer% [notify-callback export-ambient-batch!]))
      (send ambient-export-timer start 10)))

  (define (preview-ambient! [birds? #f] [pacman? #f] [leaf? #f])
    (unless (or (not (practice-bonus?)) ambient-recording ambient-export-timer
                periscope-recording periscope-export-timer)
      (effects-reset! effects)
      (with-handlers ([exn:fail?
                       (lambda (error)
                         (set-ambient-capture-status!
                          "Could not start ambient capture; see terminal")
                         (eprintf "IK+ ambient capture: ~a\n"
                                  (exn-message error))
                         (when auto-ambient-capture?
                           (close-window!)
                           (exit 1)))])
        (set! ambient-panel-order
              (cond [birds? bird-ambient-panels]
                    [pacman? pacman-ambient-panels]
                    [leaf? leaf-ambient-panels]
                    [else standard-ambient-panels]))
        (set! ambient-capture-target
              (cond [pacman? pacman-capture-length]
                    [leaf? leaf-capture-length]
                    [else ambient-capture-length]))
        (set! ambient-export-directory (next-ambient-output-directory))
        (set! ambient-recording (make-vector ambient-capture-target #f))
        (set! ambient-recorded-count 0)
        (set! ambient-export-index 0)
        (set! ambient-showcase-state
              (cond [birds? (make-bird-showcase)]
                    [pacman? (make-pacman-showcase)]
                    [leaf? (make-leaf-crawler-showcase)]
                    [else (make-ambient-showcase)]))
        (set! leaf-panel-backgrounds
              (and leaf?
                   (for/vector ([i (in-range 4)])
                     (define bg (make-background-world #:seed (+ #x1988 i)))
                     (background-force-leaf-pile! bg)
                     bg)))
        (set! scenery? #t)
        (set-background-animations! #t)
        (when paused? (toggle-pause!))
        (when ambient-button (send ambient-button enable #f))
        (when bird-button (send bird-button enable #f))
        (when pacman-button (send pacman-button enable #f))
        (when leaf-button (send leaf-button enable #f))
        (when periscope-button (send periscope-button enable #f))
        (set-ambient-capture-status!
         (format "Recording: 0 / ~a (50 Hz)" ambient-capture-target))
        (eprintf
         "IK+ ~a capture: ~a ticks (~a s) -> ~a\n"
         (cond [birds? "bird (all sites/variants)"]
               [pacman? "Pac-Man (all four travel phases)"]
               [leaf? "leaf-eating crawler (sites 3/6; controls 4/7)"]
               [else "fish/spider/crawler"])
         ambient-capture-target (/ ambient-capture-target 50.0)
         ambient-export-directory)
        (request-frame!))))

  (define (preview-worm!)
    (background-force-worm! background-state)
    (refresh-labels!)
    (request-frame!))

  (define (preview-retail-leaf-eater!)
    (background-force-leaf-pile! background-state)
    (ambient-force-crawler! ambient-state 3)
    (set-background-animations! #t)
    (refresh-labels!)
    (request-frame!))

  (define (save-event-trace!)
    (stop-trace-auto-save!)
    (when audio-trace-state
      (define active-audio-trace audio-trace-state)
      (set! audio-trace-state #f)
      (effects-trace! effects #f)
      (save-audio-trace! active-audio-trace audio-trace-path))
    (when trace-state
      (define active-trace trace-state)
      (set! trace-state #f)
      (set! trace-output-path #f)
      (with-handlers ([exn:fail?
                       (lambda (exn)
                         (eprintf "IK+ could not save GUI trace: ~a\n"
                                  (exn-message exn)))])
        (finish-gui-event-tracer! active-trace))))

  (define (close-window!)
    (unless (or closed? score-closing?)
      (christmas-reset-prefix! christmas-activation)
      (cancel-attract! 'close)
      (set! score-handoff #f)
      (finalize-highscore!)
      (cond [score-store
             (set! score-closing? #t)
             (highscore-store-close! score-store score-serial)]
            [else (close-window-now!)])))

  (define (close-window-now!)
    (unless closed?
      (set! closed? #t)
      (when ticker (send ticker stop))
      (close-controller!)
      (effects-close! effects)
      (discard-campaign!)
      (cancel-periscope-capture!)
      (cancel-ambient-capture!)
      ;; Retire GPU context children *before* closing the GPU presenter.
      (when title-renderer (title-renderer-close! title-renderer))
      (when fight-renderer (fight-renderer-close! fight-renderer))
      (when bomb-renderer (bomb-renderer-close! bomb-renderer))
      (when christmas-art (christmas-renderer-close! christmas-art))
      (when gpu-scene (skia-close! gpu-scene) (set! gpu-scene #f))
      (when gpu-art (close-art-set! gpu-art) (set! gpu-art #f))
      (when raster-title (skia-close! raster-title) (set! raster-title #f))
      (when raster-present (skia-close! raster-present) (set! raster-present #f))
      (when raster-scene (skia-close! raster-scene) (set! raster-scene #f))
      (close-art-set! cpu-art)
      (when (and gpu? view) (send view close))
      (when debug-window (send debug-window show #f))
      (when window (send window show #f))
      (save-event-trace!)))

  (define (render-error error)
    (unless failed?
      (set! failed? #t)
      (cancel-attract! 'renderer)
      (set! score-handoff #f)
      (when ticker (send ticker stop))
      (close-controller!)
      (effects-close! effects)
      (eprintf "IK+ renderer: ~a\n"
               (if (exn? error) (exn-message error) error))
      (refresh-labels!)
      (when (or auto-periscope-capture? auto-ambient-capture?)
        (close-window!)
        (exit 1))))

  (define (viewport width height [content-height scene-height])
    (define fit (min (/ width scene-width) (/ height content-height)))
    (define scale
      (if (and (= content-height title-height) (< fit 1)) fit
          (max 1 (inexact->exact (floor fit)))))
    (values scale
            (/ (- width (* scale scene-width)) 2)
            (/ (- height (* scale content-height)) 2)))

  (define (draw-periscope-views canvas effects views)
    ;; One common blit path for live GPU/raster rendering and the frame
    ;; exporter. Source atlas rows are 30 masked cells per retail location.
    (unless (null? views)
      (define (masked-rect slot height)
        (list (* 16 (modulo slot 20))
              (+ 200 (* 9 (quotient slot 20)))
              16 height))
      (draw-atlas
       canvas effects
       (for*/list ([p (in-list views)] [wake? (in-list '(#f #t))])
         (make-atlas-transform (- (periscope-view-x p) 32)
                               (+ (periscope-view-y p)
                                  (if wake? 7 0))))
       (for*/list ([p (in-list views)] [wake? (in-list '(#f #t))])
         (define base (* (periscope-view-location-index p) 30))
         (define pose (periscope-view-frame p))
         (if wake?
             (masked-rect (+ base 23 (periscope-view-wake p)) 4)
             (masked-rect (+ base (if (= pose #xfe) 22 pose))
                          (if (= pose #xfe) 1 9))))
       #:sampling 'nearest)))

  (define (draw-periscope-location-numbers canvas font views)
    ;; Only the diagnostic annotates the eight locations / script IDs.
    (for ([p (in-list views)])
      (draw-retail-text canvas font
                        (number->string (periscope-view-location-index p))
                        (- (periscope-view-x p) 32)
                        (- (periscope-view-y p) 12))))

  (define (draw-leaf-parts canvas effects parts)
    (unless (null? parts)
      (draw-atlas canvas effects
                  (for/list ([part (in-list parts)])
                    (make-atlas-transform (first part) (second part)))
                  (for/list ([part (in-list parts)])
                    (drop part 2))
                  #:sampling 'nearest)))

  (define (draw-background-effects canvas art)
    (define effects (art-set-effects art))
    (define leaf-parts
      (append
       (for/list ([leaf (in-list (background-world-flying background-state))])
         (list (- (flying-leaf-x leaf) 32)
               (inexact->exact (round (flying-leaf-y leaf)))
               128 162 16 2))
       (append*
        (for/list ([leaf (in-list (scenery-visible-grounded scenery-state))])
          (grounded-leaf-visible-parts leaf)))))
    ;; Source cell is two 16-pixel rows. Landed leaves retain the exact
    ;; missing-pixel mask left behind by the crawler's retail eraser.
    (draw-leaf-parts canvas effects leaf-parts)
    (define periscope-frame (background-periscope-frame background-state))
    (define views
      (cond [periscope-showcase-state
             (periscope-showcase-views periscope-showcase-state)]
            [periscope-frame
             (let ([destination
                    (background-periscope-position background-state)])
               (list (periscope-view
                      (background-periscope-location-index background-state)
                      (car destination) (cdr destination) periscope-frame
                      (background-periscope-wake-frame background-state))))]
            [else '()]))
    (draw-periscope-views canvas effects views)
    (when periscope-showcase-state
      (draw-periscope-location-numbers canvas (art-set-font art) views))
    (when (background-world-worm-x background-state)
      ;; A temporary pixel-sized caterpillar until its retail artwork is
      ;; positively identified. It clears leaves behind it as it moves left.
      (define wx (inexact->exact (round (background-world-worm-x background-state))))
      (define step (quotient (background-world-worm-age background-state) 5))
      (with-skia ([shade (make-paint #:color "#4A2410" #:style 'fill)]
                  [body (make-paint #:color "#CCAA66" #:style 'fill)]
                  [eye (make-paint #:color "#151515" #:style 'fill)])
        (for ([i (in-range 9)])
          (define xx (+ wx (* i 2)))
          (define yy (- 179 (if (< (modulo (+ step i) 8) 4) 2 0)))
          (draw-rect canvas xx (add1 yy) 3 3 shade)
          (draw-rect canvas xx yy 2 2 body))
        (draw-rect canvas (add1 wx) 176 1 1 eye))))

  (define (draw-ambient-views canvas art views)
    ;; Original sprite masks/colors are prebaked in the atlas. The spider's
    ;; descending silk is different: the original blitter retains one pixel
    ;; per previous top row instead of redrawing only its current 7x16 cell.
    ;; Replay those vertical pixels from the exact scanline Copper LUT.
    (define silk-pixels
      (append*
       (for/list ([view (in-list views)])
         (define thread (ambient-spider-thread view))
         (if thread
             (for/list ([y (in-range (second thread) (third thread))])
               (list (first thread) y (fourth thread)))
             '()))))
    (unless (null? silk-pixels)
      (draw-atlas canvas (art-set-foam art)
                  (for/list ([pixel (in-list silk-pixels)])
                    (make-atlas-transform (first pixel) (second pixel)))
                  (for/list ([pixel (in-list silk-pixels)])
                    (list (third pixel) (second pixel) 1 1))
                  #:sampling 'nearest))
    (unless (null? views)
      (draw-atlas canvas (art-set-ambient art)
                  (for/list ([view (in-list views)])
                    (make-atlas-transform (ambient-view-x view)
                                          (ambient-view-y view)))
                  (for/list ([view (in-list views)])
                    (ambient-source-rect view))
                  #:sampling 'nearest)))

  (define (draw-retail-ambient canvas art)
    (define views
      (if ambient-showcase-state
          (append*
           (for/list ([panel (in-list ambient-panel-order)])
             (ambient-showcase-views ambient-showcase-state panel)))
          (let ([view (ambient-current-view ambient-state)])
            (if view (list view) '()))))
    (draw-ambient-views canvas art views))

  (define (draw-ambient-location-numbers canvas font views)
    (for ([view (in-list views)])
      (draw-retail-text canvas font
                        (number->string (ambient-view-location view))
                        (+ 14 (ambient-view-x view))
                        (- (ambient-view-y view) 9))))

  (define (recorded-water-reflection frame)
    (if (captured-periscope-frame? frame)
        (captured-periscope-frame-reflection frame)
        (captured-ambient-frame-reflection frame)))

  (define (recorded-water-shore frame)
    (if (captured-periscope-frame? frame)
        (captured-periscope-frame-shore frame)
        (captured-ambient-frame-shore frame)))

  (define (draw-water-effects canvas art [recorded-frame #f]
                              #:shore? [shore? #t] #:reflection? [reflection? #t])
    (define water (art-set-water art))
    ;; $18DC2 executes first: eighteen independent 8x1 shoreline tiles.
    ;; The tile family (low/high bit mask) is already baked into the atlas.
    (when shore? (draw-atlas canvas water
                (for/list ([point (in-range 18)])
                  (define-values (x y) (water-shore-position point))
                  (make-atlas-transform x y))
                (for/list ([point (in-range 18)])
                  (list (* 8 (if recorded-frame
                                 (vector-ref
                                   (recorded-water-shore recorded-frame)
                                  point)
                                 (water-shore-frame water-state point)))
                        (+ 21 point) 8 1))
                #:sampling 'nearest))
    ;; $18CE2 is an animated reflection of the sun: 21 independently
    ;; selected 64-pixel-wide rows, not a single scrolling bitmap.
    (when reflection? (draw-atlas canvas water
                (for/list ([row (in-range 21)])
                  (make-atlas-transform water-sun-x (+ water-sun-y row)))
                (for/list ([row (in-range 21)])
                  (list (* 64 (if recorded-frame
                                  (vector-ref
                                   (recorded-water-reflection recorded-frame) row)
                                  (water-reflection-frame water-state row)))
                        row 64 1))
                #:sampling 'nearest)))

  (define (draw-foam-effects canvas art)
    ;; Retail $18F44 alters the least-significant bitplane byte at twelve
    ;; moving water addresses. A 16x200 palette-LUT texture supplies exact
    ;; raster colors for those bits while leaving the shoreline's two moving
    ;; bitplanes intact. This is a single batched GPU atlas draw, not 96
    ;; uploads or on-the-fly shader compilation.
    (define points
      (for*/list ([p (in-list (foam-current-patches foam-state))]
                  [dx (in-range 8)])
        (define x (+ (foam-patch-x p) dx))
        (define y (foam-patch-y p))
        (define bit (if (zero? (bitwise-and (foam-patch-value p)
                                            (arithmetic-shift #x80 (- dx)))) 0 1))
        (list x y (foam-pixel-index water-state x y bit))))
    (draw-atlas canvas (art-set-foam art)
                (for/list ([point (in-list points)])
                  (make-atlas-transform (first point) (second point)))
                (for/list ([point (in-list points)])
                  (list (third point) (second point) 1 1))
                #:sampling 'nearest))

  (define (draw-scene canvas art [context #f])
    ;; Every scene is rendered at the Amiga's native 320x200 resolution.
    ;; Scaling and letterboxing belong only to present-scene below.
    (define holiday (visible-christmas))
    (define font-atlas (art-set-font art))
    (define shield-images (art-set-shields art))
    (define fighter-images (art-set-fighters art))
    (define active (world-snapshot simulation))
    (define selected (vector-ref (world-balls simulation) selected-slot))
    (define show-defender?
      (or (not campaign) (not (eq? (campaign-phase campaign) 'bonus-cleanup))))
    (define fighter (and show-defender? (bonus-fighter session)))
    (define shield (and show-defender? (bonus-shield session)))
    (define fighter-x (and fighter (fighter-placement-x fighter)))
    (define fighter-y (and fighter (fighter-placement-y fighter)))
    (canvas-clear! canvas "#111822")
    (with-skia ([trail-0 (make-paint #:color "#F6DB67" #:style 'stroke #:stroke-width 0.7)]
                [trail-1 (make-paint #:color "#8FE8F8" #:style 'stroke #:stroke-width 0.7)]
                [trail-2 (make-paint #:color "#F68F92" #:style 'stroke #:stroke-width 0.7)]
                [trail-3 (make-paint #:color "#AFF7A8" #:style 'stroke #:stroke-width 0.7)]
                ;; Retail shadows set bitplane 0 rather than using alpha.  At
                ;; normal start-up, the late Copper COLOR15 is $333, the
                ;; dominant shadow colour over the colour-14 ($666) floor.
                ;; The geometry, height selection and one-bit edge filter are
                ;; exact; the RGBA backdrop cannot preserve the other indexed
                ;; transitions (notably $888 -> black).
                [shadow (make-paint #:color "#333333")]
                [outline (make-paint #:color "#FFED91"
                                     #:style 'stroke #:stroke-width 0.8)])
      (with-canvas-state canvas
        (canvas-clip-rect! canvas 0 0 scene-width scene-height)
        (when scenery?
          (draw-courtyard! canvas art context holiday #:animate? background-animations?))
        ;; $AF7E/$B00A: paint the current pose's eight one-bit floor rows,
        ;; then apply the original outward lower-edge deformation.  $C164
        ;; separately projects each live ball onto those same ground rows.
        ;; A complete Skia frame is redrawn from scratch, so unlike the Amiga
        ;; bitplane path there is no previous-shadow restoration step here.
        (when fighter
          (draw-shadow-runs
           canvas
           (fighter-floor-shadow-runs (fighter-placement-pose fighter)
                                      (fighter-placement-mirrored? fighter)
                                      fighter-x)
           shadow))
        (for ([ball (in-vector (world-balls simulation))] #:when ball)
          (draw-shadow-runs
           canvas
           (ball-floor-shadow-runs (raw-fixed-integer (ball-x ball))
                                   (raw-fixed-integer (ball-y ball)))
           shadow))
        ;; The original $C530 table chooses the man's fighter pose; $C51B
        ;; and $683 select x origin and mirrored/normal drawing respectively.
        ;; The screen-x helper includes the original blitter's -4-byte
        ;; (-32-pixel) destination correction. Keeping full 80x100 PNGs
        ;; preserves the local transparent padding in both orientations.
        (cond [campaign
               (define im (fight-renderer-image! fight-renderer (paused-frame (campaign-view campaign))
                                                 paused? context
                                                 #:hats (and holiday (christmas-renderer-hats holiday))))
               (draw-image-rect canvas im 0 0 scene-width scene-height #:sampling 'nearest)]
              [else
               (define fighter-image (hash-ref fighter-images (fighter-placement-pose fighter)))
               (if (fighter-placement-mirrored? fighter)
                   (with-canvas-state canvas
                     (canvas-translate! canvas (+ fighter-x 80) fighter-y)
                     (canvas-scale! canvas -1 1)
                     (draw-image-rect canvas fighter-image 0 0 80 100 #:sampling 'nearest))
                   (draw-image-rect canvas fighter-image fighter-x fighter-y 80 100
                                    #:sampling 'nearest))
               (when holiday
                 (draw-christmas-hat! canvas holiday (fighter-placement-pose fighter)
                                      fighter-x fighter-y (fighter-placement-mirrored? fighter) context))])
        (when trails?
          (define trail-pens (vector trail-0 trail-1 trail-2 trail-3))
          (for ([slot (in-range 4)])
            (define points (vector-ref histories slot))
            (for ([a (in-list points)] [b (in-list (if (null? points) '() (cdr points)))])
              (draw-line canvas (car a) (+ (cdr a) 5)
                         (car b) (+ (cdr b) 5) (vector-ref trail-pens slot)))))
        (unless (null? active)
          (draw-atlas canvas (if holiday (christmas-bauble-image holiday context) (art-set-atlas art))
                      (for/list ([item (in-list active)])
                        (make-atlas-transform (hash-ref item 'x) (hash-ref item 'y)))
                      (for/list ([item (in-list active)])
                        (list (* 16 (hash-ref item 'phase))
                              (* 11 (hash-ref item 'sprite)) 16 11))
                      #:sampling 'nearest))
        (when shield
          (define view (shield-placement-view shield))
          (draw-image-rect canvas (vector-ref shield-images view)
                           (shield-placement-x shield) (shield-placement-y shield)
                           (if (= view 1) 28 4) 23 #:sampling 'nearest))
        (when (and selection-box? selected)
          (draw-rect canvas (- (ball-screen-x selected) 2)
                     (- (ball-screen-y selected) 2) 20 15 outline))
        (cond [campaign
               (when fight-fps-visible?
                 (draw-retail-text canvas font-atlas
                                   (format "~a FPS" (inexact->exact (round callback-rate))) 4 18))]
              [else
               (draw-retail-text
                canvas font-atlas
                (cond [(and (world-hit? simulation) (bonus-finished? session)) "BONUS OVER - R"]
                      [(bonus-score-survival-awarded? progress) "SURVIVED +5000"]
                      [else "IK+"])
                8 4)
               (when fps-visible?
                 (draw-retail-text canvas font-atlas
                                   (format "FPS ~a" (inexact->exact (round callback-rate)))
                                   160 4))
               (draw-retail-text canvas font-atlas
                                 (format "SCORE ~a" (bonus-score-points progress))
                                 232 4)]))))

  (define (present-scene canvas snapshot width height backing-x backing-y)
    ;; A single nearest-neighbour upscale makes one game pixel a uniform
    ;; rectangle on both CPU and GPU. GPU sizes are *physical* pixels: use
    ;; logical viewport dimensions plus the supplied Retina backing scales.
    (define-values (scale ox oy) (viewport width height))
    (set! current-scale scale)
    (canvas-clear! canvas "#111822")
    (draw-image-rect canvas snapshot
                     (* ox backing-x) (* oy backing-y)
                     (* scene-width scale backing-x)
                     (* scene-height scale backing-y)
                     #:sampling 'nearest))

  (define (draw-title-scene canvas font [context #f])
    (define im
      (title-renderer-image! title-renderer title context
                             #:trace (and trace-state trace-title-span!)))
    (canvas-clear! canvas "#111822")
    (draw-image-rect canvas im 0 0 scene-width scene-height #:sampling 'nearest)
    (define (text label x y) (draw-retail-text canvas font label x y))
    (define holiday (visible-christmas))
    (define snapshot (christmas-snapshot christmas))
    (when holiday
      (draw-christmas-snow! canvas holiday (christmas-view-weather-tick snapshot) context
                           #:background? (lambda (x y) (title-renderer-empty-background? title-renderer x y))))
    (define notice (and (not setup) (christmas-view-notice snapshot)))
    (when notice
      (define width (* 8 (string-length notice)))
      (define left (quotient (- scene-width width) 2))
      (with-skia ([paint (make-paint #:color "#111822")])
        (draw-rect canvas (- left 4) 187 (+ width 8) 12 paint))
      (text notice left 189))
    (if setup
        (draw-player-setup! canvas text setup assigned-source-name (controller-state pad))
        (draw-player-selector! text player-count (controller-action-available? pad-profile-start)
                               (controller-action-available? pad-profile-select)))
    (when title-fps-visible?
      (draw-retail-text canvas font
                        (format "~a FPS" (inexact->exact (round callback-rate))) 4 4)))

  (define (paused-frame frame)
    (if paused?
        (struct-copy fight-display frame
                     [hud (struct-copy fight-hud (fight-display-hud frame)
                                       [master (if fight-pause-phase? 16 0)])])
        frame))

  (define (draw-courtyard! canvas art context holiday #:animate? [animate? #t])
    (define tick (and holiday (christmas-tick)))
    (draw-image-rect canvas (art-set-background art) 0 0 scene-width scene-height
                     #:sampling 'nearest)
    (when animate?
      (draw-water-effects canvas art #f #:reflection? #f)
      (draw-foam-effects canvas art)
      (draw-water-effects canvas art #f #:shore? #f))
    (when holiday (draw-christmas-tree! canvas holiday tick context))
    (when animate?
      (draw-background-effects canvas art)
      (draw-retail-ambient canvas art))
    (when holiday (draw-christmas-snow! canvas holiday tick context)))

  (define (draw-highscores-scene canvas art context)
    (define font (art-set-font art))
    (define holiday (visible-christmas))
    (define (center text y)
      (draw-retail-text canvas font text (quotient (- 320 (* 8 (string-length text))) 2) y))
    (with-canvas-state canvas
      (canvas-clip-rect! canvas 0 0 scene-width scene-height)
      (draw-courtyard! canvas art context holiday)
      (cond [score-session
             (define score-view (highscore-presented-view score-session))
             (define frame
               (if (and paused? (eq? score-origin 'attract))
                   (struct-copy highscore-view score-view [frame (paused-frame (highscore-view-frame score-view))])
                   score-view))
             (define im (highscore-renderer-image! fight-renderer score-assets frame paused? context
                                                   #:hats (and holiday (christmas-renderer-hats holiday))))
             (draw-image-rect canvas im 0 0 scene-width scene-height #:sampling 'nearest)
             (cond [score-error (center "SCORES FILE ERROR" 102)]
                   [score-displaced? (center "SCORE BELOW TOP 50" 102)])]
            [else (center (if score-error "SCORES UNAVAILABLE" "LOADING SCORES") 94)])
      (when fight-fps-visible?
        (draw-retail-text canvas font
                          (format "~a FPS" (inexact->exact (round callback-rate))) 4 18))))

  (define (draw-fight-scene canvas art [context #f])
    (define font (art-set-font art))
    (define holiday (visible-christmas))
    (define (center text y)
      (draw-retail-text canvas font text (quotient (- 320 (* 8 (string-length text))) 2) y))
    (with-canvas-state canvas
      (canvas-clip-rect! canvas 0 0 scene-width scene-height)
      (draw-courtyard! canvas art context holiday)
      (cond
        [fight-error
         (center "CAMPAIGN STOPPED" 86)
         (center "R RETRY   ESC TITLE" 102)]
        [else
         (define snapshot (paused-frame (fight-presented-frame fight)))
         (define hud (fight-display-hud snapshot))
         (define im (fight-renderer-image! fight-renderer snapshot paused? context
                                          #:hats (and holiday (christmas-renderer-hats holiday))))
         (draw-image-rect canvas im 0 0 scene-width scene-height #:sampling 'nearest)
         (when (eq? (fight-hud-phase hud) 'finished)
           (center (format "FINAL SCORE ~a" (bcd->integer (car (fight-hud-scores hud)))) 86)
           (center "R RESTART   ESC TITLE" 102))
         (when fight-fps-visible?
           (draw-retail-text canvas font
                             (format "~a FPS" (inexact->exact (round callback-rate))) 4 18))])))

  (define (bomb-practice-score-bcd points)
    (for/fold ([out 0] [remaining points] #:result out)
              ([digit (in-range 6)])
      (values (bitwise-ior out (arithmetic-shift (remainder remaining 10) (* digit 4)))
              (quotient remaining 10))))

  (define (draw-bomb-scene canvas art [context #f])
    (define s bomb-current)
    (define holiday (visible-christmas))
    (with-canvas-state canvas
      (canvas-clip-rect! canvas 0 0 scene-width scene-height)
      (draw-courtyard! canvas art context holiday)
      (cond
        [(or fight-error (not s))
         (draw-retail-text canvas (art-set-font art) "BOMB BONUS STOPPED" 80 86)
         (draw-retail-text canvas (art-set-font art) "R RETRY  ESC TITLE" 76 102)]
        [else
         (define hud
           (if campaign
               (fight-display-hud (fight-presented-frame fight))
               (fight-hud 'bonus (bomb-session-master s) 1 1 0
                          '(1 0 0) '(0 0 0)
                          (list (bomb-practice-score-bcd (bomb-session-points s)) 0 0)
                          '(0 0 0) '(#x888 #x888))))
         (define round-number (if campaign (campaign-round-number campaign) 1))
         (define im (bomb-renderer-image! bomb-renderer s hud round-number paused? context
                                         #:hats (and holiday (christmas-renderer-hats holiday))))
         (draw-image-rect canvas im 0 0 scene-width scene-height #:sampling 'nearest)
         (when (and (practice-bomb?) (bomb-finished? s))
           (define result (bomb-session-result s))
           (draw-retail-text canvas (art-set-font art)
                             (if (eq? (bomb-turn-summary-outcome result) 'success)
                                 "BOMB BONUS CLEAR" "BOMB BONUS OVER") 88 82)
           (draw-retail-text canvas (art-set-font art) "R RESTART  ESC TITLE" 76 98))
         (when fight-fps-visible?
           (draw-retail-text canvas (art-set-font art)
                             (format "~a FPS" (inexact->exact (round callback-rate))) 4 18))])))

  (define (present-title-gpu canvas font width height backing-x backing-y context)
    (define-values (scale ox oy) (viewport width height title-height))
    (set! current-scale scale)
    (with-canvas-state canvas
      (canvas-translate! canvas (* ox backing-x) (* oy backing-y))
      (canvas-scale! canvas (* scale backing-x) (* scale backing-y))
      (draw-title-scene canvas font context)))

  (define (present-title-raster dc width height)
    ;; Transfer the native-size scene to Racket's DC and scale there. Copying
    ;; a window-size Skia surface costs roughly scale squared on every paint.
    (unless raster-title (set! raster-title (make-surface scene-width title-height)))
    (draw-title-scene (surface-canvas raster-title) (art-set-font cpu-art))
    (present-logical-bitmap dc (surface->bitmap raster-title) width height title-height))

  (define (present-logical-bitmap dc bitmap width height content-height)
    (define-values (scale ox oy) (viewport width height content-height))
    (set! current-scale scale)
    (define transform (send dc get-transformation))
    (define smoothing (send dc get-smoothing))
    (define background (send dc get-background))
    (dynamic-wind
      void
      (lambda ()
        (send dc set-background (make-object color% 17 24 34))
        (send dc clear)
        (send dc translate ox oy)
        (send dc scale scale scale)
        (send dc set-smoothing 'unsmoothed)
        (send dc draw-bitmap bitmap 0 0))
      (lambda ()
        (send dc set-transformation transform)
        (send dc set-smoothing smoothing)
        (send dc set-background background))))

  (define (draw-live-scene canvas art [context #f])
    (cond
      [(highscore-scene?) (draw-highscores-scene canvas art context)]
      [(bomb-scene?)
       (with-handlers ([exn:fail? mark-fight-error!])
         (draw-bomb-scene canvas art context))]
      [(or (fight-scene?) campaign)
       (with-handlers ([exn:fail? mark-fight-error!])
         (if (or fight-error (fight-scene?))
             (draw-fight-scene canvas art context)
             (draw-scene canvas art context)))]
      [else (draw-scene canvas art context)])
    ;; Both renderers composite this after the cached game image, so a hotplug
    ;; can update the notice even when no model frame has changed.
    (when (and match-sources
               (or (and (bonus-scene?) (eq? (campaign-phase campaign) 'bonus-intro))
                   (and (bomb-scene?) (eq? (campaign-phase campaign) 'intro))))
      (draw-bonus-participant!
       canvas (lambda (label x y) (draw-retail-text canvas (art-set-font art) label x y))
       (campaign-participant campaign)))
    (cond
      [(and paused? recovery-slot)
       (draw-player-recovery!
        canvas (lambda (label x y) (draw-retail-text canvas (art-set-font art) label x y))
        (missing-match-slots) recovery-slot (not (source-slot match-sources 'keyboard)))]
      [(and paused? controller-disconnected?)
      (define font (art-set-font art))
      (draw-rect canvas 56 78 208 34 (make-paint #:color "#111822"))
      (draw-retail-text canvas font "CONTROLLER DISCONNECTED" 68 83)
      (define hint (if (controller-action-available? pad-profile-start)
                       "START OR P RESUME" "P RESUME"))
       (draw-retail-text canvas font hint (quotient (- scene-width (* 8 (string-length hint))) 2) 98)]))

  (define (inspect-current-frame! context)
    (when inspect-frame
      ;; Keep readback out of the regular timer and render measurements.
      ;; A probe may call read-pixels while the render callback owns the surface.
      (define read-pixels
        (cond [context (and (not (title-scene?)) (lambda () (gpu-surface->rgba-bytes gpu-scene)))]
              [else (lambda ()
                      (with-skia ([im (surface-snapshot (if (title-scene?) raster-title raster-scene))])
                        (image->rgba-bytes im)))]))
      (inspect-frame scene (christmas-snapshot christmas) sounds?
                     (and fight (fight-pause-active? fight)) read-pixels)))

  (define (paint-raster widget dc)
    (with-handlers ([exn:fail? render-error])
      (unless (or closed? failed?)
        (define-values (width height) (send widget get-client-size))
        (when (and (positive? width) (positive? height))
          (define trace-start (and trace-state (current-inexact-milliseconds)))
          (define started (current-inexact-monotonic-milliseconds))
          (cond
            [(title-scene?)
             (present-title-raster dc width height)]
            [(or (fight-scene?) (bomb-scene?) (highscore-scene?) campaign)
             (draw-live-scene (surface-canvas raster-scene) cpu-art)
             (present-logical-bitmap dc (surface->bitmap raster-scene) width height scene-height)]
            [else
             ;; Recycle the existing bonus presentation surface until resize.
             (unless (equal? raster-present-size (cons width height))
               (when raster-present (skia-close! raster-present))
               (set! raster-present (make-surface width height))
               (set! raster-present-size (cons width height)))
             (draw-live-scene (surface-canvas raster-scene) cpu-art)
             (with-skia ([snap (surface-snapshot raster-scene)])
               (present-scene (surface-canvas raster-present) snap width height 1 1))
             (send dc draw-bitmap (surface->bitmap raster-present) 0 0)])
          (record-render! started)
          (when trace-state
            (trace-gui-span! trace-state 'render-raster
                             trace-start (current-inexact-milliseconds)))
          (inspect-current-frame! #f)))))

  (define (render-gpu frame)
    ;; This callback runs with the presenter's GPU context active. Nothing
    ;; ever reads GPU pixels back to the CPU during normal gameplay.
    (unless (or closed? failed?)
      (define trace-start (and trace-state (current-inexact-milliseconds)))
      (define started (current-inexact-monotonic-milliseconds))
      (define context (gpu-frame-context frame))
      (when (and gpu-art (not (eq? context (skia-resource-gpu-context (art-set-font gpu-art)))))
        (when title-renderer (title-renderer-close! title-renderer))
        (when fight-renderer (fight-renderer-close! fight-renderer))
        (when bomb-renderer (bomb-renderer-close! bomb-renderer))
        (when christmas-art (christmas-renderer-close-gpu! christmas-art))
        (when gpu-scene (skia-close! gpu-scene) (set! gpu-scene #f))
        (close-art-set! gpu-art)
        (set! gpu-art #f))
      (unless gpu-art (set! gpu-art (upload-art-set context cpu-art)))
      (define canvas (gpu-frame-canvas frame))
      (define width (gpu-frame-logical-width frame))
      (define height (gpu-frame-logical-height frame))
      (define sx (gpu-frame-scale-x frame))
      (define sy (gpu-frame-scale-y frame))
      (cond
        [(title-scene?) (present-title-gpu canvas (art-set-font gpu-art) width height sx sy context)]
        [else
         (unless gpu-scene (set! gpu-scene (make-gpu-surface context scene-width scene-height)))
         (define logical-canvas (surface-canvas gpu-scene))
         (draw-live-scene logical-canvas gpu-art context)
         (with-skia ([snap (gpu-surface-snapshot gpu-scene)])
           (present-scene canvas snap width height sx sy))])
      (record-render! started)
      (when trace-state
        (trace-gui-span! trace-state 'render-gpu
                         trace-start (current-inexact-milliseconds)))
      (inspect-current-frame! context)))

  (define window%
    (class frame%
      (super-new)
      (define/override (on-activate active?)
        (super on-activate active?)
        (note-game-activation! active?))
      (define/augment (on-close) (close-window!))))
  (define debug-window%
    (class frame%
      (super-new)
      ;; Closing diagnostics must not close the game or its GPU context.
      ;; The F1 key in the game canvas reopens this window.
      (define/augment (on-close) (send this show #f))))
  (define (dispatch-scene-action! action [key #f])
    (case action
      [(play) (start-selected-game! 'keyboard)]
      [(bonus) (enter-bonus!)]
      [(bomb) (enter-bomb!)]
      [(highscores) (enter-highscores!)]
      [(leave-score-browser) (when (highscore-browsing? score-session) (enter-title!))]
      [(belt) (when fight (fight-report-belt! fight))]
      [(speed)
       (set! fight-speed-choice (index-of '(f6 f7 f8 f9 f10) key))
       (when fight (fight-set-speed! fight fight-speed-choice))
       (refresh-labels!)
       (request-frame!)]
      [(title) (enter-title!)]
      [(close) (close-window!)]
      [(pause) (toggle-pause!)]
      [(pause-fire) (when (and fight (fight-pause-active? fight)) (toggle-pause!))]
      [(pause-effects) (when fight (fight-toggle-pause-effects! fight))]
      [(step) (advance-one!)]
      [(next-spawn) (next-spawn!)]
      [(restart) (restart!)]
      [(trails) (toggle-trails!)]
      [(outline) (toggle-selection-box!)]
      [(fps) (toggle-fps-visible!)]
      [(scenery) (set! scenery? (not scenery?)) (request-frame!)]
      [(collisions) (toggle-collisions!)]
      [(fighter-hit) (toggle-player-hit!)]
      [(sound) (toggle-sounds!)]
      [(music) (toggle-music!)]
      [(deflect) (deflect-selected!)]
      [(save-trace) (save-event-trace!)]
      [(diagnostics)
       (when debug-window
         (define reopen? (not (send debug-window is-shown?)))
         (send debug-window show reopen?)
         (when reopen? (refresh-labels!)))]
      [(select)
       (set! selected-slot (- (char->integer key) (char->integer #\0)))
       (refresh-labels!)
       (request-frame!)]))

  (define (keyboard-action! key)
    (cond
      [(and (title-scene?) setup)
       (case key
         [(escape) (enter-title! #:reason 'player-setup-cancel)]
         [(#\return #\newline numpad-enter) (setup-action! 'keyboard 'confirm)]
         [(#\space) (setup-action! 'keyboard 'join)]
         [else
          (define action (scene-key-action scene key paused?))
          (unless (memq action '(bonus bomb highscores)) (dispatch-scene-action! action key))])]
      [(and (title-scene?) (memq key '(left right))) (choose-player-count! key)]
      [(and paused? recovery-slot (memv key '(up down #\return #\newline numpad-enter)))
       (case key
         [(up down)
          (define slots (missing-match-slots))
          (define index (index-of slots recovery-slot))
          (select-recovery-slot!
           (list-ref slots (modulo (+ index (if (eq? key 'up) -1 1)) (length slots))))]
         [else (claim-player-source! 'keyboard)])]
      [else
       (dispatch-scene-action! (scene-key-action scene key
                                                (or paused? (and fight (fight-pause-active? fight)))
                                                #:campaign? (and campaign #t)
                                                #:attract? (attract-playback?)) key)]))

  (define (logical-mouse-coordinates widget event content-height)
    (define-values (width height) (send widget get-client-size))
    (define-values (scale ox oy) (viewport width height content-height))
    (values (/ (- (send event get-x) ox) scale) (/ (- (send event get-y) oy) scale)))

  (define (input-canvas-mixin base%)
    ;; Keyboard and controller dispatch the same actions, from separate inputs.
    (class base%
      (super-new)
      (define/override (on-focus focused?)
        (unless focused?
          (christmas-reset-prefix! christmas-activation)
          (cond [(attract-active?) (player-input-consume! input)]
                [(highscore-scene?) (player-input-consume! input) (ensure-controller-paused! #f)]
                [else (player-input-clear-keys! input)])))
      (define/override (on-char event)
        (define released? (eq? (send event get-key-code) 'release))
        (define raw (if released?
                        (send event get-key-release-code)
                        (send event get-key-code)))
        (define key (if (char? raw) (char-downcase raw) raw))
        (cond
          [released? (player-input-release-key! input key)]
          [(and (not (or closed? score-closing?)) (player-input-press-key! input key))
           (cond
             [(and (attract-active?) (not (player-input-focused? input)))
              (player-input-consume! input)]
             [(and (title-scene?) (not setup) (player-input-focused? input)
                   (scene-open?) (not initial-ambient) (not (capture-active?)))
              (case (christmas-key! christmas-activation key (current-inexact-monotonic-milliseconds)
                                    #:modified? (or (send event get-control-down)
                                                    (send event get-meta-down)
                                                    (send event get-alt-down)))
                [(pass) (keyboard-action! key)]
                [(toggle) (toggle-christmas!)])]
             [else (keyboard-action! key)])]))
      (define/override (on-event event)
        (when (and (not score-closing?) (send event button-down? 'left))
          (send this focus)
          (define-values (gx gy)
            (logical-mouse-coordinates this event (if (title-scene?) title-height scene-height)))
          (cond
            [(and paused? recovery-slot)
             (define slot (recovery-seat-at (missing-match-slots) gx gy))
             (when slot (select-recovery-slot! slot))]
            [(and (title-scene?) setup)
             (define slot (setup-clear-at gx gy))
             (when slot
               (replace-setup! (player-setup-clear setup slot))
               (consume-scene-input! 'player-setup-clear))]
            [(eq? (scene-click-action scene) 'play) (start-selected-game! 'keyboard)]
            [(eq? (scene-click-action scene) 'inspect)
             (define near
               (for/fold ([best #f]) ([slot (in-range 4)])
                 (define b (vector-ref (world-balls simulation) slot))
                 (if b
                     (let ([distance (+ (sqr (- gx (+ (ball-screen-x b) 8)))
                                        (sqr (- gy (+ (ball-screen-y b) 5))))])
                       (if (and (< distance (* 22 22))
                                (or (not best) (< distance (cdr best))))
                           (cons slot distance) best))
                     best)))
             (when near
               (set! selected-slot (car near))
               (refresh-labels!)
               (request-frame!))])))))

  (define raster-input-canvas% (input-canvas-mixin canvas%))
  (define gpu-input-canvas% (input-canvas-mixin gpu-canvas%))

  (set! window (new window%
                    [label (window-title)]
                    [style (if (eq? (system-type 'os) 'macosx) '(fullscreen-button) '())]
                    [width 980] [height 660]))
  (set! view
        (if gpu?
            (new gpu-input-canvas%
                 [parent window] [backend backend] [render render-gpu]
                 [on-error render-error] [background 'black]
                 [min-width 320] [min-height 200])
            (new raster-input-canvas%
                 [parent window] [style '(no-autoclear)]
                 [min-width 320] [min-height 200]
                 [paint-callback paint-raster])))
  (set! debug-window (new debug-window%
                          [label "IK+ — Diagnostics and controls"]
                          [width 390] [height 850]))
  (define side (new vertical-panel% [parent debug-window]
                    [style '(vscroll)]
                    [alignment '(center top)]))
  (set! pause-button
        (new button% [parent side] [label "Pause"]
             [callback (lambda (_button _event) (toggle-pause!))]))
  (set! pause-effects-control
        (new check-box% [parent side] [label "Pause pose effects (S)"] [value #f]
             [callback (lambda (box _event)
                         (when (and fight (fight-pause-active? fight)
                                    (not (eq? (send box get-value) (fight-pause-effects? fight))))
                           (fight-toggle-pause-effects! fight)))]))
  (new button% [parent side] [label "Step one 50 Hz tick (N)"]
       [callback (lambda (_button _event) (advance-one!))])
  (set! restart-button
        (new button% [parent side] [label "Restart (R)"]
             [callback (lambda (_button _event) (restart!))]))
  (set! fps-control
        (new check-box% [parent side]
             [label "Show FPS counter (F)"] [value fps-visible?]
             [callback (lambda (box _event)
                         (set-fps-visible! (send box get-value)))]))
  (new button% [parent side] [label "Toggle sound (M)"]
       [callback (lambda (_button _event) (toggle-sounds!))])
  (new button% [parent side] [label "Toggle music (F3)"]
       [callback (lambda (_button _event) (toggle-music!))])
  (set! bonus-controls-panel
        (new vertical-panel% [parent side] [alignment '(center top)]
             [stretchable-height #f]))
  (set! trails-control
        (new check-box% [parent bonus-controls-panel]
             [label "Projectile traces (T)"] [value trails?]
             [callback (lambda (box _event)
                         (set-trails! (send box get-value)))]))
  (set! selection-box-control
        (new check-box% [parent bonus-controls-panel]
             [label "Selected ball outline (O)"] [value selection-box?]
             [callback (lambda (box _event)
                         (set-selection-box! (send box get-value)))]))
  (set! background-animation-control
        (new check-box% [parent bonus-controls-panel]
             [label "Background animations (experimental)"]
             [value background-animations?]
             [callback (lambda (box _event)
                         (set-background-animations! (send box get-value)))]))
  (new button% [parent bonus-controls-panel] [label "Toggle scenery (B)"]
       [callback (lambda (_button _event) (set! scenery? (not scenery?)) (request-frame!))])
  (set! practice-controls-panel
        (new vertical-panel% [parent bonus-controls-panel] [alignment '(center top)]
             [stretchable-height #f]))
  (new button% [parent practice-controls-panel] [label "Advance to next spawn (S)"]
       [callback (lambda (_button _event) (next-spawn!))])
  (set! periscope-button
        (new button% [parent practice-controls-panel]
             [label "Show all periscopes + record 512 frames"]
             [callback (lambda (_button _event) (preview-periscope!))]))
  (set! ambient-button
        (new button% [parent practice-controls-panel]
             [label "Show all fish/spiders/crawlers + record 1024 frames"]
             [callback (lambda (_button _event) (preview-ambient!))]))
  (set! bird-button
        (new button% [parent practice-controls-panel]
             [label "Show all retail birds + record 1024 frames"]
             [callback (lambda (_button _event) (preview-ambient! #t))]))
  (set! pacman-button
        (new button% [parent practice-controls-panel]
             [label "Show all retail Pac-Man paths + record 256 frames"]
             [callback (lambda (_button _event) (preview-ambient! #f #t))]))
  (set! leaf-button
        (new button% [parent practice-controls-panel]
             [label "Leaf-eating crawler + record 768 frames"]
             [callback (lambda (_button _event) (preview-ambient! #f #f #t))]))
  (new button% [parent practice-controls-panel] [label "Retail crawler eating a leaf pile (site 3)"]
       [callback (lambda (_button _event) (preview-retail-leaf-eater!))])
  (new button% [parent practice-controls-panel] [label "Legacy larger caterpillar hypothesis (unverified)"]
       [callback (lambda (_button _event) (preview-worm!))])
  (new button% [parent practice-controls-panel] [label "Retail jumping fish (20 poses)"]
       [callback (lambda (_button _event)
                   (scenery-force-preview! scenery-state 'fish)
                   (set-background-animations! #t)
                   (request-frame!))])
  (new button% [parent practice-controls-panel] [label "Retail lowering spider (raster masks)"]
       [callback (lambda (_button _event)
                   (scenery-force-preview! scenery-state 'spider)
                   (set-background-animations! #t)
                   (request-frame!))])
  (new button% [parent practice-controls-panel] [label "Retail tiny crawler (12 poses)"]
       [callback (lambda (_button _event)
                   (scenery-force-preview! scenery-state 'crawler)
                   (set-background-animations! #t)
                   (request-frame!))])
  (new button% [parent practice-controls-panel] [label "Retail flying bird (5-row masks)"]
       [callback (lambda (_button _event)
                   (scenery-force-preview! scenery-state 'bird)
                   (set-background-animations! #t)
                   (request-frame!))])
  (new button% [parent practice-controls-panel] [label "Retail Pac-Man (8-row sprite)"]
       [callback (lambda (_button _event)
                   (scenery-force-preview! scenery-state 'visitor)
                   (set-background-animations! #t)
                   (request-frame!))])
  (new button% [parent practice-controls-panel] [label "Toggle retail bitplane collisions (C)"]
       [callback (lambda (_button _event) (toggle-collisions!))])
  (new button% [parent practice-controls-panel] [label "Toggle fighter hit detection (H)"]
       [callback (lambda (_button _event) (toggle-player-hit!))])
  (new button% [parent practice-controls-panel] [label "Inject deflection — DEBUG (D)"]
       [callback (lambda (_button _event) (deflect-selected!))])
  (when (or event-trace-path audio-trace-path)
    (new button% [parent side] [label "Save active event trace (L)"]
         [callback (lambda (_button _event) (save-event-trace!))]))
  (new button% [parent side] [label "Close"]
       [callback (lambda (_button _event) (close-window!))])
  (set! tick-label (make-diagnostic-lines side 10))
  (set! shield-label (make-diagnostic-lines side 9))
  (set! ball-label (make-diagnostic-lines side 10))
  (set! perf-label (make-diagnostic-lines side 14))
  (set! background-label (make-diagnostic-lines side 5))
  (set! scenery-label (make-diagnostic-lines side 4))
  (set! periscope-capture-label (make-diagnostic-lines side 1))
  (set! ambient-capture-label (make-diagnostic-lines side 1))
  (set! help-label (make-diagnostic-lines side 9))
  (set! controller-label (make-diagnostic-lines side 4))
  (set! controller-help-label (make-diagnostic-lines side 3))
  (update-scene-controls!)

  ;; Export runs never load SDL. Manual captures suppress input for their
  ;; duration in service-controller! and require release on return.
  (set! pad
        (if (or auto-periscope-capture? auto-ambient-capture?)
            (open-controller #:mode 'off)
            (open-game-controller #:mode controller-mode #:guid controller-guid
                                  #:mappings controller-mappings #:all? #t)))
  (when (controller-error pad)
    (eprintf "IK+ controller: ~a\n" (controller-error pad)))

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
                         (define elapsed (inexact->exact (floor (/ (- now fight-pause-start-ms) step-ms))))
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
                           (trace-title-span! 'title-time-dropped (- wall-now (- tick-gap 100.0)) wall-now))
                         (when (and trace-state (or campaign (demo-scene?)) (> tick-gap 100.0))
                           (define wall-now (current-inexact-milliseconds))
                           (trace-gui-span! trace-state (if (fight-scene?) 'fight-time-dropped
                                                           'bonus-time-dropped)
                                            (- wall-now (- tick-gap 100.0)) wall-now))
                         (set! remainder-ms (+ remainder-ms (min 100.0 (max 0.0 tick-gap))))
                         (let ([steps (min 5 (inexact->exact (floor (/ remainder-ms step-ms))))])
                           (set! remainder-ms (- remainder-ms (* steps step-ms)))
                           (when (positive? steps)
                             (define latest #f)
                             (define latest-due #f)
                             (define stepping-scene scene)
                             (define stepping-revision (and campaign (campaign-revision campaign)))
                             (define stepping-attract-generation (attract-session-generation attract))
                             (define stepping-effect-generation (effects-engine-generation effects))
                             (define stepping-fight-pause (and fight (fight-pause-active? fight)))
                             (define stepping-pause-revision (pause-control-revision pause-control))
                             (define batch-remainder remainder-ms)
                             (define executed 0)
                             (define (same-turn?)
                               (and (eq? scene stepping-scene)
                                    (eqv? stepping-revision (and campaign (campaign-revision campaign)))
                                    (= stepping-attract-generation (attract-session-generation attract))
                                    (eq? stepping-fight-pause (and fight (fight-pause-active? fight)))
                                    (= stepping-pause-revision (pause-control-revision pause-control))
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
                                                 (- now batch-remainder (* (- steps i 1) step-ms))
                                                 now))
                                 (define suppress? (or capturing? (not sounds?)))
                                 (when audio-trace-state
                                   (audio-trace-program!
                                    audio-trace-state (effects-engine-generation effects) intent
                                    (if suppress? 'suppressed-output 'programmed) due))
                                 (unless suppress?
                                   (set! latest intent)
                                   (set! latest-due due))))
                             (when (and (> executed 1) (= callback-clock-revision clock-revision))
                               (set! extra-catch-up-ticks (+ extra-catch-up-ticks (sub1 executed)))
                               (set! catch-up-bursts (add1 catch-up-bursts)))
                             (when (and sounds? (not (capture-active?)))
                               (when (eq? (effects-engine-status effects) 'idle)
                                 (effects-start! effects))
                               (when (and latest (eq? scene stepping-scene)
                                          (= stepping-effect-generation (effects-engine-generation effects))
                                          (not fight-error))
                                 (define audio-start (and trace-state (current-inexact-milliseconds)))
                                 (effects-submit! effects latest latest-due)
                                 (when trace-state
                                   (trace-gui-span! trace-state 'audio-submit
                                                    audio-start (current-inexact-milliseconds)))))
                             (request-frame!))))
                       (unless (or failed? closed?) (maybe-refresh-labels!))
                       (when (= callback-clock-revision clock-revision)
                         (set! previous-ms now))
                       (when trace-state
                         (trace-gui-span! trace-state 'timer-notify
                                          trace-start
                                          (current-inexact-milliseconds))))]))
  ;; Diagnostics are opt-in so their label/layout work cannot perturb the
  ;; default pacing measurement. F1 reopens this window when needed.
  (send debug-window show #f)
  (cond [direct-demo?
         (cond [(prepare-attract-assets!)
                (attract-activate! attract #:demo? #t)
                (enter-demo!)]
               [else (enter-title!)])]
        [(and (title-scene?) (not setup))
         (when (prepare-attract-assets!)
           (attract-activate! attract)
           (record-attract! 'attract-scene))]
        [(or (title-scene?) (fight-scene?) (highscore-scene?)) (ensure-score-store!)])
  (refresh-labels!)
  (when start-fullscreen? (send window fullscreen #t))
  (send window show #t)
  (send view focus)
  (when (and (title-scene?) sounds? music? (positive? audio-gain) (positive? music-gain))
    (set! title-start-ms (+ (current-inexact-monotonic-milliseconds) title-audio-timeout-ms)))
  (reset-clock!)
  (send ticker start 16)
  (when initial-ambient
    ;; Useful for repeatable visual checks without opening Diagnostics.
    (case initial-ambient
      [(fish) (ambient-force-fish! ambient-state 4 0)]
      [(spider) (ambient-force-spider! ambient-state 1)]
      [(crawler) (ambient-force-crawler! ambient-state 3)]
      [(leaf-eater) (preview-retail-leaf-eater!)]
      [(bird) (ambient-force-bird! ambient-state 3 2)]
      [(pacman) (ambient-force-pacman! ambient-state 2)]))
  (when auto-periscope-capture? (preview-periscope!))
  (when auto-ambient-capture?
    (preview-ambient! auto-bird-capture? auto-pacman-capture?
                      auto-leaf-capture?))
  (when (and sounds? (not (capture-active?)) (not closed?) (not failed?))
    (effects-start! effects))
  window)

(module+ test-support
  (provide launch))

(module+ main
  (define selected-renderer 'auto)
  (define selected-backend 'auto)
  (define selected-trace-path #f)
  (define selected-audio-trace-path #f)
  (define selected-audio-gain 1/4)
  (define selected-music? #t)
  (define selected-music-gain 1)
  (define selected-sound? #t)
  (define selected-skip-title? #f)
  (define selected-fight? #f)
  (define selected-demo? #f)
  (define selected-highscores? #f)
  (define selected-scores-file #f)
  (define selected-bomb? #f)
  (define selected-bomb-difficulty 0)
  (define selected-bomb-seed #x1988)
  (define selected-player-count 1)
  (define selected-controller 'auto)
  (define selected-controller-guid #f)
  (define selected-controller-mappings #f)
  (define selected-fight-speed 2)
  (define selected-fight-seed #x1988)
  (define selected-fullscreen? #f)
  (define selected-christmas? #f)
  (define selected-auto-periscope-capture? #f)
  (define selected-auto-ambient-capture? #f)
  (define selected-auto-bird-capture? #f)
  (define selected-auto-pacman-capture? #f)
  (define selected-auto-leaf-capture? #f)
  (define selected-auto-regular-ambient-capture? #f)
  (define selected-ambient #f)
  (command-line
   #:once-each
   [("--renderer") mode "auto, raster, or gpu (auto chooses Metal on macOS)"
    (set! selected-renderer (string->symbol mode))]
   [("--backend") mode "auto, metal, opengl, or direct3d (GPU only)"
    (set! selected-backend (string->symbol mode))]
   [("--gui-events") path "Save a bounded GUI event trace to the given new CSV file on game exit"
    (set! selected-trace-path path)]
   [("--audio-trace") path "Record a five-second sound trace when R is pressed"
    (set! selected-audio-trace-path path)]
   [("--audio-gain") gain "Sound volume from 0 to 1 when enabled (default 0.25)"
    (define value (string->number gain))
    (unless (and (real? value) (<= 0 value 1))
      (raise-user-error 'ikplus "--audio-gain must be a number between 0 and 1"))
    (set! selected-audio-gain value)]
   [("--mute") "Start with sound off"
    (set! selected-sound? #f)]
   [("--no-music") "Start without music; effects remain enabled"
    (set! selected-music? #f)]
   [("--music-gain") gain "Music volume from 0 to 1 (default 1)"
    (define value (string->number gain))
    (unless (and (real? value) (<= 0 value 1))
      (raise-user-error 'ikplus "--music-gain must be a number between 0 and 1"))
    (set! selected-music-gain value)]
   [("--fullscreen") "Start the game window in native fullscreen mode"
    (set! selected-fullscreen? #t)]
   [("--christmas") "Start with the Christmas theme enabled"
    (set! selected-christmas? #t)]
   [("--players") count "Choose 1, 2, or 3 human players (default 1)"
    (set! selected-player-count (string->number count))]
   [("--controller") mode "auto, or off for keyboard only"
    (set! selected-controller (string->symbol mode))]
   [("--controller-guid") guid "Only allow controllers with this SDL GUID"
    (set! selected-controller-guid guid)]
   [("--controller-mappings") path "Load additional SDL3 controller mappings"
    (set! selected-controller-mappings path)]
   [("--skip-title") "Start directly in ball-and-shield practice"
    (set! selected-skip-title? #t)]
   [("--fight") "Start the solo campaign or open multiplayer setup"
    (set! selected-fight? #t)]
   [("--demo") "Start the idle loop at the computer fight"
    (set! selected-demo? #t)]
   [("--high-scores") "Open the Amiga Top 50 browser"
    (set! selected-highscores? #t)]
   [("--high-scores-file") path "Read and save the Top 50 at this path"
    (set! selected-scores-file path)]
   [("--bomb") "Start bomb bonus practice without the title"
    (set! selected-bomb? #t)]
   [("--bomb-difficulty") value "Bomb difficulty from 0 to 7"
    (define parsed (string->number value))
    (unless (and (exact-integer? parsed) (<= 0 parsed 7))
      (raise-user-error 'ikplus "--bomb-difficulty must be 0..7"))
    (set! selected-bomb-difficulty parsed)]
   [("--bomb-seed") value "Unsigned 32-bit bomb practice seed"
    (define parsed (string->number value))
    (unless (and (exact-nonnegative-integer? parsed) (<= parsed #xffffffff))
      (raise-user-error 'ikplus "--bomb-seed must be an unsigned 32-bit integer"))
    (set! selected-bomb-seed parsed)]
   [("--fight-speed") speed "Fight speed from 0 to 4 (default 2)"
    (define value (string->number speed))
    (unless (memv value '(0 1 2 3 4))
      (raise-user-error 'ikplus "--fight-speed must be an integer from 0 to 4"))
    (set! selected-fight-speed value)]
   [("--fight-seed") seed "Unsigned 32-bit seed for the fight"
    (define value (string->number seed))
    (unless (and (exact-nonnegative-integer? value) (<= value #xffffffff))
      (raise-user-error 'ikplus "--fight-seed must be an unsigned 32-bit integer"))
    (set! selected-fight-seed value)]
   [("--periscope-capture")
    "Show all eight periscope scripts, capture 512 animation frames, then exit"
    (set! selected-auto-periscope-capture? #t)]
   [("--ambient-capture")
    "Capture 1024 frames of every fish, spider and crawler location, then exit"
    (set! selected-auto-ambient-capture? #t)
    (set! selected-auto-regular-ambient-capture? #t)]
   [("--bird-capture")
    "Capture 1024 frames of all eight retail bird sites and four variants, then exit"
    (set! selected-auto-ambient-capture? #t)
    (set! selected-auto-bird-capture? #t)]
   [("--pacman-capture")
    "Capture 256 frames of all four original Pac-Man passes, then exit"
    (set! selected-auto-ambient-capture? #t)
    (set! selected-auto-pacman-capture? #t)]
   [("--leaf-eater-capture")
    "Capture 768 frames of retail crawler leaf erasure and control paths, then exit"
    (set! selected-auto-ambient-capture? #t)
    (set! selected-auto-leaf-capture? #t)]
   [("--ambient") kind "Begin with fish, spider, crawler, leaf-eater, bird or pacman"
    (unless (member kind '("fish" "spider" "crawler" "leaf-eater" "bird" "pacman"))
      (raise-user-error 'ikplus "--ambient must be fish, spider, crawler, leaf-eater, bird or pacman"))
    (set! selected-ambient (string->symbol kind))]
   #:args () (void))
  (validate-player-options selected-player-count selected-controller
                           (or selected-skip-title? selected-bomb? selected-ambient
                               selected-auto-periscope-capture? selected-auto-ambient-capture?))
  (check-christmas-options selected-christmas? selected-ambient
                           selected-auto-periscope-capture? selected-auto-ambient-capture?)
  (when (or (and selected-auto-periscope-capture?
                 selected-auto-ambient-capture?)
            (> (length (filter values
                               (list selected-auto-regular-ambient-capture?
                                     selected-auto-bird-capture?
                                     selected-auto-pacman-capture?
                                     selected-auto-leaf-capture?))) 1))
    (raise-user-error 'ikplus
                      "choose only one capture: periscope, ambient, bird, pacman or leaf-eater"))
  (when (and selected-fight?
             (or selected-skip-title? selected-ambient
                 selected-auto-periscope-capture? selected-auto-ambient-capture?))
    (raise-user-error 'ikplus "--fight conflicts with direct bonus and scenery options"))
  (when (and selected-highscores?
             (or selected-fight? selected-bomb? selected-skip-title? selected-ambient
                 selected-auto-periscope-capture? selected-auto-ambient-capture?))
    (raise-user-error 'ikplus "--high-scores conflicts with other direct scene or capture options"))
  (when (and selected-demo?
             (or selected-fight? selected-highscores? selected-bomb? selected-skip-title? selected-ambient
                 selected-auto-periscope-capture? selected-auto-ambient-capture?))
    (raise-user-error 'ikplus "--demo conflicts with other direct scene or capture options"))
  (when (and selected-bomb?
             (or selected-fight? selected-skip-title? selected-ambient
                 selected-auto-periscope-capture? selected-auto-ambient-capture?))
    (raise-user-error 'ikplus "--bomb conflicts with other direct scene or capture options"))
  (when (and (not selected-bomb?)
             (or (not (= selected-bomb-difficulty 0))
                 (not (= selected-bomb-seed #x1988))))
    (raise-user-error 'ikplus "bomb tuning options require --bomb"))
  (define-values (guid mapping-path)
    (normalize-controller-options selected-controller selected-controller-guid
                                  selected-controller-mappings))
  (queue-callback
   (lambda ()
     (launch (if (and (or selected-auto-periscope-capture?
                          selected-auto-ambient-capture?)
                      (eq? selected-renderer 'auto))
                 'raster selected-renderer)
             selected-backend selected-trace-path selected-fullscreen?
             selected-auto-periscope-capture? selected-ambient
             selected-auto-ambient-capture? selected-auto-bird-capture?
             selected-auto-pacman-capture? selected-auto-leaf-capture?
             #:audio-trace selected-audio-trace-path #:audio-gain selected-audio-gain
             #:music? selected-music? #:music-gain selected-music-gain
             #:sound? selected-sound? #:christmas? selected-christmas? #:skip-title? selected-skip-title?
             #:fight? selected-fight? #:demo? selected-demo? #:fight-speed selected-fight-speed
             #:fight-seed selected-fight-seed
             #:high-scores? selected-highscores?
             #:high-scores-file (or selected-scores-file (default-highscore-path))
             #:bomb? selected-bomb? #:bomb-difficulty selected-bomb-difficulty
             #:bomb-seed selected-bomb-seed
             #:players selected-player-count
             #:controller selected-controller #:controller-guid guid
             #:controller-mappings mapping-path))
   #f))
