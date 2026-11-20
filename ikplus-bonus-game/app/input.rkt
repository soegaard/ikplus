#lang racket

;;; Application / Scene Input and Device Recovery

;; Routes keyboard events and polled controllers to the active scene, preserving each human player's
;; device ownership across fights and bonus turns. make-input-controller creates private controller,
;; player-input and source-assignment state; its operations poll devices and deliver commands through
;; injected callbacks.
;;
;; A source is the keyboard, an SDL instance ID or #f. Local matches use a per-slot assignment vector;
;; solo play can combine keyboard and a selected pad. Fresh observations drive commands while held
;; controls are sampled later by the service loop. Lost devices clear their assignments and freeze
;; active human play until a neutral replacement explicitly rejoins. Focus changes use the same safety
;; mechanism without stopping titles, demos or captures.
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

(provide make-input-controller
         (struct-out input-controller))

(struct input-controller
        (close-controller! consume-scene-input!
                           controller-disconnected?-ref
                           controller-disconnected?-set!
                           ensure-controller-paused!
                           input-ref
                           input-source
                           keyboard-action!
                           match-sources-ref
                           match-sources-set!
                           missing-match-slots
                           note-game-activation!
                           open-game-input!
                           pad-ref
                           pad-sample
                           recovery-slot-ref
                           recovery-slot-set!
                           select-recovery-slot!
                           select-solo-pad!
                           service-controller!
                           solo-pad-ref)
  #:transparent)
;; close-controller! : (-> (or/c void? input-batch?))
;;   Closes the current controller owner and clears its polling resources.
;; consume-scene-input! : (->* () (symbol?) void?)
;;   Consumes held input at a scene boundary so it cannot leak into the next scene.
;; controller-disconnected?-ref : (-> boolean?)
;;   Returns the flag recording a controller loss that requires play to pause.
;; controller-disconnected?-set! : (-> boolean? void?)
;;   Replaces the flag recording a controller loss that requires play to pause.
;; ensure-controller-paused! : (-> boolean? void?)
;;   Freezes active human play on focus or controller loss while leaving titles, demos and captures
;;   alone.
;; input-ref : (-> player-input?)
;;   Returns the held keyboard controls and input-edge state for the local player.
;; input-source : (-> (integer-in 0 2) (or/c #f 'keyboard exact-positive-integer?))
;;   Resolves a fighter slot to its match/setup assignment, no input during attract playback, or the
;;   solo fallback.
;; keyboard-action! : (-> (or/c char? symbol?) (or/c boolean? void?))
;;   Updates held keys and dispatches a fresh keyboard command to the active scene.
;; match-sources-ref : (-> (or/c #f (vectorof (or/c #f 'keyboard exact-positive-integer?))))
;;   Returns the vector assigning each human fighter a keyboard or controller source.
;; match-sources-set! : (-> (or/c #f (vectorof (or/c #f 'keyboard exact-positive-integer?))) void?)
;;   Replaces the vector assigning each human fighter a keyboard or controller source.
;; missing-match-slots : (-> (listof (integer-in 0 2)))
;;   Lists human fighter slots whose input device assignment is missing.
;; note-game-activation! : (-> boolean? void?)
;;   Updates focus gates and pause requirements after native-window activation changes.
;; open-game-input! : (-> void?)
;;   Opens the configured controller manager, disabling it for automatic captures and reporting
;;   startup errors.
;; pad-ref : (-> (or/c #f controller?))
;;   Returns the controller manager responsible for polling SDL devices and tracking connections.
;; pad-sample : (-> (or/c #f symbol? exact-positive-integer?) (or/c #f controller-sample?))
;;   Finds the latest sample for a particular SDL instance ID, or returns #f.
;; recovery-slot-ref : (-> (or/c #f (integer-in 0 2)))
;;   Returns the human fighter slot waiting for a replacement input device, or #f.
;; recovery-slot-set! : (-> (or/c #f (integer-in 0 2)) void?)
;;   Replaces the human fighter slot waiting for a replacement input device, or #f.
;; select-recovery-slot! : (-> (integer-in 0 2) void?)
;;   Chooses an unassigned human slot for the next device-rejoin action and refreshes the display.
;; select-solo-pad! : (-> controller-sample? void?)
;;   Remembers the selected controller's instance ID and model GUID.
;; service-controller! : (-> (or/c boolean? void?))
;;   Polls device state and routes edges to the active scene or recovery flow.
;; solo-pad-ref : (-> (or/c #f exact-positive-integer?))
;;   Returns the SDL instance ID of the controller selected for solo play, or #f.

; make-input-controller : #:auto-ambient-capture? boolean? #:auto-periscope-capture? boolean?
;     #:controller-guid (or/c #f string?) #:controller-mappings (or/c #f path-string?)
;     #:controller-mode (or/c 'auto 'off) #:open-game-controller (->* () (#:mode (or/c 'auto 'off)
;     #:guid (or/c #f string?) #:mappings (or/c #f path-string?) #:all? boolean?) controller?)
;     #:attract-active? (-> boolean?) #:attract-playback? (-> (or/c #f (listof (or/c 'demo 'scores))))
;     #:campaign-ref (-> (or/c #f campaign?)) #:cancel-fight-pause-request! (-> void?)
;     #:capture-active? (-> (or/c #f (vectorof (or/c #f captured-periscope-frame?
;     captured-ambient-frame?)) (is-a?/c timer%))) #:change-pause! (->* (boolean?) (#:reason symbol?)
;     void?) #:choose-player-count! (-> symbol? void?) #:christmas-activation-ref (->
;     christmas-activation?) #:closed?-ref (-> boolean?) #:dispatch-scene-action! (->* ((or/c #f
;     symbol?)) ((or/c #f char? symbol?)) (or/c boolean? void?)) #:enter-highscores! (->* () ((or/c
;     symbol? exact-positive-integer?) #:origin (or/c 'manual 'campaign 'attract) #:handoff (or/c #f
;     campaign-match-over? attract-score?)) void?) #:enter-title! (->* () (#:automatic? boolean?
;     #:setup (or/c #f player-setup?) #:reason (or/c symbol? exact-positive-integer?) #:fresh?
;     boolean?) void?) #:failed?-ref (-> boolean?) #:fight-ref (-> (or/c #f fight-state?))
;     #:highscore-scene? (-> boolean?) #:pause-control-ref (-> pause-control?) #:paused?-ref (->
;     boolean?) #:player-count-ref (-> (integer-in 1 3)) #:refresh-labels! (-> void?) #:replace-setup!
;     (-> (or/c #f player-setup?) void?) #:request-frame! (-> void?) #:scene-open? (-> boolean?)
;     #:scene-ref (-> (or/c 'title 'fight 'bonus 'bomb 'highscores)) #:score-closing?-ref (->
;     boolean?) #:score-session-ref (-> (or/c #f highscore-session?)) #:score-source-ref (-> (or/c #f
;     'solo 'pad 'keyboard)) #:setup-action! (->* ((or/c 'keyboard exact-positive-integer?) symbol?)
;     (boolean?) boolean?) #:setup-ref (-> (or/c #f player-setup?)) #:start-selected-game! (-> (or/c
;     'keyboard exact-positive-integer?) void?) #:title-scene? (-> boolean?) #:trace-input! (->*
;     (symbol? any/c) ((or/c #f real?) (or/c #f real?) #:code (or/c #f (integer-in 0 31)) #:codes
;     (or/c #f (vectorof (integer-in 0 31))) #:slot (or/c #f (integer-in 0 2)) #:device (or/c #f
;     exact-positive-integer?)) void?) #:trace-state-ref (-> (or/c #f tracer?)) -> input-controller?
;   Creates input latches and source assignments; polling resources open through open-game-input!.
(define (make-input-controller #:auto-ambient-capture? auto-ambient-capture?
                               #:auto-periscope-capture? auto-periscope-capture?
                               #:controller-guid controller-guid
                               #:controller-mappings controller-mappings
                               #:controller-mode controller-mode
                               #:open-game-controller open-game-controller
                               #:attract-active? attract-active?
                               #:attract-playback? attract-playback?
                               #:campaign-ref campaign-ref
                               #:cancel-fight-pause-request! cancel-fight-pause-request!
                               #:capture-active? capture-active?
                               #:change-pause! change-pause!
                               #:choose-player-count! choose-player-count!
                               #:christmas-activation-ref christmas-activation-ref
                               #:closed?-ref closed?-ref
                               #:dispatch-scene-action! dispatch-scene-action!
                               #:enter-highscores! enter-highscores!
                               #:enter-title! enter-title!
                               #:failed?-ref failed?-ref
                               #:fight-ref fight-ref
                               #:highscore-scene? highscore-scene?
                               #:pause-control-ref pause-control-ref
                               #:paused?-ref paused?-ref
                               #:player-count-ref player-count-ref
                               #:refresh-labels! refresh-labels!
                               #:replace-setup! replace-setup!
                               #:request-frame! request-frame!
                               #:scene-open? scene-open?
                               #:scene-ref scene-ref
                               #:score-closing?-ref score-closing?-ref
                               #:score-session-ref score-session-ref
                               #:score-source-ref score-source-ref
                               #:setup-action! setup-action!
                               #:setup-ref setup-ref
                               #:start-selected-game! start-selected-game!
                               #:title-scene? title-scene?
                               #:trace-input! trace-input!
                               #:trace-state-ref trace-state-ref)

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
    (cond
      [match-sources (vector-ref match-sources slot)]
      [(setup-ref) (vector-ref (player-setup-sources (setup-ref)) slot)]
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
      (when disconnected?
        (set! controller-disconnected? #t))
      (cond
        [(not (paused?-ref))
         (cancel-fight-pause-request!)
         (change-pause! #t #:reason (if disconnected? 'controller-loss 'focus-loss))]
        [disconnected?
         (pause-control-freeze! (pause-control-ref) 'controller-loss)
         (request-frame!)])))

  ; note-game-activation! : boolean? -> void?
  ;   Updates focus gates and pause requirements after native-window activation changes.
  (define (note-game-activation! active?)
    (unless (eq? active? (player-input-focused? input))
      (player-input-focus! input active? #:consume-keys? (or (attract-active?) (highscore-scene?)))
      (unless active?
        (christmas-reset-prefix! (christmas-activation-ref))
        (when (or (highscore-scene?)
                  (if match-sources
                      (ormap number? (vector->list match-sources))
                      solo-pad))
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
    (cond
      [(and solo-pad (memv solo-pad lost))
       (set! solo-pad #f)
       #t]
      [(not solo-pad)
       (define sample
         (findf (lambda (s)
                  (or (not solo-pad-guid)
                      (equal? solo-pad-guid (controller-device-guid (controller-sample-device s)))))
                samples))
       (when sample
         (select-solo-pad! sample))
       #f]
      [else #f]))

  ; missing-match-slots : -> (listof (integer-in 0 2))
  ;   Lists human fighter slots whose input device assignment is missing.
  (define (missing-match-slots)
    (if match-sources
        (missing-source-slots (player-count-ref) match-sources)
        '()))

  ; select-recovery-slot! : (integer-in 0 2) -> void?
  ;   Chooses an unassigned human slot for the next device-rejoin action and refreshes the display.
  (define (select-recovery-slot! slot)
    (when (memv slot (missing-match-slots))
      (set! recovery-slot slot)
      (request-frame!)))

  ; claim-player-source! : (or/c 'keyboard exact-positive-integer?) -> boolean?
  ;   Assigns the joining device to the requested human slot while preserving other assignments.
  (define (claim-player-source! source)
    (and
     recovery-slot
     (not (source-slot match-sources source))
     (let ([slot recovery-slot])
       (set! match-sources (set-player-source match-sources slot source))
       (set! recovery-slot (first-missing-match-slot))
       (consume-scene-input! 'player-reconnect)
       (trace-input! 'controller-action 'rejoin #:slot slot #:device (and (number? source) source))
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
    (when match-sources
      (set! match-sources (remove-player-sources match-sources lost)))
    (cond
      [(if match-sources
           (not (eq? before match-sources))
           solo-lost?)
       (set! recovery-slot (first-missing-match-slot))
       (ensure-controller-paused! (not match-sources))]
      [else
       (define assigned (or match-sources (vector solo-pad)))
       (define command
         (controller-action-for-players edges
                                        assigned
                                        (scene-ref)
                                        (or (paused?-ref)
                                            (and (fight-ref) (fight-pause-active? (fight-ref))))))
       (cond
         [(and command (eq? (car command) 'title))
          (trace-input! 'controller-action
                        'title
                        #:device (cdr command)
                        #:slot (source-slot assigned (cdr command)))
          (enter-title!)]
         [recovery-slot
          (for/or ([edge (in-list edges)]
                   #:unless (source-slot assigned (source-edge-id edge))
                   #:when (eq? 'confirm (controller-setup-action (source-edge-observation edge))))
            (claim-player-source! (source-edge-id edge)))]
         [command
          (trace-input! 'controller-action
                        (car command)
                        #:device (cdr command)
                        #:slot (source-slot assigned (cdr command)))
          (dispatch-scene-action! (car command))])]))

  ; service-score-controller! : (listof source-edge?) boolean? -> (or/c boolean? void?)
  ;   Routes score-screen commands from its selected controller and freezes entry when that device
  ;   disappears.
  (define (service-score-controller! edges solo-lost?)
    (unless (eq? (score-source-ref) 'keyboard)
      (cond
        [solo-lost? (ensure-controller-paused! #t)]
        [else
         (for/or ([edge (in-list edges)]
                  #:when (eqv? solo-pad (source-edge-id edge)))
           (define action
             (controller-highscore-action (source-edge-observation edge)
                                          (highscore-browsing? (score-session-ref))
                                          (paused?-ref)))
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
      [(score-closing?-ref) (void)]
      [(capture-active?) (player-input-rearm! input)]
      [(and pad
            (not (closed?-ref))
            (not (failed?-ref))
            (memq (controller-state pad) '(waiting connected disconnected)))
       (define began (and (trace-state-ref) (current-inexact-milliseconds)))
       (define old-state (controller-state pad))
       (define samples (controller-poll-all! pad))
       (define batch (player-input-observe! input samples))
       (define lost (input-batch-lost batch))
       (define solo-lost? (update-solo-pad! samples lost))
       (define state (controller-state pad))
       (when (and (eq? state 'unavailable) (not (eq? state old-state)))
         (eprintf "IK+ controller: ~a\n" (controller-error pad)))
       (when (trace-state-ref)
         (define end (current-inexact-milliseconds))
         (define discovery (controller-discovery-ms pad))
         (trace-input! (if discovery 'controller-discovery 'controller-poll)
                       (and discovery (list 'enumeration-open-ms discovery))
                       began
                       end))
       (when (input-batch-changed? batch)
         (trace-input! 'controller-connection (list state lost (map controller-sample-id samples)))
         (request-frame!))
       (cond
         [(title-scene?) (service-title-controllers! (input-batch-edges batch) lost)]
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
    (christmas-reset-prefix! (christmas-activation-ref))
    (player-input-consume! input)
    (trace-input! 'input-boundary reason))

  ; service-title-controllers! : (listof source-edge?) (listof exact-positive-integer?) -> boolean?
  ;   Handles joining and confirming assignments, or title actions such as play, scores and
  ;   player-count selection.
  (define (service-title-controllers! edges lost)
    (cond
      [(setup-ref)
       (replace-setup!
        (struct-copy player-setup
                     (setup-ref)
                     [sources (remove-player-sources (player-setup-sources (setup-ref)) lost)]))
       (define ready-before? (player-setup-ready? (setup-ref)))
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

  ; keyboard-action! : (or/c char? symbol?) -> (or/c boolean? void?)
  ;   Updates held keys and dispatches a fresh keyboard command to the active scene.
  (define (keyboard-action! key)
    (cond
      [(and (title-scene?) (setup-ref))
       (case key
         [(escape) (enter-title! #:reason 'player-setup-cancel)]
         [(#\return #\newline numpad-enter) (setup-action! 'keyboard 'confirm)]
         [(#\space) (setup-action! 'keyboard 'join)]
         [else
          (define action (scene-key-action (scene-ref) key (paused?-ref)))
          (unless (memq action '(bonus bomb highscores))
            (dispatch-scene-action! action key))])]
      [(and (title-scene?) (memq key '(left right))) (choose-player-count! key)]
      [(and (paused?-ref) recovery-slot (memv key '(up down #\return #\newline numpad-enter)))
       (case key
         [(up down)
          (define slots (missing-match-slots))
          (define index (index-of slots recovery-slot))
          (select-recovery-slot!
           (list-ref slots (modulo (+ index (if (eq? key 'up) -1 1)) (length slots))))]
         [else (claim-player-source! 'keyboard)])]
      [else
       (dispatch-scene-action!
        (scene-key-action (scene-ref)
                          key
                          (or (paused?-ref) (and (fight-ref) (fight-pause-active? (fight-ref))))
                          #:campaign? (and (campaign-ref) #t)
                          #:attract? (attract-playback?))
        key)]))

  ; open-game-input! : -> void?
  ;   Opens the configured controller manager, disabling it for automatic captures and reporting
  ;   startup errors.
  (define (open-game-input!)
    (set! pad
          (if (or auto-periscope-capture? auto-ambient-capture?)
              (open-controller #:mode 'off)
              (open-game-controller #:mode controller-mode
                                    #:guid controller-guid
                                    #:mappings controller-mappings
                                    #:all? #t)))
    (when (controller-error pad)
      (eprintf "IK+ controller: ~a\n" (controller-error pad))))

  ; input-ref : -> player-input?
  ;   Returns the held keyboard controls and input-edge state for the local player.
  (define (input-ref)
    input)

  ; pad-ref : -> (or/c #f controller?)
  ;   Returns the controller manager responsible for polling SDL devices and tracking connections.
  (define (pad-ref)
    pad)

  ; solo-pad-ref : -> (or/c #f exact-positive-integer?)
  ;   Returns the SDL instance ID of the controller selected for solo play, or #f.
  (define (solo-pad-ref)
    solo-pad)

  ; controller-disconnected?-ref : -> boolean?
  ;   Returns the flag recording a controller loss that requires play to pause.
  (define (controller-disconnected?-ref)
    controller-disconnected?)

  ; controller-disconnected?-set! : boolean? -> void?
  ;   Replaces the flag recording a controller loss that requires play to pause.
  (define (controller-disconnected?-set! value)
    (set! controller-disconnected? value))

  ; recovery-slot-ref : -> (or/c #f (integer-in 0 2))
  ;   Returns the human fighter slot waiting for a replacement input device, or #f.
  (define (recovery-slot-ref)
    recovery-slot)

  ; recovery-slot-set! : (or/c #f (integer-in 0 2)) -> void?
  ;   Replaces the human fighter slot waiting for a replacement input device, or #f.
  (define (recovery-slot-set! value)
    (set! recovery-slot value))

  ; match-sources-ref : -> (or/c #f (vectorof (or/c #f 'keyboard exact-positive-integer?)))
  ;   Returns the vector assigning each human fighter a keyboard or controller source.
  (define (match-sources-ref)
    match-sources)

  ; match-sources-set! : (or/c #f (vectorof (or/c #f 'keyboard exact-positive-integer?))) -> void?
  ;   Replaces the vector assigning each human fighter a keyboard or controller source.
  (define (match-sources-set! value)
    (set! match-sources value))
  (input-controller close-controller!
                    consume-scene-input!
                    controller-disconnected?-ref
                    controller-disconnected?-set!
                    ensure-controller-paused!
                    input-ref
                    input-source
                    keyboard-action!
                    match-sources-ref
                    match-sources-set!
                    missing-match-slots
                    note-game-activation!
                    open-game-input!
                    pad-ref
                    pad-sample
                    recovery-slot-ref
                    recovery-slot-set!
                    select-recovery-slot!
                    select-solo-pad!
                    service-controller!
                    solo-pad-ref))
