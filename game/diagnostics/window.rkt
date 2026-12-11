#lang racket

;;; Diagnostics / Optional Inspection Window

;; Builds the separate diagnostics window for model state, input devices, frame pacing and capture
;; controls. make-diagnostics-window returns operations for creating, refreshing and hiding that
;; window; closing it leaves the game running.
;;
;; Widget references are private to this constructor; displayed values use scene-owner queries. Text
;; blocks use fixed vectors of single-line widgets and update only changed labels. Routine refreshes
;; are throttled to 250 ms and skipped while hidden, reducing GUI work during play. Controls are
;; enabled according to scene, campaign/practice status and capture ownership, keeping debug mutations
;; out of campaign progression.
;;
;; open-diagnostics-window! constructs and wires the UI. refresh-labels! performs an explicit refresh;
;; maybe-refresh-labels! applies visibility/time gating. update-scene-controls! updates command
;; availability. assigned-source-name and controller-action-available? support device labels, while
;; exported widget accessors let related application components synchronize their controls.

(require racket/class
         racket/gui/base
         racket/list
         racket/string
         "../attract/session.rkt"
         "../christmas/state.rkt"
         "../game/pause-control.rkt"
         "event-trace.rkt"
         "../input/controller.rkt"
         "../input/players.rkt"
         "../input/profiles.rkt"
         "../title/model.rkt"
         "../title/player-setup.rkt"
         "../fight/contact.rkt"
         (only-in "../game/number.rkt" bcd->integer)
         "../fight/session.rkt"
         "../campaign/session.rkt"
         "../highscore/session.rkt"
         "../bonus/bomb/contact.rkt"
         "../bonus/bomb/session.rkt"
         (only-in "../fight/state.rkt"
                  fight-state-tick
                  fight-state-master
                  set-fight-state-master!
                  fight-display
                  fight-display-hud
                  fight-hud
                  fight-hud-phase
                  fight-hud-scores)
         "../scenery/background.rkt"
         "../scenery/ambient.rkt"
         "../scenery/session.rkt"
         "../bonus/ball/world.rkt"
         "../bonus/ball/score.rkt"
         "../bonus/ball/session.rkt"
         "../bonus/ball/shield.rkt")
(require "constants.rkt"
         "captures/config.rkt")

(provide make-diagnostics-window
         (struct-out diagnostics-window))

