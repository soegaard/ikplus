#lang racket

;;; Application / Scene Input and Device Recovery

;; Routes keyboard events and polled controllers to the active scene, preserving each human player's
;; device ownership across fights and bonus turns. The exported input@ unit supplies input^ and owns
;; the controller manager, player-input latches and source assignments.
;;
;; A source is the keyboard, an SDL instance ID or #f. Local matches use a per-slot assignment
;; vector; solo play can combine keyboard and a selected pad. Fresh observations drive commands while
;; held controls are sampled later by the service loop. Lost devices clear their assignments and
;; freeze active human play until a neutral replacement explicitly rejoins. Focus changes use the
;; same safety mechanism without stopping titles, demos or captures.
;;
;; open-game-input! and close-controller! manage polling resources. service-controller! dispatches
;; each poll according to title/setup, campaign, scores or attract mode. keyboard-action! handles
;; fresh keys, input-source resolves a slot, and consume-scene-input! prevents held actions leaking
;; across transitions. Recovery helpers choose and reclaim missing slots.

(require "../input/scene-actions.rkt")
(require racket/class
         racket/list
         "../christmas/activation.rkt"
         "../game/pause-control.rkt"
         "../input/actions.rkt"
         "../input/controller.rkt"
         "../input/players.rkt"
         "../title/player-setup.rkt"
         "../fight/session.rkt"
         "../highscore/session.rkt")
(require racket/unit
         "interfaces.rkt"
         "state-link.rkt")

(provide input@)

