#lang racket

;;; Diagnostics / Window
;; Owns the optional diagnostics window and throttles its labels to 250 ms.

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
         (only-in "../fight/state.rkt" fight-state-tick fight-state-master set-fight-state-master!
                  fight-display fight-display-hud fight-hud fight-hud-phase fight-hud-scores)
         "../scenery/background.rkt"
         "../scenery/ambient.rkt"
         "../scenery/session.rkt"
         "../bonus/ball/world.rkt"
         "../bonus/ball/score.rkt"
         "../bonus/ball/session.rkt"
         "../bonus/ball/shield.rkt")
(require racket/unit
         "constants.rkt"
         "captures/config.rkt"
         "../app/interfaces.rkt"
         "../app/state-link.rkt")

(provide diagnostics@)

; diagnostics@ : unit?
;   Owns diagnostics state and callbacks for one application instance.
(define-unit diagnostics@
  (import configuration^ ambient^ audio^ input^ lifecycle^ pause^ periscope^ presenter^
          scenery^ scenes^ scores^ theme^ timing^ trace^ window^)
  (export diagnostics^)

  ; ambient-capture-status : syntax
  ;   Reads and writes ambient capture status through its owning component; introduces no copied
  ;   state.
  (define-state-link ambient-capture-status ambient-capture-status-ref ambient-capture-status-set!)

  ; ambient-capture-target : syntax
  ;   Reads and writes ambient capture target through its owning component; introduces no copied
  ;   state.
  (define-state-link ambient-capture-target ambient-capture-target-ref ambient-capture-target-set!)

  ; ambient-recorded-count : syntax
  ;   Reads and writes ambient recorded count through its owning component; introduces no copied
  ;   state.
  (define-state-link ambient-recorded-count ambient-recorded-count-ref ambient-recorded-count-set!)

  ; ambient-showcase-state : syntax
  ;   Reads and writes ambient showcase state through its owning component; introduces no copied
  ;   state.
  (define-state-link ambient-showcase-state ambient-showcase-state-ref ambient-showcase-state-set!)

  ; ambient-state : syntax
  ;   Reads and writes ambient state through its owning component; introduces no copied state.
  (define-state-link ambient-state ambient-state-ref ambient-state-set!)

  ; attract : syntax
  ;   Reads and writes attract through its owning component; introduces no copied state.
  (define-state-link attract attract-ref attract-set!)

  ; attract-error : syntax
  ;   Reads and writes attract error through its owning component; introduces no copied state.
  (define-state-link attract-error attract-error-ref attract-error-set!)

  ; background-animations? : syntax
  ;   Reads and writes background animations through its owning component; introduces no copied
  ;   state.
  (define-state-link background-animations? background-animations?-ref background-animations?-set!)

  ; background-state : syntax
  ;   Reads and writes background state through its owning component; introduces no copied state.
  (define-state-link background-state background-state-ref background-state-set!)

  ; bomb-current : syntax
  ;   Reads and writes bomb current through its owning component; introduces no copied state.
  (define-state-link bomb-current bomb-current-ref bomb-current-set!)

  ; callback-rate : syntax
  ;   Reads and writes callback rate through its owning component; introduces no copied state.
  (define-state-link callback-rate callback-rate-ref callback-rate-set!)

  ; campaign : syntax
  ;   Reads and writes campaign through its owning component; introduces no copied state.
  (define-state-link campaign campaign-ref campaign-set!)

  ; catch-up-bursts : syntax
  ;   Reads and writes catch up bursts through its owning component; introduces no copied state.
  (define-state-link catch-up-bursts catch-up-bursts-ref catch-up-bursts-set!)

  ; christmas : syntax
  ;   Reads and writes christmas through its owning component; introduces no copied state.
  (define-state-link christmas christmas-ref christmas-set!)

  ; collisions? : syntax
  ;   Reads and writes collisions through its owning component; introduces no copied state.
  (define-state-link collisions? collisions?-ref collisions?-set!)

  ; current-scale : syntax
  ;   Reads and writes current scale through its owning component; introduces no copied state.
  (define-state-link current-scale current-scale-ref current-scale-set!)

  ; effects : syntax
  ;   Reads and writes effects through its owning component; introduces no copied state.
  (define-state-link effects effects-ref effects-set!)

  ; eventspace : syntax
  ;   Reads and writes eventspace through its owning component; introduces no copied state.
  (define-state-link eventspace eventspace-ref eventspace-set!)

  ; extra-catch-up-ticks : syntax
  ;   Reads and writes extra catch up ticks through its owning component; introduces no copied
  ;   state.
  (define-state-link extra-catch-up-ticks extra-catch-up-ticks-ref extra-catch-up-ticks-set!)

  ; failed? : syntax
  ;   Reads and writes failed through its owning component; introduces no copied state.
  (define-state-link failed? failed?-ref failed?-set!)

  ; fight : syntax
  ;   Reads and writes fight through its owning component; introduces no copied state.
  (define-state-link fight fight-ref fight-set!)

  ; fight-error : syntax
  ;   Reads and writes fight error through its owning component; introduces no copied state.
  (define-state-link fight-error fight-error-ref fight-error-set!)

  ; fps-visible? : syntax
  ;   Reads and writes fps visible through its owning component; introduces no copied state.
  (define-state-link fps-visible? fps-visible?-ref fps-visible?-set!)

  ; frame-gap-count : syntax
  ;   Reads and writes frame gap count through its owning component; introduces no copied state.
  (define-state-link frame-gap-count frame-gap-count-ref frame-gap-count-set!)

  ; gc-baseline-ms : syntax
  ;   Reads and writes gc baseline ms through its owning component; introduces no copied state.
  (define-state-link gc-baseline-ms gc-baseline-ms-ref gc-baseline-ms-set!)

  ; gpu? : syntax
  ;   Reads and writes gpu through its owning component; introduces no copied state.
  (define-state-link gpu? gpu?-ref gpu?-set!)

  ; input : syntax
  ;   Reads and writes input through its owning component; introduces no copied state.
  (define-state-link input input-ref input-set!)

  ; last-render-ms : syntax
  ;   Reads and writes last render ms through its owning component; introduces no copied state.
  (define-state-link last-render-ms last-render-ms-ref last-render-ms-set!)

  ; long-gaps-with-gc : syntax
  ;   Reads and writes long gaps with gc through its owning component; introduces no copied state.
  (define-state-link long-gaps-with-gc long-gaps-with-gc-ref long-gaps-with-gc-set!)

  ; match-sources : syntax
  ;   Reads and writes match sources through its owning component; introduces no copied state.
  (define-state-link match-sources match-sources-ref match-sources-set!)

  ; max-timer-gap-ms : syntax
  ;   Reads and writes max timer gap ms through its owning component; introduces no copied state.
  (define-state-link max-timer-gap-ms max-timer-gap-ms-ref max-timer-gap-ms-set!)

  ; pad : syntax
  ;   Reads and writes pad through its owning component; introduces no copied state.
  (define-state-link pad pad-ref pad-set!)

  ; pause-control : syntax
  ;   Reads and writes pause control through its owning component; introduces no copied state.
  (define-state-link pause-control pause-control-ref pause-control-set!)

  ; paused? : syntax
  ;   Reads and writes paused through its owning component; introduces no copied state.
  (define-state-link paused? paused?-ref paused?-set!)

  ; periscope-capture-status : syntax
  ;   Reads and writes periscope capture status through its owning component; introduces no copied
  ;   state.
  (define-state-link periscope-capture-status periscope-capture-status-ref
    periscope-capture-status-set!)

  ; periscope-recorded-count : syntax
  ;   Reads and writes periscope recorded count through its owning component; introduces no copied
  ;   state.
  (define-state-link periscope-recorded-count periscope-recorded-count-ref
    periscope-recorded-count-set!)

  ; periscope-showcase-state : syntax
  ;   Reads and writes periscope showcase state through its owning component; introduces no copied
  ;   state.
  (define-state-link periscope-showcase-state periscope-showcase-state-ref
    periscope-showcase-state-set!)

  ; player-count : syntax
  ;   Reads and writes player count through its owning component; introduces no copied state.
  (define-state-link player-count player-count-ref player-count-set!)

  ; player-hit? : syntax
  ;   Reads and writes player hit through its owning component; introduces no copied state.
  (define-state-link player-hit? player-hit?-ref player-hit?-set!)

  ; progress : syntax
  ;   Reads and writes progress through its owning component; introduces no copied state.
  (define-state-link progress progress-ref progress-set!)

  ; scene : syntax
  ;   Reads and writes scene through its owning component; introduces no copied state.
  (define-state-link scene scene-ref scene-set!)

  ; scenery-state : syntax
  ;   Reads and writes scenery state through its owning component; introduces no copied state.
  (define-state-link scenery-state scenery-state-ref scenery-state-set!)

  ; scenery? : syntax
  ;   Reads and writes scenery through its owning component; introduces no copied state.
  (define-state-link scenery? scenery?-ref scenery?-set!)

  ; score-error : syntax
  ;   Reads and writes score error through its owning component; introduces no copied state.
  (define-state-link score-error score-error-ref score-error-set!)

  ; score-origin : syntax
  ;   Reads and writes score origin through its owning component; introduces no copied state.
  (define-state-link score-origin score-origin-ref score-origin-set!)

  ; score-session : syntax
  ;   Reads and writes score session through its owning component; introduces no copied state.
  (define-state-link score-session score-session-ref score-session-set!)

  ; selected-slot : syntax
  ;   Reads and writes selected slot through its owning component; introduces no copied state.
  (define-state-link selected-slot selected-slot-ref selected-slot-set!)

  ; selection-box? : syntax
  ;   Reads and writes selection box through its owning component; introduces no copied state.
  (define-state-link selection-box? selection-box?-ref selection-box?-set!)

  ; session : syntax
  ;   Reads and writes session through its owning component; introduces no copied state.
  (define-state-link session session-ref session-set!)

  ; setup : syntax
  ;   Reads and writes setup through its owning component; introduces no copied state.
  (define-state-link setup setup-ref setup-set!)

  ; simulation : syntax
  ;   Reads and writes simulation through its owning component; introduces no copied state.
  (define-state-link simulation simulation-ref simulation-set!)

  ; solo-pad : syntax
  ;   Reads and writes solo pad through its owning component; introduces no copied state.
  (define-state-link solo-pad solo-pad-ref solo-pad-set!)

  ; title : syntax
  ;   Reads and writes title through its owning component; introduces no copied state.
  (define-state-link title title-ref title-set!)

  ; trace-state : syntax
  ;   Reads and writes trace state through its owning component; introduces no copied state.
  (define-state-link trace-state trace-state-ref trace-state-set!)

  ; view : syntax
  ;   Reads and writes view through its owning component; introduces no copied state.
  (define-state-link view view-ref view-set!)

  ; window : syntax
  ;   Reads and writes window through its owning component; introduces no copied state.
  (define-state-link window window-ref window-set!)

  ; pause-button : any/c
  ;   Initializes pause button before this component begins servicing events.
  (define pause-button #f)

  ; pause-effects-control : any/c
  ;   Initializes pause effects control before this component begins servicing events.
  (define pause-effects-control #f)

  ; restart-button : any/c
  ;   Initializes restart button before this component begins servicing events.
  (define restart-button #f)

  ; bonus-controls-panel : any/c
  ;   Initializes bonus controls panel before this component begins servicing events.
  (define bonus-controls-panel #f)

  ; practice-controls-panel : any/c
  ;   Initializes practice controls panel before this component begins servicing events.
  (define practice-controls-panel #f)

  ; selection-box-control : any/c
  ;   Initializes selection box control before this component begins servicing events.
  (define selection-box-control #f)

  ; fps-control : any/c
  ;   Initializes fps control before this component begins servicing events.
  (define fps-control #f)

  ; background-animation-control : any/c
  ;   Initializes background animation control before this component begins servicing events.
  (define background-animation-control #f)

  ; tick-label : any/c
  ;   Initializes tick label before this component begins servicing events.
  (define tick-label #f)

  ; ball-label : any/c
  ;   Initializes ball label before this component begins servicing events.
  (define ball-label #f)

  ; shield-label : any/c
  ;   Initializes shield label before this component begins servicing events.
  (define shield-label #f)

  ; help-label : any/c
  ;   Initializes help label before this component begins servicing events.
  (define help-label #f)

  ; controller-label : any/c
  ;   Initializes controller label before this component begins servicing events.
  (define controller-label #f)

  ; controller-help-label : any/c
  ;   Initializes controller help label before this component begins servicing events.
  (define controller-help-label #f)

  ; background-label : any/c
  ;   Initializes background label before this component begins servicing events.
  (define background-label #f)

  ; scenery-label : any/c
  ;   Initializes scenery label before this component begins servicing events.
  (define scenery-label #f)

  ; periscope-capture-label : any/c
  ;   Initializes periscope capture label before this component begins servicing events.
  (define periscope-capture-label #f)

  ; periscope-button : any/c
  ;   Initializes periscope button before this component begins servicing events.
  (define periscope-button #f)

  ; ambient-capture-label : any/c
  ;   Initializes ambient capture label before this component begins servicing events.
  (define ambient-capture-label #f)

  ; ambient-button : any/c
  ;   Initializes ambient button before this component begins servicing events.
  (define ambient-button #f)

  ; bird-button : any/c
  ;   Initializes bird button before this component begins servicing events.
  (define bird-button #f)

  ; pacman-button : any/c
  ;   Initializes pacman button before this component begins servicing events.
  (define pacman-button #f)

  ; leaf-button : any/c
  ;   Initializes leaf button before this component begins servicing events.
  (define leaf-button #f)

  ; perf-label : any/c
  ;   Initializes perf label before this component begins servicing events.
  (define perf-label #f)

  ; debug-window : any/c
  ;   Initializes debug window before this component begins servicing events.
  (define debug-window #f)

  ; last-diagnostics-refresh-ms : any/c
  ;   Holds last diagnostics refresh ms for the operations in this module.
  (define last-diagnostics-refresh-ms -inf.0)

  ; make-diagnostic-lines : any/c any/c -> vector?
  ;   Creates diagnostic lines for the supplied arguments.
  (define (make-diagnostic-lines parent count)
    (for/vector ([_ (in-range count)])
      (new message% [parent parent] [label " "] [auto-resize #t])))

  ; set-diagnostic-lines! : any/c any/c -> void?
  ;   Updates diagnostic lines in the supplied mutable state.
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

  ; diagnostics-visible? : -> any/c
  ;   Tests whether diagnostics visible holds for the supplied state.
  (define (diagnostics-visible?)
    (and debug-window (send debug-window is-shown?)))

  ; update-scene-controls! : -> any/c
  ;   Updates scene controls in the component-owned state.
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
        "LEFT/RIGHT: player count\nENTER/SPACE or click: select\nB: ball-and-s\
hield practice\nO: bomb practice  H: Top 50\nP: pause  N: step when pa\
used\nR: restart title  Esc: back or quit\nF: FPS  F1: diagnostics\nM:\
 audio  F3: music  L: save trace"]
       [(highscores)
        (if (eq? score-origin 'attract)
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
        (if campaign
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
  ;   Returns attract status for the supplied state or lookup arguments.
  (define (attract-status)
    (format "Idle loop: ~a / generation ~a\nCycles: ~a   Seed: $~x"
            (attract-session-phase attract) (attract-session-generation attract)
            (attract-session-cycles attract) (attract-session-seed attract)))

  ; refresh-title-labels! : -> void?
  ;   Applies refresh title labels to the component-owned state.
  (define (refresh-title-labels!)
    (set-diagnostic-lines!
     tick-label
     (format
      "TITLE~a\nStage ~a: ~a\nStage tick: ~a\nPAL services: ~a\nPreview frames: ~a\nAudio: ~a\n~a~a"
      (if paused? " (PAUSED)" "")
      (title-state-stage title) (title-stage-name title)
      (title-state-tick title) (title-state-service-count title)
      (title-state-preview-frame title) (audio-status) (attract-status)
      (if attract-error (format "\nDemo unavailable. R to retry.\n~s" attract-error) "")))
    (for ([labels (in-list (list shield-label ball-label background-label
                                 periscope-capture-label ambient-capture-label))])
      (set-diagnostic-lines! labels "")))

  ; refresh-labels! : -> void?
  ;   Updates visible diagnostic text from current state without advancing the simulation.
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
       (format
        "SCENERY  event ~a / tick ~a / draws ~a~nMaster ~a  Mode ~a  Border ~a\
~nRequests ~a~nPause ~a"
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
                                 (format
                                  "RENDERER\n~a / ~a\nNative: 320 x 200\nScale: ~ax\nCallb\
ack: ~a ms\nCa\
llbacks/s: ~a\nGap samples: ~a / 256\nGap p95: ~a ms\nGap max: ~a ms\n\
Timer gap max: ~a ms\nCatch-up ticks: ~a (~a bursts)\nGC CPU since R: \
~a ms\nLong gaps + GC: ~a\nChristmas: ~a  Weather: ~a"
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

  ; controller-action-available? : any/c -> any/c
  ;   Tests whether controller action available holds for the supplied state.
  (define (controller-action-available? accessor)
    (and pad
         (for/or ([sample (in-list (controller-samples pad))]
                  #:when (or (title-scene?) (attract-playback?)
                             (if match-sources (source-slot match-sources
                                                            (controller-sample-id sample))
                                 (eqv? (controller-sample-id sample) solo-pad))))
           (pad-pressed? (controller-sample-available sample)
                         (accessor (controller-sample-profile sample))))))

  ; assigned-source-name : any/c -> any/c
  ;   Returns assigned source name for the supplied state or lookup arguments.
  (define (assigned-source-name source)
    (cond [(eq? source 'keyboard) "Keyboard"]
          [(pad-sample source) => (lambda (sample) (controller-device-name
                                                    (controller-sample-device sample)))]
          [else "Controller"]))

  ; refresh-controller-labels! : -> void?
  ;   Applies refresh controller labels to the component-owned state.
  (define (refresh-controller-labels!)
    (when (and pad controller-label controller-help-label)
      (define state (controller-state pad))
      (define inventory (controller-inventory pad))
      (set-diagnostic-lines!
       controller-label
       (string-join
        (cons (format "SDL ~a  /  ~a mapped  /  poll ~a ms" state (length
                                                                   (controller-samples pad))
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
                                   (pad-buttons (controller-sample-buttons sample))
                                   "release controls"))]
                      [source (format "P~a  ~a" (add1 slot) (assigned-source-name source))]
                      [else (format "P~a  ~a" (add1 slot) (if setup "waiting to join"
                                                              "disconnected"))])))
        "\n"))
      (set-diagnostic-lines!
       controller-help-label
       (if (pair? (controller-samples pad))
           (string-join
            (filter values
                    (list
                     (cond [(attract-playback?)
                            (if (highscore-scene?) "D-pad: scroll  A/B: start game"
                                "A/B: start game")]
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

  ; refresh-fight-labels! : -> any/c
  ;   Applies refresh fight labels to the component-owned state.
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
       (match-define (list tick phase frame wait round time slots)
         (fight-session-diagnostics fight))
       (set-diagnostic-lines!
        tick-label
        (format
         "~a~a (~a)~nPAL service: ~a~nPublished frame byte: ~a~nService ticks s\
ince swap: ~a~nRound ~a   Time ~a~nSpeed: ~a / 4~nAudio: ~a~a"
         (if (demo-scene?) "DEMO" "FIGHT") (if paused? " (PAUSED)" "") phase tick
         frame wait
         (bcd->integer round) (bcd->integer time) (fight-speed fight) (audio-status)
         (if (demo-scene?) (string-append "\n" (attract-status)) "")))
       (set-diagnostic-lines!
        shield-label
        (string-join
         (for/list ([s (in-list slots)])
           (match-define (list slot request move pose x facing hold hit wait points score) s)
           (format
            "~a   ~a pips   ~a score~n  req $~x move $~x pose $~x   X ~a / facing \
~a~n  hold ~a recovery ~a + ~a"
            (vector-ref '#("White" "Red" "Blue") slot) points (bcd->integer score)
            request move pose x facing hold hit wait))
         "\n"))
       (define hit (fight-last-contact fight))
       (set-diagnostic-lines!
        ball-label
        (if hit
            (format
             "LAST CONTACT~nAttacker ~a to target ~a   Class ~a~nAttack ~a, lane ~a\
, geometry ~a   Reach ~a / ~a"
             (fight-contact-attacker hit) (fight-contact-target hit)
             (fight-contact-class hit)
             (fight-contact-attack-index hit) (fight-contact-lane hit)
             (fight-contact-geometry hit)
             (fight-contact-delta hit) (fight-contact-width hit))
            ""))]))

  ; refresh-bonus-labels! : -> any/c
  ;   Applies refresh bonus labels to the component-owned state.
  (define (refresh-bonus-labels!)
    (cond [fight-error
           (set-diagnostic-lines! tick-label (format "CAMPAIGN stopped~n~s~nR: retry"
                                                     fight-error))
           (for ([labels (in-list (list shield-label ball-label background-label))])
             (set-diagnostic-lines! labels ""))]
          [else (refresh-bonus-detail!)]))

  ; refresh-bomb-labels! : -> void?
  ;   Applies refresh bomb labels to the component-owned state.
  (define (refresh-bomb-labels!)
    (define s bomb-current)
    (define live
      (and s (for/sum ([slot (in-vector (bomb-session-slots s))])
               (if (positive? (ball-flags (bomb-slot-motion slot))) 1 0))))
    (set-diagnostic-lines!
     tick-label
     (if s
         (format
          "BOMB BONUS~a~nPhase: ~a  Hold: ~a~nPAL service: ~a~nDifficulty: ~a~nB\
orn: ~a / 32~nObserved active: ~a~nLive flags: ~a / 10~nKicks: ~a  Poi\
nts: ~a~nHit: ~a  Complete: ~a~nAudio: ~a"
          (if paused? " (PAUSED)" "") (bomb-session-phase s) (bomb-session-hold s)
          (bomb-session-tick s) (bomb-session-difficulty s)
          (bomb-session-spawned s) (bomb-session-active-count s) live
          (bomb-session-kicks s) (bomb-session-points s)
          (bomb-session-hit? s) (bomb-session-complete? s) (audio-status))
         (format "BOMB stopped~n~a~nR: retry" fight-error)))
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
              slot-index (bomb-slot-state slot) (ball-flags b)
              (ball-x b) (ball-y b) (ball-vx b) (ball-vy b)
              (bomb-slot-fuse slot) (bomb-slot-wait slot)
              (list-ref data 5) (list-ref data 6) (list-ref data 7)
              (bomb-contacts-generation (bomb-session-contacts s))))
           (format
            "NO ACTIVE OBJECT~nSpawn interval: ~a~nCountdown: ~a~nWait base: ~a~nM\
ask generation: ~a"
            (list-ref data 5) (list-ref data 6) (list-ref data 7)
            (bomb-contacts-generation (bomb-session-contacts s))))))
    (for ([labels (in-list (list shield-label background-label
                                 periscope-capture-label ambient-capture-label))])
      (set-diagnostic-lines! labels "")))

  ; refresh-bonus-detail! : -> void?
  ;   Applies refresh bonus detail to the component-owned state.
  (define (refresh-bonus-detail!)
    (when tick-label
      (set-diagnostic-lines! tick-label
                             (format
                              "PAL tick: ~a\n~a\nSpawned: ~a / 64\nLive: ~a / 4\nNext speed (8.8 hex\
): $~a\nGravity: ~a / 256\nShield deflections: ~a\nBonus score: ~a pts\
\nAudio: ~a\nMode: ~a"
                              (world-frame simulation)
                              (if campaign
                                  (format "Round ~a   ~a   Difficulty ~a"
                                          (bcd->integer (campaign-round-number campaign))
                                          (if (eqv? (campaign-participant campaign) 1)
                                              "Red" "White")
                                          (campaign-ball-difficulty campaign))
                                  (format "Elapsed: ~a s"
                                          (real->decimal-string
                                           (/ (world-frame simulation) 50.0) 2)))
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
                                    [(bonus-score-survival-awarded? progress)
                                     "SURVIVED! +5000 points"]
                                    [(bonus-finished? session) "FINISHED"]
                                    [else "RUNNING"]))))
    (when shield-label
      (define defender (bonus-session-defender session))
      (define fighter (bonus-fighter session))
      (define shield (bonus-shield session))
      (set-diagnostic-lines! shield-label
                             (format
                              "SHIELD & FIGHTER\nPose: ~a / 6\nShield view: ~a\nShield screen: ~a\nF\
ighter frame: ~a\nMirrored: ~a\nPixel collisions: ~a\nFighter hits: ~a\
"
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
                                 (format
                                  "SLOT ~a\nPosition: (~a, ~a)\nX raw: ~a\nY raw: ~a\nVX r\
aw: ~a\nVY raw\
: ~a\nVariant: ~a\nPhase: ~a / 8\nFlags (hex): $~a\nBounces: ~a"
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
       (format
        "BACKGROUND (~a)\nFalling: ~a  Settled: ~a / 30\nWorm: ~a\nPeriscope: \
~a\nRetail ambient: ~a"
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

  ; maybe-refresh-labels! : -> void?
  ;   Refreshes visible diagnostics only after the 250 ms interval has elapsed.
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

  ; debug-window% : any/c
  ;   Holds debug window% for the operations in this module.
  (define debug-window%
    (class frame%
      (super-new)
      ;; Closing diagnostics must not close the game or its GPU context.
      ;; The F1 key in the game canvas reopens this window.
      (define/augment (on-close) (send this show #f))))

  ; open-diagnostics-window! : -> any/c
  ;   Applies open diagnostics window to the component-owned state.
  (define (open-diagnostics-window!)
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
                                      (not (eq? (send box get-value)
                                                (fight-pause-effects? fight))))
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
    (new button% [parent practice-controls-panel] [label
                                                   "Retail crawler eating a leaf pile (site 3)"]
         [callback (lambda (_button _event) (preview-retail-leaf-eater!))])
    (new button% [parent practice-controls-panel] [label
                                                   "Legacy larger caterpillar hypothesis (\
unverified)"]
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
    (update-scene-controls!))

  ; pause-button-ref : -> any/c
  ;   Reads the current pause button from this component.
  (define (pause-button-ref) pause-button)

  ; pause-button-set! : any/c -> void?
  ;   Replaces this component’s pause button with the supplied value.
  (define (pause-button-set! value) (set! pause-button value))

  ; selection-box-control-ref : -> any/c
  ;   Reads the current selection box control from this component.
  (define (selection-box-control-ref) selection-box-control)

  ; selection-box-control-set! : any/c -> void?
  ;   Replaces this component’s selection box control with the supplied value.
  (define (selection-box-control-set! value) (set! selection-box-control value))

  ; fps-control-ref : -> any/c
  ;   Reads the current fps control from this component.
  (define (fps-control-ref) fps-control)

  ; fps-control-set! : any/c -> void?
  ;   Replaces this component’s fps control with the supplied value.
  (define (fps-control-set! value) (set! fps-control value))

  ; background-animation-control-ref : -> any/c
  ;   Reads the current background animation control from this component.
  (define (background-animation-control-ref) background-animation-control)

  ; background-animation-control-set! : any/c -> void?
  ;   Replaces this component’s background animation control with the supplied value.
  (define (background-animation-control-set! value) (set! background-animation-control value))

  ; periscope-button-ref : -> any/c
  ;   Reads the current periscope button from this component.
  (define (periscope-button-ref) periscope-button)

  ; periscope-button-set! : any/c -> void?
  ;   Replaces this component’s periscope button with the supplied value.
  (define (periscope-button-set! value) (set! periscope-button value))

  ; ambient-button-ref : -> any/c
  ;   Reads the current ambient button from this component.
  (define (ambient-button-ref) ambient-button)

  ; ambient-button-set! : any/c -> void?
  ;   Replaces this component’s ambient button with the supplied value.
  (define (ambient-button-set! value) (set! ambient-button value))

  ; bird-button-ref : -> any/c
  ;   Reads the current bird button from this component.
  (define (bird-button-ref) bird-button)

  ; bird-button-set! : any/c -> void?
  ;   Replaces this component’s bird button with the supplied value.
  (define (bird-button-set! value) (set! bird-button value))

  ; pacman-button-ref : -> any/c
  ;   Reads the current pacman button from this component.
  (define (pacman-button-ref) pacman-button)

  ; pacman-button-set! : any/c -> void?
  ;   Replaces this component’s pacman button with the supplied value.
  (define (pacman-button-set! value) (set! pacman-button value))

  ; leaf-button-ref : -> any/c
  ;   Reads the current leaf button from this component.
  (define (leaf-button-ref) leaf-button)

  ; leaf-button-set! : any/c -> void?
  ;   Replaces this component’s leaf button with the supplied value.
  (define (leaf-button-set! value) (set! leaf-button value))

  ; debug-window-ref : -> any/c
  ;   Reads the current debug window from this component.
  (define (debug-window-ref) debug-window)

  ; debug-window-set! : any/c -> void?
  ;   Replaces this component’s debug window with the supplied value.
  (define (debug-window-set! value) (set! debug-window value)))