(struct diagnostics-window
        (ambient-button-ref assigned-source-name
                            background-animation-control-ref
                            bird-button-ref
                            controller-action-available?
                            debug-window-ref
                            fps-control-ref
                            leaf-button-ref
                            maybe-refresh-labels!
                            open-diagnostics-window!
                            pacman-button-ref
                            pause-button-ref
                            periscope-button-ref
                            refresh-labels!
                            selection-box-control-ref
                            update-scene-controls!)
  #:transparent)
;; ambient-button-ref : (-> (or/c #f (is-a?/c button%)))
;;   Returns the diagnostics button that starts the ambient-animation capture.
;; assigned-source-name : (-> (or/c #f 'keyboard exact-positive-integer?) string?)
;;   Formats Keyboard or the sampled controller's device name, with a generic controller fallback.
;; background-animation-control-ref : (-> (or/c #f (is-a?/c check-box%)))
;;   Returns the diagnostics checkbox enabling animated scenery.
;; bird-button-ref : (-> (or/c #f (is-a?/c button%)))
;;   Returns the diagnostics button that starts the bird capture.
;; controller-action-available? : (-> (-> pad-profile? exact-nonnegative-integer?) boolean?)
;;   Checks whether an eligible sampled controller exposes any button mapped to the requested action.
;; debug-window-ref : (-> (or/c #f (is-a?/c frame%)))
;;   Returns the optional diagnostics window, separate from the game window.
;; fps-control-ref : (-> (or/c #f (is-a?/c check-box%)))
;;   Returns the diagnostics checkbox for the FPS overlay.
;; leaf-button-ref : (-> (or/c #f (is-a?/c button%)))
;;   Returns the diagnostics button that starts the leaf-eater capture.
;; maybe-refresh-labels! : (-> void?)
;;   Refreshes visible diagnostics only after the 250 ms interval has elapsed.
;; open-diagnostics-window! : (-> void?)
;;   Builds the controls and fixed-size text blocks, wiring their callbacks to the application
;;   subsystems.
;; pacman-button-ref : (-> (or/c #f (is-a?/c button%)))
;;   Returns the diagnostics button that starts the Pac-Man capture.
;; pause-button-ref : (-> (or/c #f (is-a?/c button%)))
;;   Returns the diagnostics button whose label alternates between Pause and Resume.
;; periscope-button-ref : (-> (or/c #f (is-a?/c button%)))
;;   Returns the diagnostics button that starts the periscope capture.
;; refresh-labels! : (-> void?)
;;   Updates visible diagnostic text from current state without advancing the simulation.
;; selection-box-control-ref : (-> (or/c #f (is-a?/c check-box%)))
;;   Returns the diagnostics checkbox for the selected-ball outline.
;; update-scene-controls! : (-> void?)
;;   Enables scene-appropriate debug controls and updates restart, FPS and keyboard-help labels.

; make-diagnostics-window : #:audio-trace-path (or/c #f path-string?) #:event-trace-path (or/c #f
;     path-string?) #:score-file path-string? #:active-fps-visible? (-> boolean?) #:advance-one! (->
;     void?) #:ambient-capture-status-ref (-> string?) #:ambient-capture-status-set! (-> string?
;     void?) #:ambient-capture-target-ref (-> exact-positive-integer?) #:ambient-recorded-count-ref
;     (-> exact-nonnegative-integer?) #:ambient-showcase-state-ref (-> (or/c #f ambient-showcase?))
;     #:ambient-state-ref (-> ambient-world?) #:attract-error-ref (-> (or/c #f string?))
;     #:attract-playback? (-> (or/c #f (listof (or/c 'demo 'scores)))) #:attract-ref (->
;     attract-session?) #:audio-status (-> string?) #:background-animations?-ref (-> boolean?)
;     #:background-state-ref (-> background-world?) #:bomb-current-ref (-> (or/c #f bomb-session?))
;     #:bomb-scene? (-> boolean?) #:bonus-scene? (-> boolean?) #:callback-rate-ref (-> real?)
;     #:campaign-ref (-> (or/c #f campaign?)) #:catch-up-bursts-ref (-> exact-nonnegative-integer?)
;     #:christmas-ref (-> christmas-state?) #:close-window! (-> void?) #:collisions?-ref (-> boolean?)
;     #:current-scale-ref (-> (and/c real? (>/c 0))) #:deflect-selected! (-> void?) #:demo-scene? (->
;     boolean?) #:extra-catch-up-ticks-ref (-> exact-nonnegative-integer?) #:failed?-ref (-> boolean?)
;     #:fight-error-ref (-> (or/c #f string?)) #:fight-ref (-> (or/c #f fight-state?)) #:fight-scene?
;     (-> boolean?) #:format-milliseconds (-> (or/c #f real?) string?) #:fps-visible?-ref (->
;     boolean?) #:frame-gap-count-ref (-> exact-nonnegative-integer?) #:gc-baseline-ms-ref (->
;     exact-nonnegative-integer?) #:gpu?-ref (-> boolean?) #:highscore-scene? (-> boolean?)
;     #:input-ref (-> player-input?) #:input-source (-> (integer-in 0 2) (or/c #f 'keyboard
;     exact-positive-integer?)) #:last-render-ms-ref (-> real?) #:long-gaps-with-gc-ref (->
;     exact-nonnegative-integer?) #:match-sources-ref (-> (or/c #f (vectorof (or/c #f 'keyboard
;     exact-positive-integer?)))) #:max-timer-gap-ms-ref (-> real?) #:next-spawn! (-> void?) #:pad-ref
;     (-> (or/c #f controller?)) #:pad-sample (-> (or/c #f symbol? exact-positive-integer?) (or/c #f
;     controller-sample?)) #:pause-control-ref (-> pause-control?) #:paused?-ref (-> boolean?)
;     #:periscope-capture-status-ref (-> string?) #:periscope-capture-status-set! (-> string? void?)
;     #:periscope-recorded-count-ref (-> exact-nonnegative-integer?) #:periscope-showcase-state-ref
;     (-> (or/c #f periscope-showcase?)) #:player-count-ref (-> (integer-in 1 3)) #:player-hit?-ref
;     (-> boolean?) #:practice-bonus? (-> boolean?) #:preview-ambient! (->* () (boolean? boolean?
;     boolean?) void?) #:preview-periscope! (-> void?) #:preview-retail-leaf-eater! (-> void?)
;     #:preview-worm! (-> void?) #:progress-ref (-> (or/c #f bonus-score?)) #:recent-frame-gap-stats
;     (-> (values (or/c #f real?) (or/c #f real?))) #:request-frame! (-> void?) #:restart! (-> void?)
;     #:save-event-trace! (-> void?) #:scene-ref (-> (or/c 'title 'fight 'bonus 'bomb 'highscores))
;     #:scenery-state-ref (-> scenery-world?) #:score-error-ref (-> (or/c #f string?))
;     #:score-origin-ref (-> (or/c 'manual 'campaign 'attract)) #:score-session-ref (-> (or/c #f
;     highscore-session?)) #:selected-slot-ref (-> (integer-in 0 3)) #:selection-box?-ref (->
;     boolean?) #:session-ref (-> (or/c #f bonus-session?)) #:set-background-animations! (-> boolean?
;     void?) #:set-fps-visible! (-> boolean? void?) #:set-selection-box! (-> boolean? void?)
;     #:setup-ref (-> (or/c #f player-setup?)) #:simulation-ref (-> (or/c #f world?)) #:solo-pad-ref
;     (-> (or/c #f exact-positive-integer?)) #:title-ref (-> (or/c #f title-state?)) #:title-scene?
;     (-> boolean?) #:toggle-collisions! (-> void?) #:toggle-music! (-> void?) #:toggle-pause! (->
;     void?) #:toggle-player-hit! (-> void?) #:toggle-scenery! (-> void?) #:toggle-sounds! (-> void?)
;     #:trace-state-ref (-> (or/c #f tracer?)) #:view-ref (-> (or/c #f (is-a?/c canvas%))) ->
;     diagnostics-window?
;   Builds inspection operations; open-diagnostics-window! creates the widgets on demand.
(define (make-diagnostics-window #:audio-trace-path audio-trace-path
                                 #:event-trace-path event-trace-path
                                 #:score-file score-file
                                 #:active-fps-visible? active-fps-visible?
                                 #:advance-one! advance-one!
                                 #:ambient-capture-status-ref ambient-capture-status-ref
                                 #:ambient-capture-status-set! ambient-capture-status-set!
                                 #:ambient-capture-target-ref ambient-capture-target-ref
                                 #:ambient-recorded-count-ref ambient-recorded-count-ref
                                 #:ambient-showcase-state-ref ambient-showcase-state-ref
                                 #:ambient-state-ref ambient-state-ref
                                 #:attract-error-ref attract-error-ref
                                 #:attract-playback? attract-playback?
                                 #:attract-ref attract-ref
                                 #:audio-status audio-status
                                 #:background-animations?-ref background-animations?-ref
                                 #:background-state-ref background-state-ref
                                 #:bomb-current-ref bomb-current-ref
                                 #:bomb-scene? bomb-scene?
                                 #:bonus-scene? bonus-scene?
                                 #:callback-rate-ref callback-rate-ref
                                 #:campaign-ref campaign-ref
                                 #:catch-up-bursts-ref catch-up-bursts-ref
                                 #:christmas-ref christmas-ref
                                 #:close-window! close-window!
                                 #:collisions?-ref collisions?-ref
                                 #:current-scale-ref current-scale-ref
                                 #:deflect-selected! deflect-selected!
                                 #:demo-scene? demo-scene?
                                 #:extra-catch-up-ticks-ref extra-catch-up-ticks-ref
                                 #:failed?-ref failed?-ref
                                 #:fight-error-ref fight-error-ref
                                 #:fight-ref fight-ref
                                 #:fight-scene? fight-scene?
                                 #:format-milliseconds format-milliseconds
                                 #:fps-visible?-ref fps-visible?-ref
                                 #:frame-gap-count-ref frame-gap-count-ref
                                 #:gc-baseline-ms-ref gc-baseline-ms-ref
                                 #:gpu?-ref gpu?-ref
                                 #:highscore-scene? highscore-scene?
                                 #:input-ref input-ref
                                 #:input-source input-source
                                 #:last-render-ms-ref last-render-ms-ref
                                 #:long-gaps-with-gc-ref long-gaps-with-gc-ref
                                 #:match-sources-ref match-sources-ref
                                 #:max-timer-gap-ms-ref max-timer-gap-ms-ref
                                 #:next-spawn! next-spawn!
                                 #:pad-ref pad-ref
                                 #:pad-sample pad-sample
                                 #:pause-control-ref pause-control-ref
                                 #:paused?-ref paused?-ref
                                 #:periscope-capture-status-ref periscope-capture-status-ref
                                 #:periscope-capture-status-set! periscope-capture-status-set!
                                 #:periscope-recorded-count-ref periscope-recorded-count-ref
                                 #:periscope-showcase-state-ref periscope-showcase-state-ref
                                 #:player-count-ref player-count-ref
                                 #:player-hit?-ref player-hit?-ref
                                 #:practice-bonus? practice-bonus?
                                 #:preview-ambient! preview-ambient!
                                 #:preview-periscope! preview-periscope!
                                 #:preview-retail-leaf-eater! preview-retail-leaf-eater!
                                 #:preview-worm! preview-worm!
                                 #:progress-ref progress-ref
                                 #:recent-frame-gap-stats recent-frame-gap-stats
                                 #:request-frame! request-frame!
                                 #:restart! restart!
                                 #:save-event-trace! save-event-trace!
                                 #:scene-ref scene-ref
                                 #:scenery-state-ref scenery-state-ref
                                 #:score-error-ref score-error-ref
                                 #:score-origin-ref score-origin-ref
                                 #:score-session-ref score-session-ref
                                 #:selected-slot-ref selected-slot-ref
                                 #:selection-box?-ref selection-box?-ref
                                 #:session-ref session-ref
                                 #:set-background-animations! set-background-animations!
                                 #:set-fps-visible! set-fps-visible!
                                 #:set-selection-box! set-selection-box!
                                 #:setup-ref setup-ref
                                 #:simulation-ref simulation-ref
                                 #:solo-pad-ref solo-pad-ref
                                 #:title-ref title-ref
                                 #:title-scene? title-scene?
                                 #:toggle-collisions! toggle-collisions!
                                 #:toggle-music! toggle-music!
                                 #:toggle-pause! toggle-pause!
                                 #:toggle-player-hit! toggle-player-hit!
                                 #:toggle-scenery! toggle-scenery!
                                 #:toggle-sounds! toggle-sounds!
                                 #:trace-state-ref trace-state-ref
                                 #:view-ref view-ref)

  ; pause-button : (or/c #f (is-a?/c button%))
  ;   The diagnostics button whose label alternates between Pause and Resume.
  (define pause-button #f)

  ; pause-effects-control : (or/c #f (is-a?/c check-box%))
  ;   Checkbox enabling pose effects during the fight's animated pause.
  (define pause-effects-control #f)

  ; restart-button : (or/c #f (is-a?/c button%))
  ;   Button whose caption identifies whether restart affects title, campaign, idle loop or practice.
  (define restart-button #f)

  ; bonus-controls-panel : (or/c #f (is-a?/c vertical-panel%))
  ;   Container enabled only while the ball bonus is displayed.
  (define bonus-controls-panel #f)

  ; practice-controls-panel : (or/c #f (is-a?/c vertical-panel%))
  ;   Container for debug actions restricted to standalone ball practice.
  (define practice-controls-panel #f)

  ; selection-box-control : (or/c #f (is-a?/c check-box%))
  ;   The diagnostics checkbox for the selected-ball outline.
  (define selection-box-control #f)

  ; fps-control : (or/c #f (is-a?/c check-box%))
  ;   The diagnostics checkbox for the FPS overlay.
  (define fps-control #f)

  ; background-animation-control : (or/c #f (is-a?/c check-box%))
  ;   The diagnostics checkbox enabling animated scenery.
  (define background-animation-control #f)

  ; tick-label : (or/c #f (vectorof (is-a?/c message%)))
  ;   Message widgets displaying scene timing, phase, score and sound status.
  (define tick-label #f)

  ; ball-label : (or/c #f (vectorof (is-a?/c message%)))
  ;   Message widgets displaying the selected projectile or last fight contact.
  (define ball-label #f)

  ; shield-label : (or/c #f (vectorof (is-a?/c message%)))
  ;   Message widgets displaying shield placement or per-fighter animation details.
  (define shield-label #f)

  ; help-label : (or/c #f (vectorof (is-a?/c message%)))
  ;   Message widgets listing commands applicable to the active scene.
  (define help-label #f)

  ; controller-label : (or/c #f (vectorof (is-a?/c message%)))
  ;   Message widgets displaying controller runtime, polling and player assignments.
  (define controller-label #f)

  ; controller-help-label : (or/c #f (vectorof (is-a?/c message%)))
  ;   Message widgets listing actions supported by the currently eligible controllers.
  (define controller-help-label #f)

  ; background-label : (or/c #f (vectorof (is-a?/c message%)))
  ;   Message widgets displaying leaf, periscope and creature animation state.
  (define background-label #f)

  ; scenery-label : (or/c #f (vectorof (is-a?/c message%)))
  ;   Message widgets displaying original scenery scheduler state and pending requests.
  (define scenery-label #f)

  ; periscope-capture-label : (or/c #f (vectorof (is-a?/c message%)))
  ;   Message widget displaying periscope recording/export progress.
  (define periscope-capture-label #f)

  ; periscope-button : (or/c #f (is-a?/c button%))
  ;   The diagnostics button that starts the periscope capture.
  (define periscope-button #f)

  ; ambient-capture-label : (or/c #f (vectorof (is-a?/c message%)))
  ;   Message widget displaying creature recording/export progress.
  (define ambient-capture-label #f)

  ; ambient-button : (or/c #f (is-a?/c button%))
  ;   The diagnostics button that starts the ambient-animation capture.
  (define ambient-button #f)

  ; bird-button : (or/c #f (is-a?/c button%))
  ;   The diagnostics button that starts the bird capture.
  (define bird-button #f)

  ; pacman-button : (or/c #f (is-a?/c button%))
  ;   The diagnostics button that starts the Pac-Man capture.
  (define pacman-button #f)

  ; leaf-button : (or/c #f (is-a?/c button%))
  ;   The diagnostics button that starts the leaf-eater capture.
  (define leaf-button #f)

  ; perf-label : (or/c #f (vectorof (is-a?/c message%)))
  ;   Message widgets displaying renderer, frame-gap, catch-up and GC measurements.
  (define perf-label #f)

  ; debug-window : (or/c #f (is-a?/c frame%))
  ;   The optional diagnostics window, separate from the game window.
  (define debug-window #f)

  ; last-diagnostics-refresh-ms : real?
  ;   Monotonic timestamp of the last routine text refresh, used to throttle GUI label work.
  (define last-diagnostics-refresh-ms -inf.0)

  ; make-diagnostic-lines : (is-a?/c area-container<%>) exact-nonnegative-integer? -> (vectorof
  ;     (is-a?/c message%))
  ;   Allocates a fixed vector of auto-sized one-line message widgets for a diagnostics block.
  (define (make-diagnostic-lines parent count)
    (for/vector ([_ (in-range count)])
      (new message% [parent parent] [label " "] [auto-resize #t])))

  ; set-diagnostic-lines! : (vectorof (is-a?/c message%)) string? -> void?
  ;   Splits text across existing widgets, clears unused lines and updates only changed labels; excess
  ;   lines raise an error.
  (define (set-diagnostic-lines! controls content)
    (define lines (string-split content "\n" #:trim? #f))
    (when (> (length lines) (vector-length controls))
      (error 'set-diagnostic-lines! "too many diagnostic lines: ~a" (length lines)))
    (define displayed (append lines (make-list (- (vector-length controls) (length lines)) " ")))
    (for ([control (in-vector controls)]
          [line (in-list displayed)])
      (define visible-line (if (string=? line "") " " line))
      (unless (string=? (send control get-label) visible-line)
        (send control set-label visible-line))))

  ; diagnostics-visible? : -> boolean?
  ;   Reports whether the optional diagnostics frame exists and is currently shown.
  (define (diagnostics-visible?)
    (and debug-window (send debug-window is-shown?)))

  ; update-scene-controls! : -> void?
  ;   Enables scene-appropriate debug controls and updates restart, FPS and keyboard-help labels.
  (define (update-scene-controls!)
    (send bonus-controls-panel enable (bonus-scene?))
    (send practice-controls-panel enable (practice-bonus?))
    (send restart-button set-label
          (cond
            [(title-scene?) "Restart title (R)"]
            [(attract-playback?) "Restart idle loop (R)"]
            [(or (campaign-ref) (fight-scene?) (highscore-scene?)) "Restart campaign (R)"]
            [else "Restart practice (R)"]))
    (send fps-control set-value (active-fps-visible?))
    (set-diagnostic-lines!
     help-label
     (case (scene-ref)
       [(title)
        "LEFT/RIGHT: player count\nENTER/SPACE or click: select\nB: ball-and-s\
hield practice\nO: bomb practice  H: Top 50\nP: pause  N: step when pa\
used\nR: restart title  Esc: back or quit\nF: FPS  F1: diagnostics\nM:\
 audio  F3: music  L: save trace"]
       [(highscores)
        (if (eq? (score-origin-ref) 'attract)
            "UP/DOWN: browse the Top 50\nENTER/SPACE: start game\nEsc: title  R: r\
estart idle loop\nP: pause  N: step when paused"
            "LEFT/RIGHT: choose a letter\nSPACE: accept a letter\nUP/DOWN: browse \
the Top 50\nENTER or SPACE: finish browsing\nP: pause  R: new solo cam\
paign\nEsc: finish and return to title")]
       [(fight)
        (if (demo-scene?)
            "ENTER/SPACE: start game\nEsc: title  R: restart idle loop\nP: animate\
d pause  S: pause effects\nF6–F10: speed  B: belt rank\nM: audio  F3: \
music\nF: FPS  F1: diagnostics\nL: save trace"
            (string-append
             "ARROWS: direction  SPACE: Fire\nP: animated pause  S: pause effects\n\
SPACE: resume while dancing\nF6–F10: speed  B: belt rank\n"
             "F1: diagnostics  F: FPS\nM: audio  F3: music\nR: new campaign / 5 s t\
race\nL: save early  Esc: title"))]
       [(bomb)
        "ARROWS: move  DOWN: footsweep\nRelease and press DOWN to kick again\n\
SPACE: Fire  P: pause  N: step\nR: restart  Esc: title\nF1: diagnostic\
s  F: FPS\nM: audio  F3: music  L: trace"]
       [else
        (if (campaign-ref)
            (string-append "ARROWS: move shield\nP: pause  N: step when paused\n"
                           "R: new campaign / 5 s trace\nEsc: title  L: save early\n"
                           "F1: diagnostics  F: FPS\nM: audio  F3: music")
            (string-append
             "ARROWS: move shield\n0–3: select ball; click to inspect\nP/Space: pau\
se  N: tick  S: spawn\n"
             "T: traces  O: ball outline  F: FPS\nF1: diagnostics  F3: music\n"
             "C: collisions  H: fighter hits\nM: audio  D: debug deflection\n"
             "R: new 5 s trace; L: save early\nEsc: return to title"))])))

  ; attract-status : -> string?
  ;   Formats the idle-loop phase, generation, cycle count and error status for diagnostics.
  (define (attract-status)
    (format "Idle loop: ~a / generation ~a\nCycles: ~a   Seed: $~x"
            (attract-session-phase (attract-ref))
            (attract-session-generation (attract-ref))
            (attract-session-cycles (attract-ref))
            (attract-session-seed (attract-ref))))

  ; refresh-title-labels! : -> void?
  ;   Displays title animation state and clears detail blocks that belong to gameplay scenes.
  (define (refresh-title-labels!)
    (set-diagnostic-lines!
     tick-label
     (format
      "TITLE~a\nStage ~a: ~a\nStage tick: ~a\nPAL services: ~a\nPreview frames: ~a\nAudio: ~a\n~a~a"
      (if (paused?-ref) " (PAUSED)" "")
      (title-state-stage (title-ref))
      (title-stage-name (title-ref))
      (title-state-tick (title-ref))
      (title-state-service-count (title-ref))
      (title-state-preview-frame (title-ref))
      (audio-status)
      (attract-status)
      (if (attract-error-ref)
          (format "\nDemo unavailable. R to retry.\n~s" (attract-error-ref))
          "")))
    (for ([labels (in-list (list shield-label
                                 ball-label
                                 background-label
                                 periscope-capture-label
                                 ambient-capture-label))])
      (set-diagnostic-lines! labels "")))

  ; refresh-labels! : -> void?
  ;   Updates visible diagnostic text from current state without advancing the simulation.
  (define (refresh-labels!)
    ;; Diagnostic labels share the GUI eventspace with the game. When hidden,
    ;; skip *all* string formatting, message% updates and layout work.
    (when (diagnostics-visible?)
      (set! last-diagnostics-refresh-ms (current-inexact-monotonic-milliseconds))
      (when pause-effects-control
        (send pause-effects-control enable
              (and (fight-ref) (fight-pause-active? (fight-ref)) (not (paused?-ref))))
        (send pause-effects-control set-value
              (and (fight-ref) (fight-pause-effects? (fight-ref)) #t)))
      (set-diagnostic-lines!
       scenery-label
       (format
        "SCENERY  event ~a / tick ~a / draws ~a~nMaster ~a  Mode ~a  Border ~a\
~nRequests ~a~nPause ~a"
        (scenery-world-event (scenery-state-ref))
        (scenery-world-tick (scenery-state-ref))
        (scenery-world-draws (scenery-state-ref))
        (cond
          [(score-session-ref) (highscore-session-master (score-session-ref))]
          [(campaign-ref) (campaign-master (campaign-ref))]
          [(fight-ref) (fight-state-master (fight-ref))]
          [(title-ref) (title-state-master (title-ref))]
          [else 0])
        (cond
          [(title-scene?) 8]
          [(highscore-scene?) 4]
          [(bomb-scene?) 7]
          [(bonus-scene?) 5]
          [(and (fight-ref) (fight-pause-active? (fight-ref))) 6]
          [(fight-scene?) 1]
          [else 0])
        (and (score-session-ref) (highscore-session-border-ticks (score-session-ref)) #t)
        (vector->list (scenery-world-requests (scenery-state-ref)))
        (list (pause-control-mode (pause-control-ref)
                                  (and (fight-ref) (fight-pause-active? (fight-ref))))
              (pause-control-reason (pause-control-ref))
              (and (fight-ref) (fight-pause-diagnostics (fight-ref))))))
      (case (scene-ref)
        [(title) (refresh-title-labels!)]
        [(highscores)
         (set-diagnostic-lines! tick-label
                                (format "TOP 50~a\n~a\nPAL services: ~a\n~s~a"
                                        (if (paused?-ref) " (PAUSED)" "")
                                        (if (score-session-ref)
                                            (highscore-session-phase (score-session-ref))
                                            "Loading scores")
                                        (if (score-session-ref)
                                            (highscore-session-tick (score-session-ref))
                                            0)
                                        (or (score-error-ref) score-file)
                                        (if (eq? (score-origin-ref) 'attract)
                                            (string-append "\n" (attract-status))
                                            "")))
         (for ([labels (in-list (list shield-label
                                      ball-label
                                      background-label
                                      periscope-capture-label
                                      ambient-capture-label))])
           (set-diagnostic-lines! labels ""))]
        [(fight) (refresh-fight-labels!)]
        [(bonus) (refresh-bonus-labels!)]
        [(bomb) (refresh-bomb-labels!)])
      (refresh-controller-labels!)
      (when perf-label
        (let-values ([(gap-p95 gap-max) (recent-frame-gap-stats)])
          (define holiday (christmas-snapshot (christmas-ref)))
          (set-diagnostic-lines!
           perf-label
           (format
            "RENDERER\n~a / ~a\nNative: 320 x 200\nScale: ~ax\nCallb\
ack: ~a ms\nCa\
llbacks/s: ~a\nGap samples: ~a / 256\nGap p95: ~a ms\nGap max: ~a ms\n\
Timer gap max: ~a ms\nCatch-up ticks: ~a (~a bursts)\nGC CPU since R: \
~a ms\nLong gaps + GC: ~a\nChristmas: ~a  Weather: ~a"
            (if (gpu?-ref) "GPU" "CPU")
            (if (gpu?-ref)
                (send (view-ref) get-gpu-backend)
                "raster")
            (current-scale-ref)
            (real->decimal-string (last-render-ms-ref) 2)
            (real->decimal-string (callback-rate-ref) 1)
            (frame-gap-count-ref)
            (format-milliseconds gap-p95)
            (format-milliseconds gap-max)
            (format-milliseconds (max-timer-gap-ms-ref))
            (extra-catch-up-ticks-ref)
            (catch-up-bursts-ref)
            (- (current-gc-milliseconds) (gc-baseline-ms-ref))
            (long-gaps-with-gc-ref)
            (if (christmas-view-enabled? holiday) "ON" "OFF")
            (christmas-view-weather-tick holiday)))))))

  ; controller-action-available? : (-> pad-profile? exact-nonnegative-integer?) -> boolean?
  ;   Checks whether an eligible sampled controller exposes any button mapped to the requested action.
  (define (controller-action-available? accessor)
    (and (pad-ref)
         (for/or ([sample (in-list (controller-samples (pad-ref)))]
                  #:when (or (title-scene?)
                             (attract-playback?)
                             (if (match-sources-ref)
                                 (source-slot (match-sources-ref) (controller-sample-id sample))
                                 (eqv? (controller-sample-id sample) (solo-pad-ref)))))
           (pad-pressed? (controller-sample-available sample)
                         (accessor (controller-sample-profile sample))))))

  ; assigned-source-name : (or/c #f 'keyboard exact-positive-integer?) -> string?
  ;   Formats Keyboard or the sampled controller's device name, with a generic controller fallback.
  (define (assigned-source-name source)
    (cond
      [(eq? source 'keyboard) "Keyboard"]
      [(pad-sample source)
       =>
       (lambda (sample) (controller-device-name (controller-sample-device sample)))]
      [else "Controller"]))

  ; refresh-controller-labels! : -> void?
  ;   Displays SDL/poll status, human input assignments and controller actions available in the
  ;   current scene.
  (define (refresh-controller-labels!)
    (when (and (pad-ref) controller-label controller-help-label)
      (define state (controller-state (pad-ref)))
      (define inventory (controller-inventory (pad-ref)))
      (set-diagnostic-lines!
       controller-label
       (string-join (cons (format "SDL ~a  /  ~a mapped  /  poll ~a ms"
                                  state
                                  (length (controller-samples (pad-ref)))
                                  (format-milliseconds (controller-poll-ms (pad-ref))))
                          (for/list ([slot (in-range (cond
                                                       [(setup-ref) (player-setup-count (setup-ref))]
                                                       [(match-sources-ref) (player-count-ref)]
                                                       [(attract-playback?) 0]
                                                       [else 1]))])
                            (define source (input-source slot))
                            (define sample (pad-sample source))
                            (cond
                              [sample
                               (format "P~a  ~a #~a/g~a  ~a"
                                       (add1 slot)
                                       (assigned-source-name source)
                                       source
                                       (controller-sample-generation sample)
                                       (if (player-input-pad-ready? (input-ref) source)
                                           (pad-buttons (controller-sample-buttons sample))
                                           "release controls"))]
                              [source (format "P~a  ~a" (add1 slot) (assigned-source-name source))]
                              [else
                               (format "P~a  ~a"
                                       (add1 slot)
                                       (if (setup-ref) "waiting to join" "disconnected"))])))
                    "\n"))
      (set-diagnostic-lines!
       controller-help-label
       (if (pair? (controller-samples (pad-ref)))
           (string-join
            (filter
             values
             (list (cond
                     [(attract-playback?)
                      (if (highscore-scene?) "D-pad: scroll  A/B: start game" "A/B: start game")]
                     [else
                      (case (scene-ref)
                        [(title)
                         (and (controller-action-available? pad-profile-fire)
                              "D-pad: players  A/B: select or join")]
                        [(highscores) "D-pad: initials or scroll  A/B: Fire"]
                        [(bonus) "D-pad: move shield"]
                        [else
                         (if (controller-action-available? pad-profile-fire)
                             "D-pad + face button: Fire moves"
                             "D-pad: direction")])])
                   (and (controller-action-available? pad-profile-start)
                        (if (or (title-scene?) (attract-playback?))
                            "Start: start game"
                            "Start: pause or resume"))
                   (and (controller-action-available? pad-profile-select)
                        (cond
                          [(title-scene?) (and (not (setup-ref)) "Select: Top 50")]
                          [(or (attract-playback?) (highscore-browsing? (score-session-ref)))
                           "Select: return to title"]
                          [else "Select while paused: return to title"]))))
            "\n")
           ""))))

  ; refresh-fight-labels! : -> void?
  ;   Displays fight timing, per-fighter state and the last contact, or the current campaign error.
  (define (refresh-fight-labels!)
    (for ([labels (in-list (list background-label periscope-capture-label ambient-capture-label))])
      (set-diagnostic-lines! labels ""))
    (cond
      [(fight-error-ref)
       (set-diagnostic-lines! shield-label "")
       (set-diagnostic-lines! ball-label "")
       (set-diagnostic-lines! tick-label (format "FIGHT stopped~n~s~nR: retry" (fight-error-ref)))]
      [(fight-ref)
       (match-define (list tick phase frame wait round time slots)
         (fight-session-diagnostics (fight-ref)))
       (set-diagnostic-lines!
        tick-label
        (format
         "~a~a (~a)~nPAL service: ~a~nPublished frame byte: ~a~nService ticks s\
ince swap: ~a~nRound ~a   Time ~a~nSpeed: ~a / 4~nAudio: ~a~a"
         (if (demo-scene?) "DEMO" "FIGHT")
         (if (paused?-ref) " (PAUSED)" "")
         phase
         tick
         frame
         wait
         (bcd->integer round)
         (bcd->integer time)
         (fight-speed (fight-ref))
         (audio-status)
         (if (demo-scene?)
             (string-append "\n" (attract-status))
             "")))
       (set-diagnostic-lines!
        shield-label
        (string-join
         (for/list ([s (in-list slots)])
           (match-define (list slot request move pose x facing hold hit wait points score) s)
           (format
            "~a   ~a pips   ~a score~n  req $~x move $~x pose $~x   X ~a / facing \
~a~n  hold ~a recovery ~a + ~a"
            (vector-ref '#("White" "Red" "Blue") slot)
            points
            (bcd->integer score)
            request
            move
            pose
            x
            facing
            hold
            hit
            wait))
         "\n"))
       (define hit (fight-last-contact (fight-ref)))
       (set-diagnostic-lines!
        ball-label
        (if hit
            (format
             "LAST CONTACT~nAttacker ~a to target ~a   Class ~a~nAttack ~a, lane ~a\
, geometry ~a   Reach ~a / ~a"
             (fight-contact-attacker hit)
             (fight-contact-target hit)
             (fight-contact-class hit)
             (fight-contact-attack-index hit)
             (fight-contact-lane hit)
             (fight-contact-geometry hit)
             (fight-contact-delta hit)
             (fight-contact-width hit))
            ""))]))

  ; refresh-bonus-labels! : -> void?
  ;   Shows a campaign error or delegates to the live ball/shield diagnostics.
  (define (refresh-bonus-labels!)
    (cond
      [(fight-error-ref)
       (set-diagnostic-lines! tick-label (format "CAMPAIGN stopped~n~s~nR: retry" (fight-error-ref)))
       (for ([labels (in-list (list shield-label ball-label background-label))])
         (set-diagnostic-lines! labels ""))]
      [else (refresh-bonus-detail!)]))

  ; refresh-bomb-labels! : -> void?
  ;   Displays bomb phase, spawn counters, live object motion/fuse data and collision-mask generation.
  (define (refresh-bomb-labels!)
    (define s (bomb-current-ref))
    (define live
      (and s
           (for/sum ([slot (in-vector (bomb-session-slots s))])
                    (if (positive? (ball-flags (bomb-slot-motion slot))) 1 0))))
    (set-diagnostic-lines!
     tick-label
     (if s
         (format
          "BOMB BONUS~a~nPhase: ~a  Hold: ~a~nPAL service: ~a~nDifficulty: ~a~nB\
orn: ~a / 32~nObserved active: ~a~nLive flags: ~a / 10~nKicks: ~a  Poi\
nts: ~a~nHit: ~a  Complete: ~a~nAudio: ~a"
          (if (paused?-ref) " (PAUSED)" "")
          (bomb-session-phase s)
          (bomb-session-hold s)
          (bomb-session-tick s)
          (bomb-session-difficulty s)
          (bomb-session-spawned s)
          (bomb-session-active-count s)
          live
          (bomb-session-kicks s)
          (bomb-session-points s)
          (bomb-session-hit? s)
          (bomb-session-complete? s)
          (audio-status))
         (format "BOMB stopped~n~a~nR: retry" (fight-error-ref))))
    (when s
      (define slot-index
        (for/first ([slot (in-vector (bomb-session-slots s))]
                    [index (in-naturals)]
                    #:when (positive? (ball-flags (bomb-slot-motion slot))))
          index))
      (define data (bomb-diagnostics s))
      (set-diagnostic-lines!
       ball-label
       (if slot-index
           (let* ([slot (vector-ref (bomb-session-slots s) slot-index)]
                  [b (bomb-slot-motion slot)])
             (format
              "OBJECT ~a~nState: ~a  Flags: $~x~nX: $~x  Y: $~x~nVX: ~a  VY: ~a~nFus\
e: ~a  Wait: ~a~nSpawn interval: ~a~nCountdown: ~a~nWait base: ~a~nMas\
k generation: ~a"
              slot-index
              (bomb-slot-state slot)
              (ball-flags b)
              (ball-x b)
              (ball-y b)
              (ball-vx b)
              (ball-vy b)
              (bomb-slot-fuse slot)
              (bomb-slot-wait slot)
              (list-ref data 5)
              (list-ref data 6)
              (list-ref data 7)
              (bomb-contacts-generation (bomb-session-contacts s))))
           (format
            "NO ACTIVE OBJECT~nSpawn interval: ~a~nCountdown: ~a~nWait base: ~a~nM\
ask generation: ~a"
            (list-ref data 5)
            (list-ref data 6)
            (list-ref data 7)
            (bomb-contacts-generation (bomb-session-contacts s))))))
    (for ([labels
           (in-list
            (list shield-label background-label periscope-capture-label ambient-capture-label))])
      (set-diagnostic-lines! labels "")))

  ; refresh-bonus-detail! : -> void?
  ;   Displays ball physics, shield/fighter placement, collision options, scenery state and capture
  ;   progress.
  (define (refresh-bonus-detail!)
    (when tick-label
      (set-diagnostic-lines!
       tick-label
       (format
        "PAL tick: ~a\n~a\nSpawned: ~a / 64\nLive: ~a / 4\nNext speed (8.8 hex\
): $~a\nGravity: ~a / 256\nShield deflections: ~a\nBonus score: ~a pts\
\nAudio: ~a\nMode: ~a"
        (world-frame (simulation-ref))
        (if (campaign-ref)
            (format "Round ~a   ~a   Difficulty ~a"
                    (bcd->integer (campaign-round-number (campaign-ref)))
                    (if (eqv? (campaign-participant (campaign-ref)) 1) "Red" "White")
                    (campaign-ball-difficulty (campaign-ref)))
            (format "Elapsed: ~a s" (real->decimal-string (/ (world-frame (simulation-ref)) 50.0) 2)))
        (world-spawned (simulation-ref))
        (length (world-snapshot (simulation-ref)))
        (number->string (world-speed (simulation-ref)) 16)
        (world-gravity (simulation-ref))
        (bonus-score-deflections (progress-ref))
        (bonus-score-points (progress-ref))
        (audio-status)
        (cond
          [(failed?-ref) "rendering failed"]
          [(paused?-ref) "PAUSED"]
          [(campaign-ref)
           (if (eq? (campaign-phase (campaign-ref)) 'bonus-play)
               (bonus-session-phase (session-ref))
               (format "~a (~a ticks left)"
                       (campaign-phase (campaign-ref))
                       (campaign-hold (campaign-ref))))]
          [(and (world-hit? (simulation-ref)) (bonus-finished? (session-ref)))
           "ROUND OVER (HIT) — press R"]
          [(world-hit? (simulation-ref)) "HIT — remaining objects in play"]
          [(bonus-score-survival-awarded? (progress-ref)) "SURVIVED! +5000 points"]
          [(bonus-finished? (session-ref)) "FINISHED"]
          [else "RUNNING"]))))
    (when shield-label
      (define defender (bonus-session-defender (session-ref)))
      (define fighter (bonus-fighter (session-ref)))
      (define shield (bonus-shield (session-ref)))
      (set-diagnostic-lines!
       shield-label
       (format
        "SHIELD & FIGHTER\nPose: ~a / 6\nShield view: ~a\nShield screen: ~a\nF\
ighter frame: ~a\nMirrored: ~a\nPixel collisions: ~a\nFighter hits: ~a\
"
        (shield-state defender)
        (if shield
            (vector-ref '#("left side" "front" "right side") (shield-placement-view shield))
            "gone")
        (if shield
            (format "(~a, ~a)" (shield-placement-x shield) (shield-placement-y shield))
            "-")
        (fighter-placement-pose fighter)
        (if (fighter-placement-mirrored? fighter) "yes" "no")
        (if (or (campaign-ref) (collisions?-ref)) "on (retail 1-bit model)" "off")
        (if (or (campaign-ref) (player-hit?-ref)) "on (scene masks provisional)" "off"))))
    (when ball-label
      (define b (vector-ref (world-balls (simulation-ref)) (selected-slot-ref)))
      (set-diagnostic-lines!
       ball-label
       (if b
           (format
            "SLOT ~a\nPosition: (~a, ~a)\nX raw: ~a\nY raw: ~a\nVX r\
aw: ~a\nVY raw\
: ~a\nVariant: ~a\nPhase: ~a / 8\nFlags (hex): $~a\nBounces: ~a"
            (selected-slot-ref)
            (ball-screen-x b)
            (ball-screen-y b)
            (ball-x b)
            (ball-y b)
            (ball-vx b)
            (ball-vy b)
            (vector-ref variant-labels (ball-sprite b))
            (ball-phase b)
            (number->string (ball-flags b) 16)
            (ball-bounces b))
           (format "SLOT ~a\nEmpty" (selected-slot-ref)))))
    (when background-label
      (set-diagnostic-lines!
       background-label
       (format
        "BACKGROUND (~a)\nFalling: ~a  Settled: ~a / 30\nWorm: ~a\nPeriscope: \
~a\nRetail ambient: ~a"
        (if (background-animations?-ref) "ON" "OFF")
        (length (background-world-flying (background-state-ref)))
        (length (background-world-grounded (background-state-ref)))
        (if (background-world-worm-x (background-state-ref)) "ACTIVE" "idle")
        (if (periscope-showcase-state-ref)
            "8 RETAIL SCRIPTS"
            (or (background-periscope-frame (background-state-ref)) "idle"))
        (let ([view (ambient-current-view (ambient-state-ref))])
          (if view
              (format "~a / site ~a / pose ~a"
                      (ambient-view-kind view)
                      (ambient-view-location view)
                      (ambient-view-frame view))
              "idle")))))
    (when periscope-capture-label
      (set-diagnostic-lines! periscope-capture-label (periscope-capture-status-ref)))
    (when ambient-capture-label
      (set-diagnostic-lines! ambient-capture-label (ambient-capture-status-ref))))

  ; maybe-refresh-labels! : -> void?
  ;   Refreshes visible diagnostics only after the 250 ms interval has elapsed.
  (define (maybe-refresh-labels!)
    ;; The 50 Hz timer calls this, but GUI diagnostics only update at 4 Hz.
    ;; Explicit user actions still refresh immediately when the window is open.
    (when (and (diagnostics-visible?)
               (>= (- (current-inexact-monotonic-milliseconds) last-diagnostics-refresh-ms)
                   diagnostics-refresh-ms))
      (define began (and (trace-state-ref) (current-inexact-milliseconds)))
      (when (periscope-showcase-state-ref)
        (periscope-capture-status-set! (format "Recording: ~a / ~a (50 Hz)"
                                               (periscope-recorded-count-ref)
                                               periscope-capture-length)))
      (when (ambient-showcase-state-ref)
        (ambient-capture-status-set! (format "Ambient recording: ~a / ~a (50 Hz)"
                                             (ambient-recorded-count-ref)
                                             (ambient-capture-target-ref))))
      (refresh-labels!)
      (when (trace-state-ref)
        (trace-gui-span! (trace-state-ref)
                         'diagnostics-refresh
                         began
                         (current-inexact-milliseconds)))))

  ; debug-window% : (subclass?/c frame%)
  ;   Diagnostics frame that hides on close without shutting down the game.
  (define debug-window%
    (class frame%
      (super-new)
      ;; Closing diagnostics must not close the game or its GPU context.
      ;; The F1 key in the game canvas reopens this window.
      (define/augment (on-close) (send this show #f))))

  ; open-diagnostics-window! : -> void?
  ;   Builds the controls and fixed-size text blocks, wiring their callbacks to the application
  ;   subsystems.
  (define (open-diagnostics-window!)
    (set! debug-window
          (new debug-window% [label "IK+ — Diagnostics and controls"] [width 390] [height 850]))
    (define side
      (new vertical-panel% [parent debug-window] [style '(vscroll)] [alignment '(center top)]))
    (set!
     pause-button
     (new button% [parent side] [label "Pause"] [callback (lambda (_button _event) (toggle-pause!))]))
    (set! pause-effects-control
          (new check-box%
               [parent side]
               [label "Pause pose effects (S)"]
               [value #f]
               [callback
                (lambda (box _event)
                  (when (and (fight-ref)
                             (fight-pause-active? (fight-ref))
                             (not (eq? (send box get-value) (fight-pause-effects? (fight-ref)))))
                    (fight-toggle-pause-effects! (fight-ref))))]))
    (new button%
         [parent side]
         [label "Step one 50 Hz tick (N)"]
         [callback (lambda (_button _event) (advance-one!))])
    (set! restart-button
          (new button%
               [parent side]
               [label "Restart (R)"]
               [callback (lambda (_button _event) (restart!))]))
    (set! fps-control
          (new check-box%
               [parent side]
               [label "Show FPS counter (F)"]
               [value (fps-visible?-ref)]
               [callback (lambda (box _event) (set-fps-visible! (send box get-value)))]))
    (new button%
         [parent side]
         [label "Toggle sound (M)"]
         [callback (lambda (_button _event) (toggle-sounds!))])
    (new button%
         [parent side]
         [label "Toggle music (F3)"]
         [callback (lambda (_button _event) (toggle-music!))])
    (set! bonus-controls-panel
          (new vertical-panel% [parent side] [alignment '(center top)] [stretchable-height #f]))
    (set! selection-box-control
          (new check-box%
               [parent bonus-controls-panel]
               [label "Selected ball outline (O)"]
               [value (selection-box?-ref)]
               [callback (lambda (box _event) (set-selection-box! (send box get-value)))]))
    (set! background-animation-control
          (new check-box%
               [parent bonus-controls-panel]
               [label "Background animations (experimental)"]
               [value (background-animations?-ref)]
               [callback (lambda (box _event) (set-background-animations! (send box get-value)))]))
    (new button%
         [parent bonus-controls-panel]
         [label "Toggle scenery (B)"]
         [callback (lambda (_button _event) (toggle-scenery!))])
    (set! practice-controls-panel
          (new vertical-panel%
               [parent bonus-controls-panel]
               [alignment '(center top)]
               [stretchable-height #f]))
    (new button%
         [parent practice-controls-panel]
         [label "Advance to next spawn (S)"]
         [callback (lambda (_button _event) (next-spawn!))])
    (set! periscope-button
          (new button%
               [parent practice-controls-panel]
               [label "Show all periscopes + record 512 frames"]
               [callback (lambda (_button _event) (preview-periscope!))]))
    (set! ambient-button
          (new button%
               [parent practice-controls-panel]
               [label "Show all fish/spiders/crawlers + record 1024 frames"]
               [callback (lambda (_button _event) (preview-ambient!))]))
    (set! bird-button
          (new button%
               [parent practice-controls-panel]
               [label "Show all retail birds + record 1024 frames"]
               [callback (lambda (_button _event) (preview-ambient! #t))]))
    (set! pacman-button
          (new button%
               [parent practice-controls-panel]
               [label "Show all retail Pac-Man paths + record 256 frames"]
               [callback (lambda (_button _event) (preview-ambient! #f #t))]))
    (set! leaf-button
          (new button%
               [parent practice-controls-panel]
               [label "Leaf-eating crawler + record 768 frames"]
               [callback (lambda (_button _event) (preview-ambient! #f #f #t))]))
    (new button%
         [parent practice-controls-panel]
         [label "Retail crawler eating a leaf pile (site 3)"]
         [callback (lambda (_button _event) (preview-retail-leaf-eater!))])
    (new button%
         [parent practice-controls-panel]
         [label "Legacy larger caterpillar hypothesis (\
unverified)"]
         [callback (lambda (_button _event) (preview-worm!))])
    (new button%
         [parent practice-controls-panel]
         [label "Retail jumping fish (20 poses)"]
         [callback
          (lambda (_button _event)
            (scenery-force-preview! (scenery-state-ref) 'fish)
            (set-background-animations! #t)
            (request-frame!))])
    (new button%
         [parent practice-controls-panel]
         [label "Retail lowering spider (raster masks)"]
         [callback
          (lambda (_button _event)
            (scenery-force-preview! (scenery-state-ref) 'spider)
            (set-background-animations! #t)
            (request-frame!))])
    (new button%
         [parent practice-controls-panel]
         [label "Retail tiny crawler (12 poses)"]
         [callback
          (lambda (_button _event)
            (scenery-force-preview! (scenery-state-ref) 'crawler)
            (set-background-animations! #t)
            (request-frame!))])
    (new button%
         [parent practice-controls-panel]
         [label "Retail flying bird (5-row masks)"]
         [callback
          (lambda (_button _event)
            (scenery-force-preview! (scenery-state-ref) 'bird)
            (set-background-animations! #t)
            (request-frame!))])
    (new button%
         [parent practice-controls-panel]
         [label "Retail Pac-Man (8-row sprite)"]
         [callback
          (lambda (_button _event)
            (scenery-force-preview! (scenery-state-ref) 'visitor)
            (set-background-animations! #t)
            (request-frame!))])
    (new button%
         [parent practice-controls-panel]
         [label "Toggle retail bitplane collisions (C)"]
         [callback (lambda (_button _event) (toggle-collisions!))])
    (new button%
         [parent practice-controls-panel]
         [label "Toggle fighter hit detection (H)"]
         [callback (lambda (_button _event) (toggle-player-hit!))])
    (new button%
         [parent practice-controls-panel]
         [label "Inject deflection — DEBUG (D)"]
         [callback (lambda (_button _event) (deflect-selected!))])
    (when (or event-trace-path audio-trace-path)
      (new button%
           [parent side]
           [label "Save active event trace (L)"]
           [callback (lambda (_button _event) (save-event-trace!))]))
    (new button% [parent side] [label "Close"] [callback (lambda (_button _event) (close-window!))])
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
    (update-scene-controls!))

  ; pause-button-ref : -> (or/c #f (is-a?/c button%))
  ;   Returns the diagnostics button whose label alternates between Pause and Resume.
  (define (pause-button-ref)
    pause-button)

  ; selection-box-control-ref : -> (or/c #f (is-a?/c check-box%))
  ;   Returns the diagnostics checkbox for the selected-ball outline.
  (define (selection-box-control-ref)
    selection-box-control)

  ; fps-control-ref : -> (or/c #f (is-a?/c check-box%))
  ;   Returns the diagnostics checkbox for the FPS overlay.
  (define (fps-control-ref)
    fps-control)

  ; background-animation-control-ref : -> (or/c #f (is-a?/c check-box%))
  ;   Returns the diagnostics checkbox enabling animated scenery.
  (define (background-animation-control-ref)
    background-animation-control)

  ; periscope-button-ref : -> (or/c #f (is-a?/c button%))
  ;   Returns the diagnostics button that starts the periscope capture.
  (define (periscope-button-ref)
    periscope-button)

  ; ambient-button-ref : -> (or/c #f (is-a?/c button%))
  ;   Returns the diagnostics button that starts the ambient-animation capture.
  (define (ambient-button-ref)
    ambient-button)

  ; bird-button-ref : -> (or/c #f (is-a?/c button%))
  ;   Returns the diagnostics button that starts the bird capture.
  (define (bird-button-ref)
    bird-button)

  ; pacman-button-ref : -> (or/c #f (is-a?/c button%))
  ;   Returns the diagnostics button that starts the Pac-Man capture.
  (define (pacman-button-ref)
    pacman-button)

  ; leaf-button-ref : -> (or/c #f (is-a?/c button%))
  ;   Returns the diagnostics button that starts the leaf-eater capture.
  (define (leaf-button-ref)
    leaf-button)

  ; debug-window-ref : -> (or/c #f (is-a?/c frame%))
  ;   Returns the optional diagnostics window, separate from the game window.
  (define (debug-window-ref)
    debug-window)

  (diagnostics-window ambient-button-ref
                      assigned-source-name
                      background-animation-control-ref
                      bird-button-ref
                      controller-action-available?
                      debug-window-ref
                      fps-control-ref
                      leaf-button-ref
                      maybe-refresh-labels!
                      open-diagnostics-window!
                      pacman-button-ref
                      pause-button-ref
                      periscope-button-ref
                      refresh-labels!
                      selection-box-control-ref
                      update-scene-controls!))
