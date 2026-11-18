#lang racket

;;; App / Input
;; Routes keyboard and controller edges to the active scene and assigned human player.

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
;   Owns input state and callbacks for one application instance.
(define-unit input@
  (import configuration^ audio^ captures^ diagnostics^ lifecycle^ pause^ presenter^
          scenery^ scenes^ scores^ theme^ trace^)
  (export input^)

  ; campaign : syntax
  ;   Reads and writes campaign through its owning component; introduces no copied state.
  (define-state-link campaign campaign-ref campaign-set!)

  ; christmas-activation : syntax
  ;   Reads and writes christmas activation through its owning component; introduces no copied
  ;   state.
  (define-state-link christmas-activation christmas-activation-ref christmas-activation-set!)

  ; closed? : syntax
  ;   Reads and writes closed through its owning component; introduces no copied state.
  (define-state-link closed? closed?-ref closed?-set!)

  ; debug-window : syntax
  ;   Reads and writes debug window through its owning component; introduces no copied state.
  (define-state-link debug-window debug-window-ref debug-window-set!)

  ; failed? : syntax
  ;   Reads and writes failed through its owning component; introduces no copied state.
  (define-state-link failed? failed?-ref failed?-set!)

  ; fight : syntax
  ;   Reads and writes fight through its owning component; introduces no copied state.
  (define-state-link fight fight-ref fight-set!)

  ; fight-speed-choice : syntax
  ;   Reads and writes fight speed choice through its owning component; introduces no copied state.
  (define-state-link fight-speed-choice fight-speed-choice-ref fight-speed-choice-set!)

  ; pause-control : syntax
  ;   Reads and writes pause control through its owning component; introduces no copied state.
  (define-state-link pause-control pause-control-ref pause-control-set!)

  ; paused? : syntax
  ;   Reads and writes paused through its owning component; introduces no copied state.
  (define-state-link paused? paused?-ref paused?-set!)

  ; player-count : syntax
  ;   Reads and writes player count through its owning component; introduces no copied state.
  (define-state-link player-count player-count-ref player-count-set!)

  ; scene : syntax
  ;   Reads and writes scene through its owning component; introduces no copied state.
  (define-state-link scene scene-ref scene-set!)

  ; scenery? : syntax
  ;   Reads and writes scenery through its owning component; introduces no copied state.
  (define-state-link scenery? scenery?-ref scenery?-set!)

  ; score-closing? : syntax
  ;   Reads and writes score closing through its owning component; introduces no copied state.
  (define-state-link score-closing? score-closing?-ref score-closing?-set!)

  ; score-session : syntax
  ;   Reads and writes score session through its owning component; introduces no copied state.
  (define-state-link score-session score-session-ref score-session-set!)

  ; score-source : syntax
  ;   Reads and writes score source through its owning component; introduces no copied state.
  (define-state-link score-source score-source-ref score-source-set!)

  ; selected-slot : syntax
  ;   Reads and writes selected slot through its owning component; introduces no copied state.
  (define-state-link selected-slot selected-slot-ref selected-slot-set!)

  ; setup : syntax
  ;   Reads and writes setup through its owning component; introduces no copied state.
  (define-state-link setup setup-ref setup-set!)

  ; title : syntax
  ;   Reads and writes title through its owning component; introduces no copied state.
  (define-state-link title title-ref title-set!)

  ; trace-state : syntax
  ;   Reads and writes trace state through its owning component; introduces no copied state.
  (define-state-link trace-state trace-state-ref trace-state-set!)

  ; match-sources : any/c
  ;   Initializes match sources before this component begins servicing events.
  (define match-sources #f)

  ; recovery-slot : any/c
  ;   Initializes recovery slot before this component begins servicing events.
  (define recovery-slot #f)

  ; input : any/c
  ;   Holds input for the operations in this module.
  (define input (make-player-input))

  ; pad : any/c
  ;   Initializes pad before this component begins servicing events.
  (define pad #f)

  ; solo-pad : any/c
  ;   Initializes solo pad before this component begins servicing events.
  (define solo-pad #f)

  ; solo-pad-guid : any/c
  ;   Initializes solo pad guid before this component begins servicing events.
  (define solo-pad-guid #f)

  ; controller-disconnected? : any/c
  ;   Initializes controller disconnected before this component begins servicing events.
  (define controller-disconnected? #f)

  ; input-source : any/c -> any/c
  ;   Returns input source for the supplied state or lookup arguments.
  (define (input-source slot)
    (cond [match-sources (vector-ref match-sources slot)]
          [setup (vector-ref (player-setup-sources setup) slot)]
          [(attract-playback?) #f]
          [else (and (= slot 0) (or solo-pad 'keyboard))]))

  ; pad-sample : any/c -> any/c
  ;   Returns pad sample for the supplied state or lookup arguments.
  (define (pad-sample id)
    (and pad id (findf (lambda (s) (eqv? (controller-sample-id s) id)) (controller-samples pad))))

  ; ensure-controller-paused! : boolean? -> void?
  ;   Ensures controller paused in the supplied mutable state.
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

  ; select-solo-pad! : any/c -> void?
  ;   Selects solo pad in the supplied mutable state.
  (define (select-solo-pad! sample)
    (set! solo-pad (controller-sample-id sample))
    (set! solo-pad-guid (controller-device-guid (controller-sample-device sample))))

  ; update-solo-pad! : any/c any/c -> boolean?
  ;   Updates solo pad in the supplied mutable state.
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

  ; missing-match-slots : -> any/c
  ;   Returns missing match slots for the supplied state or lookup arguments.
  (define (missing-match-slots)
    (if match-sources (missing-source-slots player-count match-sources) '()))

  ; select-recovery-slot! : any/c -> void?
  ;   Selects recovery slot in the supplied mutable state.
  (define (select-recovery-slot! slot)
    (when (memv slot (missing-match-slots))
      (set! recovery-slot slot)
      (request-frame!)))

  ; claim-player-source! : any/c -> any/c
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

  ; first-missing-match-slot : -> any/c
  ;   Returns first missing match slot for the supplied state or lookup arguments.
  (define (first-missing-match-slot)
    (define missing (missing-match-slots))
    (and (pair? missing) (car missing)))

  ; service-match-controllers! : any/c any/c boolean? -> any/c
  ;   Services match controllers in the supplied mutable state.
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

  ; service-score-controller! : any/c boolean? -> void?
  ;   Services score controller in the supplied mutable state.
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

  ; service-attract-controller! : any/c -> void?
  ;   Services attract controller in the supplied mutable state.
  (define (service-attract-controller! edges)
    (define command (controller-action-for-attract edges))
    (when command
      (case (car command)
        [(title) (enter-title! #:reason (cdr command))]
        [(play) (start-selected-game! (cdr command))])))

  ; service-controller! : -> any/c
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

  ; close-controller! : -> void?
  ;   Closes the current controller owner and clears its polling resources.
  (define (close-controller!)
    (when pad
      (with-handlers ([exn:fail? (lambda (e) (eprintf "IK+ controller: ~a\n" (exn-message e)))])
        (controller-close! pad))
      (player-input-observe! input '())))

  ; consume-scene-input! : [symbol?] -> any/c
  ;   Consumes held input at a scene boundary so it cannot leak into the next scene.
  (define (consume-scene-input! [reason 'scene])
    (christmas-reset-prefix! christmas-activation)
    (player-input-consume! input)
    (trace-input! 'input-boundary reason))

  ; service-title-controllers! : any/c any/c -> any/c
  ;   Services title controllers in the supplied mutable state.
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

  ; dispatch-scene-action! : any/c [any/c] -> any/c
  ;   Applies dispatch scene action to the supplied mutable state.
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

  ; keyboard-action! : any/c -> any/c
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
  ;   Applies open game input to the component-owned state.
  (define (open-game-input!)
    (set! pad
          (if (or auto-periscope-capture? auto-ambient-capture?)
              (open-controller #:mode 'off)
              (open-game-controller #:mode controller-mode #:guid controller-guid
                                    #:mappings controller-mappings #:all? #t)))
    (when (controller-error pad)
      (eprintf "IK+ controller: ~a\n" (controller-error pad))))

  ; input-ref : -> any/c
  ;   Reads the current input from this component.
  (define (input-ref) input)

  ; input-set! : any/c -> void?
  ;   Replaces this component’s input with the supplied value.
  (define (input-set! value) (set! input value))

  ; pad-ref : -> any/c
  ;   Reads the current pad from this component.
  (define (pad-ref) pad)

  ; pad-set! : any/c -> void?
  ;   Replaces this component’s pad with the supplied value.
  (define (pad-set! value) (set! pad value))

  ; solo-pad-ref : -> any/c
  ;   Reads the current solo pad from this component.
  (define (solo-pad-ref) solo-pad)

  ; solo-pad-set! : any/c -> void?
  ;   Replaces this component’s solo pad with the supplied value.
  (define (solo-pad-set! value) (set! solo-pad value))

  ; controller-disconnected?-ref : -> any/c
  ;   Reads the current controller disconnected from this component.
  (define (controller-disconnected?-ref) controller-disconnected?)

  ; controller-disconnected?-set! : any/c -> void?
  ;   Replaces this component’s controller disconnected with the supplied value.
  (define (controller-disconnected?-set! value) (set! controller-disconnected? value))

  ; recovery-slot-ref : -> any/c
  ;   Reads the current recovery slot from this component.
  (define (recovery-slot-ref) recovery-slot)

  ; recovery-slot-set! : any/c -> void?
  ;   Replaces this component’s recovery slot with the supplied value.
  (define (recovery-slot-set! value) (set! recovery-slot value))

  ; match-sources-ref : -> any/c
  ;   Reads the current match sources from this component.
  (define (match-sources-ref) match-sources)

  ; match-sources-set! : any/c -> void?
  ;   Replaces this component’s match sources with the supplied value.
  (define (match-sources-set! value) (set! match-sources value)))