; input@ : unit?
;   Routes keyboard/controller input to assigned players and manages device-loss recovery.
(define-unit input@
  (import configuration^ audio^ captures^ diagnostics^ lifecycle^ pause^ presenter^
          scenery^ scenes^ scores^ theme^ trace^)
  (export input^)

  ; campaign : syntax
  ;   Shared access to the match progression state coordinating fights and bonus turns.
  (define-state-link campaign campaign-ref campaign-set!)

  ; christmas-activation : syntax
  ;   Shared access to the keyboard sequence matcher for the XMAS easter egg.
  (define-state-link christmas-activation christmas-activation-ref christmas-activation-set!)

  ; closed? : syntax
  ;   Shared access to the flag preventing callbacks from using resources after window shutdown.
  (define-state-link closed? closed?-ref closed?-set!)

  ; debug-window : syntax
  ;   Shared access to the optional diagnostics window, separate from the game window.
  (define-state-link debug-window debug-window-ref debug-window-set!)

  ; failed? : syntax
  ;   Shared access to the flag that stops normal servicing after a fatal renderer error.
  (define-state-link failed? failed?-ref failed?-set!)

  ; fight : syntax
  ;   Shared access to the active fight simulation, or #f before a fight has been prepared.
  (define-state-link fight fight-ref fight-set!)

  ; fight-speed-choice : syntax
  ;   Shared access to the selected fight speed used when preparing a new fight.
  (define-state-link fight-speed-choice fight-speed-choice-ref fight-speed-choice-set!)

  ; pause-control : syntax
  ;   Shared access to the controller for manual pause, animated fight pause and forced freezes.
  (define-state-link pause-control pause-control-ref pause-control-set!)

  ; paused? : syntax
  ;   Shared access to the application freeze flag checked before simulation updates.
  (define-state-link paused? paused?-ref paused?-set!)

  ; player-count : syntax
  ;   Shared access to the selected number of human fighters, from one to three.
  (define-state-link player-count player-count-ref player-count-set!)

  ; scene : syntax
  ;   Shared access to the active presentation selector, such as title, fight, bonus, bomb or
  ;   highscores.
  (define-state-link scene scene-ref scene-set!)

  ; scenery? : syntax
  ;   Shared access to the flag enabling the courtyard background image.
  (define-state-link scenery? scenery?-ref scenery?-set!)

  ; score-closing? : syntax
  ;   Shared access to the flag holding window shutdown until the high-score store has finished
  ;   saving.
  (define-state-link score-closing? score-closing?-ref score-closing?-set!)

  ; score-session : syntax
  ;   Shared access to the Top 50 browsing and joystick initials-entry state.
  (define-state-link score-session score-session-ref score-session-set!)

  ; score-source : syntax
  ;   Shared access to the input source allowed to control high-score browsing or initials entry.
  (define-state-link score-source score-source-ref score-source-set!)

  ; selected-slot : syntax
  ;   Shared access to the ball slot inspected by the diagnostics overlay.
  (define-state-link selected-slot selected-slot-ref selected-slot-set!)

  ; setup : syntax
  ;   Shared access to the pre-match assignment screen for joining human players.
  (define-state-link setup setup-ref setup-set!)

  ; title : syntax
  ;   Shared access to the title animation model, or #f when its presentation is not active.
  (define-state-link title title-ref title-set!)

  ; trace-state : syntax
  ;   Shared access to the active GUI event-timing recorder.
  (define-state-link trace-state trace-state-ref trace-state-set!)

  ; match-sources : (or/c #f (vectorof (or/c #f 'keyboard exact-positive-integer?)))
  ;   The vector assigning each human fighter a keyboard or controller source.
  (define match-sources #f)

  ; recovery-slot : (or/c #f (integer-in 0 2))
  ;   The human fighter slot waiting for a replacement input device, or #f.
  (define recovery-slot #f)

  ; input : player-input?
  ;   The held keyboard controls and input-edge state for the local player.
  (define input (make-player-input))

  ; pad : (or/c #f controller?)
  ;   The controller manager responsible for polling SDL devices and tracking connections.
  (define pad #f)

  ; solo-pad : (or/c #f exact-positive-integer?)
  ;   The SDL instance ID of the controller selected for solo play, or #f.
  (define solo-pad #f)

  ; solo-pad-guid : (or/c #f string?)
  ;   Remembers the solo controller's model GUID so reconnection prefers the same device type.
  (define solo-pad-guid #f)

  ; controller-disconnected? : boolean?
  ;   The flag recording a controller loss that requires play to pause.
  (define controller-disconnected? #f)

  ; input-source : (integer-in 0 2) -> (or/c #f 'keyboard exact-positive-integer?)
  ;   Resolves a fighter slot to its match/setup assignment, no input during attract playback, or the
  ;   solo fallback.
  (define (input-source slot)
    (cond [match-sources (vector-ref match-sources slot)]
          [setup (vector-ref (player-setup-sources setup) slot)]
          [(attract-playback?) #f]
          [else (and (= slot 0) (or solo-pad 'keyboard))]))

  ; pad-sample : (or/c #f symbol? exact-positive-integer?) -> (or/c #f controller-sample?)
  ;   Finds the latest sample for a particular SDL instance ID, or returns #f.
  (define (pad-sample id)
    (and pad id (findf (lambda (s) (eqv? (controller-sample-id s) id)) (controller-samples pad))))

  ; ensure-controller-paused! : boolean? -> void?
  ;   Freezes active human play on focus or controller loss while leaving titles, demos and captures
  ;   alone.
  (define (ensure-controller-paused! disconnected?)
    (unless (or (attract-active?) (title-scene?) (capture-active?) (not (scene-open?)))
      (when disconnected? (set! controller-disconnected? #t))
      (cond [(not paused?)
             (cancel-fight-pause-request!)
             (change-pause! #t #:reason (if disconnected? 'controller-loss 'focus-loss))]
            [disconnected?
             (pause-control-freeze! pause-control 'controller-loss)
             (request-frame!)])))

  ; note-game-activation! : boolean? -> void?
  ;   Updates focus gates and pause requirements after native-window activation changes.
  (define (note-game-activation! active?)
    (unless (eq? active? (player-input-focused? input))
      (player-input-focus! input active? #:consume-keys? (or (attract-active?)
                                                             (highscore-scene?)))
      (unless active?
        (christmas-reset-prefix! christmas-activation)
        (when (or (highscore-scene?)
                  (if match-sources (ormap number? (vector->list match-sources)) solo-pad))
          (ensure-controller-paused! #f)))
      (trace-input! 'controller-focus (if active? 'active 'inactive))))

  ; select-solo-pad! : controller-sample? -> void?
  ;   Remembers the selected controller's instance ID and model GUID.
  (define (select-solo-pad! sample)
    (set! solo-pad (controller-sample-id sample))
    (set! solo-pad-guid (controller-device-guid (controller-sample-device sample))))

  ; update-solo-pad! : (listof controller-sample?) (listof exact-positive-integer?) -> boolean?
  ;   Detects loss of the solo device and selects an eligible replacement, preserving the remembered
  ;   model preference.
  (define (update-solo-pad! samples lost)
    (cond [(and solo-pad (memv solo-pad lost))
           (set! solo-pad #f)
           #t]
          [(not solo-pad)
           (define sample
             (findf (lambda (s) (or (not solo-pad-guid)
                                    (equal? solo-pad-guid (controller-device-guid
                                                           (controller-sample-device s)))))
                    samples))
           (when sample (select-solo-pad! sample))
           #f]
          [else #f]))

  ; missing-match-slots : -> (listof (integer-in 0 2))
  ;   Lists human fighter slots whose input device assignment is missing.
  (define (missing-match-slots)
    (if match-sources (missing-source-slots player-count match-sources) '()))

  ; select-recovery-slot! : (integer-in 0 2) -> void?
  ;   Chooses an unassigned human slot for the next device-rejoin action and refreshes the display.
  (define (select-recovery-slot! slot)
    (when (memv slot (missing-match-slots))
      (set! recovery-slot slot)
      (request-frame!)))

  ; claim-player-source! : (or/c 'keyboard exact-positive-integer?) -> boolean?
  ;   Assigns the joining device to the requested human slot while preserving other assignments.
  (define (claim-player-source! source)
    (and recovery-slot (not (source-slot match-sources source))
         (let ([slot recovery-slot])
           (set! match-sources (set-player-source match-sources slot source))
           (set! recovery-slot (first-missing-match-slot))
           (consume-scene-input! 'player-reconnect)
           (trace-input! 'controller-action 'rejoin #:slot slot #:device (and (number?
                                                                               source) source))
           (refresh-labels!)
           (request-frame!)
           #t)))

  ; first-missing-match-slot : -> (or/c #f (integer-in 0 2))
  ;   Returns the first human slot needing a replacement input source, or #f.
  (define (first-missing-match-slot)
    (define missing (missing-match-slots))
    (and (pair? missing) (car missing)))

  ; service-match-controllers! : (listof source-edge?) (listof exact-positive-integer?) boolean? ->
  ;     (or/c boolean? void?)
  ;   Handles lost assignments, rejoin requests and assigned players' scene commands without sharing
  ;   gameplay input between slots.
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
                        edges assigned scene (or paused? (and fight (fight-pause-active?
                                                                     fight)))))
       (cond [(and command (eq? (car command) 'title))
              (trace-input! 'controller-action 'title #:device (cdr command)
                            #:slot (source-slot assigned (cdr command)))
              (enter-title!)]
             [recovery-slot
              (for/or ([edge (in-list edges)]
                       #:unless (source-slot assigned (source-edge-id edge))
                       #:when (eq? 'confirm (controller-setup-action
                                             (source-edge-observation edge))))
                (claim-player-source! (source-edge-id edge)))]
             [command
              (trace-input! 'controller-action (car command) #:device (cdr command)
                            #:slot (source-slot assigned (cdr command)))
              (dispatch-scene-action! (car command))])]))

  ; service-score-controller! : (listof source-edge?) boolean? -> (or/c boolean? void?)
  ;   Routes score-screen commands from its selected controller and freezes entry when that device
  ;   disappears.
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

  ; service-attract-controller! : (listof source-edge?) -> void?
  ;   Routes controller Start/Fire to human play and Select to the title during the idle loop.
  (define (service-attract-controller! edges)
    (define command (controller-action-for-attract edges))
    (when command
      (case (car command)
        [(title) (enter-title! #:reason (cdr command))]
        [(play) (start-selected-game! (cdr command))])))

  ; service-controller! : -> (or/c boolean? void?)
  ;   Polls device state and routes edges to the active scene or recovery flow.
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
         (trace-input! 'controller-connection (list state lost (map controller-sample-id
                                                                    samples)))
         (request-frame!))
       (cond [(title-scene?) (service-title-controllers! (input-batch-edges batch) lost)]
             [(attract-playback?) (service-attract-controller! (input-batch-edges batch))]
             [(highscore-scene?) (service-score-controller! (input-batch-edges batch) solo-lost?)]
             [else (service-match-controllers! (input-batch-edges batch) lost solo-lost?)])]))

  ; close-controller! : -> (or/c void? input-batch?)
  ;   Closes the current controller owner and clears its polling resources.
  (define (close-controller!)
    (when pad
      (with-handlers ([exn:fail? (lambda (e) (eprintf "IK+ controller: ~a\n" (exn-message e)))])
        (controller-close! pad))
      (player-input-observe! input '())))

  ; consume-scene-input! : [symbol?] -> void?
  ;   Consumes held input at a scene boundary so it cannot leak into the next scene.
  (define (consume-scene-input! [reason 'scene])
    (christmas-reset-prefix! christmas-activation)
    (player-input-consume! input)
    (trace-input! 'input-boundary reason))

  ; service-title-controllers! : (listof source-edge?) (listof exact-positive-integer?) -> boolean?
  ;   Handles joining and confirming assignments, or title actions such as play, scores and
  ;   player-count selection.
  (define (service-title-controllers! edges lost)
    (cond
      [setup
       (replace-setup! (struct-copy player-setup setup
                         [sources (remove-player-sources (player-setup-sources
                                                          setup) lost)]))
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

  ; dispatch-scene-action! : (or/c #f symbol?) [(or/c #f char? symbol?)] -> (or/c boolean? void?)
  ;   Executes a normalized scene command, updating the corresponding model, diagnostics or window
  ;   state.
  (define (dispatch-scene-action! action [key #f])
    (case action
      [(play) (start-selected-game! 'keyboard)]
      [(bonus) (enter-bonus!)]
      [(bomb) (enter-bomb!)]
      [(highscores) (enter-highscores!)]
      [(leave-score-browser) (when (highscore-browsing? score-session) (enter-title!))]
      [(belt) (when fight (fight-report-belt! fight))]
      [(trousers) (when fight (fight-request-trousers! fight))]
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

  ; keyboard-action! : (or/c char? symbol?) -> (or/c boolean? void?)
  ;   Updates held keys and dispatches a fresh keyboard command to the active scene.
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
                                                 (or paused? (and fight
                                                                  (fight-pause-active? fight)))
                                                 #:campaign? (and campaign #t)
                                                 #:attract? (attract-playback?)) key)]))

  ; open-game-input! : -> void?
  ;   Opens the configured controller manager, disabling it for automatic captures and reporting
  ;   startup errors.
  (define (open-game-input!)
    (set! pad
          (if (or auto-periscope-capture? auto-ambient-capture?)
              (open-controller #:mode 'off)
              (open-game-controller #:mode controller-mode #:guid controller-guid
                                    #:mappings controller-mappings #:all? #t)))
    (when (controller-error pad)
      (eprintf "IK+ controller: ~a\n" (controller-error pad))))

  ; input-ref : -> player-input?
  ;   Returns the held keyboard controls and input-edge state for the local player.
  (define (input-ref) input)

  ; input-set! : player-input? -> void?
  ;   Replaces the held keyboard controls and input-edge state for the local player.
  (define (input-set! value) (set! input value))

  ; pad-ref : -> (or/c #f controller?)
  ;   Returns the controller manager responsible for polling SDL devices and tracking connections.
  (define (pad-ref) pad)

  ; pad-set! : (or/c #f controller?) -> void?
  ;   Replaces the controller manager responsible for polling SDL devices and tracking connections.
  (define (pad-set! value) (set! pad value))

  ; solo-pad-ref : -> (or/c #f exact-positive-integer?)
  ;   Returns the SDL instance ID of the controller selected for solo play, or #f.
  (define (solo-pad-ref) solo-pad)

  ; solo-pad-set! : (or/c #f exact-positive-integer?) -> void?
  ;   Replaces the SDL instance ID of the controller selected for solo play, or #f.
  (define (solo-pad-set! value) (set! solo-pad value))

  ; controller-disconnected?-ref : -> boolean?
  ;   Returns the flag recording a controller loss that requires play to pause.
  (define (controller-disconnected?-ref) controller-disconnected?)

  ; controller-disconnected?-set! : boolean? -> void?
  ;   Replaces the flag recording a controller loss that requires play to pause.
  (define (controller-disconnected?-set! value) (set! controller-disconnected? value))

  ; recovery-slot-ref : -> (or/c #f (integer-in 0 2))
  ;   Returns the human fighter slot waiting for a replacement input device, or #f.
  (define (recovery-slot-ref) recovery-slot)

  ; recovery-slot-set! : (or/c #f (integer-in 0 2)) -> void?
  ;   Replaces the human fighter slot waiting for a replacement input device, or #f.
  (define (recovery-slot-set! value) (set! recovery-slot value))

  ; match-sources-ref : -> (or/c #f (vectorof (or/c #f 'keyboard exact-positive-integer?)))
  ;   Returns the vector assigning each human fighter a keyboard or controller source.
  (define (match-sources-ref) match-sources)

  ; match-sources-set! : (or/c #f (vectorof (or/c #f 'keyboard exact-positive-integer?))) -> void?
  ;   Replaces the vector assigning each human fighter a keyboard or controller source.
  (define (match-sources-set! value) (set! match-sources value)))
