#lang racket

;;; Application / Scene Ownership and Transitions

;; Owns the active title, campaign, practice and attract models and the commands that replace them.
;; make-scene-controller returns the transition operations above the headless fight and bonus models,
;; with independent scene state for each launch.
;;
;; Scene symbols select presentation while model references retain each subsystem's state. Campaign
;; play and standalone ball/bomb practice have separate lifetimes. Fight/bomb banks and renderers are
;; loaded lazily and reused. Multiplayer setup retains source assignments; attract sessions use
;; generations to invalidate old automatic transitions. A scene boundary consumes held input and
;; resets clock/diagnostic state before requesting a new frame.
;;
;; initialize-scenes! prepares launch selection. enter-title!, enter-demo!, enter-bonus!, enter-bomb!
;; and start-selected-game! handle navigation; setup-action! manages joining. install-bonus-session!
;; publishes campaign turns. restart-scene! applies scene-specific reset rules, including the audio
;; reserve around restart GC and timed tracing. actions.rkt consumes input before calling it.
;; discard-campaign! cancels outstanding handoffs, while failure helpers retain a recoverable
;; presentation.

(require "options.rkt")
(require racket/class
         "../attract/session.rkt"
         "../attract/scenes.rkt"
         "../game/players.rkt"
         "../diagnostics/event-trace.rkt"
         "../title/bank.rkt"
         "../title/model.rkt"
         "../title/player-setup.rkt"
         "../title/render.rkt"
         "../fight/bank.rkt"
         "../fight/render.rkt"
         "../fight/session.rkt"
         "../campaign/session.rkt"
         "../highscore/session.rkt"
         "../bonus/bomb/bank.rkt"
         "../bonus/bomb/session.rkt"
         "../bonus/bomb/render.rkt"
         (only-in "../fight/state.rkt"
                  fight-state-tick
                  fight-state-master
                  set-fight-state-master!
                  fight-display
                  fight-display-hud
                  fight-hud
                  fight-hud-phase
                  fight-hud-scores)
         "../audio/audio-trace.rkt"
         "../audio/effects-engine.rkt"
         "../scenery/session.rkt"
         "../bonus/ball/world.rkt"
         "../bonus/ball/session.rkt"
         "../bonus/ball/collision.rkt")

(provide make-scene-controller
         (struct-out scene-controller))

(struct scene-controller
        (set-fight-speed! select-ball!
                          attract-active?
                          attract-error-ref
                          attract-playback?
                          attract-ref
                          bomb-current-ref
                          bomb-current-set!
                          bomb-practice-ref
                          bomb-scene?
                          bonus-scene?
                          campaign-ref
                          cancel-attract!
                          choose-player-count!
                          collisions?-ref
                          deflect-selected!
                          demo-scene?
                          discard-campaign!
                          ensure-fight-art!
                          enter-bomb!
                          enter-bonus!
                          enter-demo!
                          enter-title!
                          fail-attract!
                          fight-bank-ref
                          fight-error-ref
                          fight-error-set!
                          fight-ref
                          fight-scene?
                          fight-speed-choice-ref
                          finish-scene-change!
                          highscore-scene?
                          initialize-scenes!
                          install-bonus-session!
                          player-count-ref
                          player-hit?-ref
                          practice-bomb?
                          practice-bonus?
                          prepare-attract-assets!
                          progress-ref
                          replace-setup!
                          restart-scene!
                          restart-trace-pending?-ref
                          restart-trace-pending?-set!
                          restart-until-ms-ref
                          restart-until-ms-set!
                          scene-ref
                          selected-slot-ref
                          selection-box?-ref
                          session-ref
                          set-selection-box!
                          setup-action!
                          setup-ref
                          simulation-ref
                          start-selected-game!
                          title-ref
                          title-scene?
                          title-start-ms-ref
                          title-start-ms-set!
                          title-unavailable?-set!
                          toggle-collisions!
                          toggle-player-hit!
                          toggle-selection-box!
                          window-title)
  #:transparent)
;; set-fight-speed! : (-> (integer-in 0 4) void?)
;;   Selects the fight speed, applies it to an existing fight and refreshes the visible controls.
;; select-ball! : (-> (integer-in 0 3) void?)
;;   Selects the inspected ball and refreshes both its diagnostics and its optional outline.
;; attract-active? : (-> boolean?)
;;   Reports whether the title/demo/scores loop has been activated and not cancelled.
;; attract-error-ref : (-> (or/c #f string?))
;;   Returns the latest failure preventing the idle-demo sequence from running.
;; attract-playback? : (-> (or/c #f (listof (or/c 'demo 'scores))))
;;   Identifies the computer-fight and automatic score-browser parts of the idle loop.
;; attract-ref : (-> attract-session?)
;;   Returns the idle-demo session controlling the title, computer fight and Top 50 cycle.
;; bomb-current-ref : (-> (or/c #f bomb-session?))
;;   Returns the bomb session currently presented, from practice or campaign progression.
;; bomb-current-set! : (-> (or/c #f bomb-session?) void?)
;;   Replaces the bomb session currently presented, from practice or campaign progression.
;; bomb-practice-ref : (-> (or/c #f bomb-session?))
;;   Returns the standalone bomb session used outside campaign progression.
;; bomb-scene? : (-> boolean?)
;;   Reports whether the application currently presents the bomb bonus.
;; bonus-scene? : (-> boolean?)
;;   Reports whether the application currently presents the ball and shield bonus.
;; campaign-ref : (-> (or/c #f campaign?))
;;   Returns the match progression state coordinating fights and bonus turns.
;; cancel-attract! : (-> (or/c symbol? exact-positive-integer?) void?)
;;   Deactivates the idle loop and traces the reason when it was running.
;; choose-player-count! : (-> symbol? void?)
;;   Changes the selected human count according to the title action and requests a redraw.
;; collisions?-ref : (-> boolean?)
;;   Returns the flag enabling pixel-mask shield collision tests in the ball bonus.
;; deflect-selected! : (-> void?)
;;   Deliberately an injected debug action, NOT a simulated shield collision.
;; demo-scene? : (-> boolean?)
;;   Distinguishes an attract-mode computer fight from a human campaign fight.
;; discard-campaign! : (-> void?)
;;   Aborts any campaign handoff and clears the application references to its fight.
;; ensure-fight-art! : (-> void?)
;;   Loads the fight data and creates its renderer once, reusing them across scene changes.
;; enter-bomb! : (-> void?)
;;   Prepares shared resources and switches from the title to a fresh standalone bomb session.
;; enter-bonus! : (->* () (#:fallback? boolean?) void?)
;;   Leaves title/setup and campaign state to start standalone ball practice with fresh physics and
;;   scenery.
;; enter-demo! : (-> void?)
;;   Creates an all-computer fight, carries over title timing and switches the application to
;;   automatic fight presentation.
;; enter-title! : (->* () (#:automatic? boolean? #:setup (or/c #f player-setup?) #:reason (or/c
;;     symbol? exact-positive-integer?) #:fresh? boolean?) void?)
;;   Releases active scene state, resets the title with inherited timing and optionally starts the
;;   idle loop or player assignment.
;; fail-attract! : (-> symbol? (or/c exn? string? #f) void?)
;;   Cancels a failed idle-loop stage and returns to a freshly presented title.
;; fight-bank-ref : (-> (or/c #f fight-bank?))
;;   Returns the decoded original fighter animation and control tables.
;; fight-error-ref : (-> (or/c #f string?))
;;   Returns the error text shown when fight resources or initialization fail.
;; fight-error-set! : (-> (or/c #f string?) void?)
;;   Replaces the error text shown when fight resources or initialization fail.
;; fight-ref : (-> (or/c #f fight-state?))
;;   Returns the active fight simulation, or #f before a fight has been prepared.
;; fight-scene? : (-> boolean?)
;;   Reports whether the application currently presents a fight, including an idle demo.
;; fight-speed-choice-ref : (-> (integer-in 0 4))
;;   Returns the selected fight speed used when preparing a new fight.
;; finish-scene-change! : (->* ((or/c 'title 'fight 'bonus 'bomb 'highscores)) (#:automatic? boolean?)
;;     void?)
;;   Installs the scene selector, consumes held input, resets clocks and diagnostics, and refreshes
;;   the caption, controls and frame.
;; highscore-scene? : (-> boolean?)
;;   Reports whether the application currently presents the Top 50 or initials entry.
;; initialize-scenes! : (-> (or/c boolean? void?))
;;   Prepares the directly requested fight, bomb or title scene, falling back to ball practice if
;;   title resources fail.
;; install-bonus-session! : (-> (or/c #f bonus-session?) void?)
;;   Replaces the active ball session and its physics/score references, resetting the inspected ball
;;   slot.
;; player-count-ref : (-> (integer-in 1 3))
;;   Returns the selected number of human fighters, from one to three.
;; player-hit?-ref : (-> boolean?)
;;   Returns the flag enabling fighter-body hit detection in the ball bonus.
;; practice-bomb? : (-> boolean?)
;;   Identifies standalone bomb practice with no campaign progression attached.
;; practice-bonus? : (-> boolean?)
;;   Identifies standalone ball practice with no campaign progression attached.
;; prepare-attract-assets! : (-> boolean?)
;;   Ensures fight rendering and the Top 50 store are ready, cancelling the idle loop if preparation
;;   fails.
;; progress-ref : (-> (or/c #f bonus-score?))
;;   Returns the ball bonus score model belonging to the installed bonus session.
;; replace-setup! : (-> (or/c #f player-setup?) void?)
;;   Publishes changed player assignments and refreshes their trace, labels and display.
;; restart-scene! : (-> void?)
;;   Replaces the active play session while preserving scene-specific restart and recording rules.
;; restart-trace-pending?-ref : (-> boolean?)
;;   Returns the flag deferring trace recording until the restart audio reserve has drained.
;; restart-trace-pending?-set! : (-> boolean? void?)
;;   Replaces the flag deferring trace recording until the restart audio reserve has drained.
;; restart-until-ms-ref : (-> (or/c #f real?))
;;   Returns the monotonic deadline for the temporary audio reserve delay after restart.
;; restart-until-ms-set! : (-> (or/c #f real?) void?)
;;   Replaces the monotonic deadline for the temporary audio reserve delay after restart.
;; scene-ref : (-> (or/c 'title 'fight 'bonus 'bomb 'highscores))
;;   Returns the active presentation selector, such as title, fight, bonus, bomb or highscores.
;; selected-slot-ref : (-> (integer-in 0 3))
;;   Returns the ball slot inspected by the diagnostics overlay.
;; selection-box?-ref : (-> boolean?)
;;   Returns the flag enabling an outline around the selected diagnostic ball.
;; session-ref : (-> (or/c #f bonus-session?))
;;   Returns the installed ball bonus session, from practice or campaign progression.
;; set-selection-box! : (-> boolean? void?)
;;   Changes the selected-ball outline flag, synchronizes its checkbox and requests a redraw.
;; setup-action! : (->* ((or/c 'keyboard exact-positive-integer?) symbol?) (boolean?) boolean?)
;;   Applies a source's join, clear or confirm action and starts the fight only when assignment was
;;   already ready.
;; setup-ref : (-> (or/c #f player-setup?))
;;   Returns the pre-match assignment screen for joining human players.
;; simulation-ref : (-> (or/c #f world?))
;;   Returns the ball physics world belonging to the installed bonus session.
;; start-selected-game! : (-> (or/c 'keyboard exact-positive-integer?) void?)
;;   Starts solo play immediately or opens multiplayer device assignment using the initiating input
;;   source.
;; title-ref : (-> (or/c #f title-state?))
;;   Returns the title animation model, or #f when its presentation is not active.
;; title-scene? : (-> boolean?)
;;   Reports whether the application currently presents the title or player-assignment screen.
;; title-start-ms-ref : (-> (or/c #f real?))
;;   Returns the monotonic deadline for starting the title animation in sync with audio.
;; title-start-ms-set! : (-> (or/c #f real?) void?)
;;   Replaces the monotonic deadline for starting the title animation in sync with audio.
;; title-unavailable?-set! : (-> boolean? void?)
;;   Replaces the flag preventing repeated initialization attempts after a title resource failure.
;; toggle-collisions! : (-> void?)
;;   Toggles pixel-mask shield collisions only in standalone ball practice.
;; toggle-player-hit! : (-> void?)
;;   Toggles fighter-body hit detection only in standalone ball practice.
;; toggle-selection-box! : (-> void?)
;;   Inverts the selected-ball outline setting through the checkbox-synchronizing setter.
;; window-title : (-> string?)
;;   Formats the visible scene name, practice/demo distinction and CPU/GPU renderer in the window
;;   caption.

; make-scene-controller : #:auto-ambient-capture? boolean? #:auto-periscope-capture? boolean?
;     #:bomb-difficulty (integer-in 0 7) #:bomb-seed (integer-in 0 #xffffffff) #:direct-bomb? boolean?
;     #:direct-demo? boolean? #:direct-fight? boolean? #:direct-highscores? boolean? #:fight-seed
;     (integer-in 0 #xffffffff) #:initial-ambient (or/c #f 'fish 'spider 'crawler 'leaf-eater 'bird
;     'pacman) #:initial-fight-speed (integer-in 0 4) #:initial-player-count (integer-in 1 3)
;     #:skip-title? boolean? #:audio-trace-state-ref (-> (or/c #f audio-trace?)) #:bomb-renderer-ref
;     (-> (or/c #f bomb-renderer?)) #:bomb-renderer-set! (-> (or/c #f bomb-renderer?) void?)
;     #:callback-rate-set! (-> real? void?) #:cancel-ambient-capture! (-> void?)
;     #:cancel-periscope-capture! (-> void?) #:change-pause! (->* (boolean?) (#:reason symbol?) void?)
;     #:close-title-presentation! (-> void?) #:consume-scene-input! (->* () (symbol?) void?)
;     #:effects-ref (-> effects-engine?) #:ensure-score-store! (-> (or/c #f async-channel?))
;     #:fight-renderer-ref (-> (or/c #f fight-renderer?)) #:fight-renderer-set! (-> (or/c #f
;     fight-renderer?) void?) #:fps-start-ms-set! (-> real? void?) #:frame-count-set! (->
;     exact-nonnegative-integer? void?) #:gpu?-ref (-> boolean?) #:leave-highscores! (-> void?)
;     #:match-sources-ref (-> (or/c #f (vectorof (or/c #f 'keyboard exact-positive-integer?))))
;     #:match-sources-set! (-> (or/c #f (vectorof (or/c #f 'keyboard exact-positive-integer?))) void?)
;     #:pad-sample (-> (or/c #f symbol? exact-positive-integer?) (or/c #f controller-sample?))
;     #:paused?-ref (-> boolean?) #:record-attract! (->* (symbol?) (any/c) void?) #:recovery-slot-set!
;     (-> (or/c #f (integer-in 0 2)) void?) #:refresh-labels! (-> void?) #:request-frame! (-> void?)
;     #:reset-clock! (-> void?) #:reset-pause! (-> void?) #:reset-pause-hud! (-> void?)
;     #:reset-scenery! (-> void?) #:reset-timing-diagnostics! (-> void?) #:scene-open? (-> boolean?)
;     #:scenery-state-ref (-> scenery-world?) #:score-error-ref (-> (or/c #f string?))
;     #:score-session-ref (-> (or/c #f highscore-session?)) #:select-solo-pad! (-> controller-sample?
;     void?) #:selection-box-control-ref (-> (or/c #f (is-a?/c check-box%))) #:sounds?-ref (->
;     boolean?) #:start-event-trace-session! (-> void?) #:title-renderer-set! (-> (or/c #f
;     title-renderer?) void?) #:trace-input! (->* (symbol? any/c) ((or/c #f real?) (or/c #f real?)
;     #:code (or/c #f (integer-in 0 31)) #:codes (or/c #f (vectorof (integer-in 0 31))) #:slot (or/c
;     #f (integer-in 0 2)) #:device (or/c #f exact-positive-integer?)) void?) #:trace-restart! (->
;     void?) #:trace-state-ref (-> (or/c #f tracer?)) #:trace-title-span! (-> symbol? real? real?
;     void?) #:update-scene-controls! (-> void?) #:window-ref (-> (or/c #f (is-a?/c frame%))) ->
;     scene-controller?
;   Creates scene state and transition operations using the configured seeds and launch selection.
(define (make-scene-controller #:auto-ambient-capture? auto-ambient-capture?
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
                               #:audio-trace-state-ref audio-trace-state-ref
                               #:bomb-renderer-ref bomb-renderer-ref
                               #:bomb-renderer-set! bomb-renderer-set!
                               #:callback-rate-set! callback-rate-set!
                               #:cancel-ambient-capture! cancel-ambient-capture!
                               #:cancel-periscope-capture! cancel-periscope-capture!
                               #:change-pause! change-pause!
                               #:close-title-presentation! close-title-presentation!
                               #:consume-scene-input! consume-scene-input!
                               #:effects-ref effects-ref
                               #:ensure-score-store! ensure-score-store!
                               #:fight-renderer-ref fight-renderer-ref
                               #:fight-renderer-set! fight-renderer-set!
                               #:fps-start-ms-set! fps-start-ms-set!
                               #:frame-count-set! frame-count-set!
                               #:gpu?-ref gpu?-ref
                               #:leave-highscores! leave-highscores!
                               #:match-sources-ref match-sources-ref
                               #:match-sources-set! match-sources-set!
                               #:pad-sample pad-sample
                               #:paused?-ref paused?-ref
                               #:record-attract! record-attract!
                               #:recovery-slot-set! recovery-slot-set!
                               #:refresh-labels! refresh-labels!
                               #:request-frame! request-frame!
                               #:reset-clock! reset-clock!
                               #:reset-pause! reset-pause!
                               #:reset-pause-hud! reset-pause-hud!
                               #:reset-scenery! reset-scenery!
                               #:reset-timing-diagnostics! reset-timing-diagnostics!
                               #:scene-open? scene-open?
                               #:scenery-state-ref scenery-state-ref
                               #:score-error-ref score-error-ref
                               #:score-session-ref score-session-ref
                               #:select-solo-pad! select-solo-pad!
                               #:selection-box-control-ref selection-box-control-ref
                               #:sounds?-ref sounds?-ref
                               #:start-event-trace-session! start-event-trace-session!
                               #:title-renderer-set! title-renderer-set!
                               #:trace-input! trace-input!
                               #:trace-restart! trace-restart!
                               #:trace-state-ref trace-state-ref
                               #:trace-title-span! trace-title-span!
                               #:update-scene-controls! update-scene-controls!
                               #:window-ref window-ref)

  ; direct-setup? : boolean?
  ;   Requests player assignment before a direct fight launch with more than one human.
  (define direct-setup? (and direct-fight? (> initial-player-count 1)))

  ; player-count : (integer-in 1 3)
  ;   The selected number of human fighters, from one to three.
  (define player-count initial-player-count)

  ; setup : (or/c #f player-setup?)
  ;   The pre-match assignment screen for joining human players.
  (define setup (and direct-setup? (make-player-setup player-count)))

  ; collision-buffers : masks?
  ;   Decoded visible sprite masks shared by newly created ball bonus sessions.
  (define collision-buffers (load-visible-collision-masks))

  ; scene : (or/c 'title 'fight 'bonus 'bomb 'highscores)
  ;   The active presentation selector, such as title, fight, bonus, bomb or highscores.
  (define scene
    (cond
      [direct-bomb? 'bomb]
      [direct-highscores? 'highscores]
      [direct-demo? 'fight]
      [else
       (initial-scene skip-title?
                      auto-periscope-capture?
                      auto-ambient-capture?
                      initial-ambient
                      (and direct-fight? (not direct-setup?)))]))

  ; title : (or/c #f title-state?)
  ;   The title animation model, or #f when its presentation is not active.
  (define title #f)

  ; title-unavailable? : boolean?
  ;   The flag preventing repeated initialization attempts after a title resource failure.
  (define title-unavailable? #f)

  ; title-start-ms : (or/c #f real?)
  ;   The monotonic deadline for starting the title animation in sync with audio.
  (define title-start-ms #f)

  ; title-scene? : -> boolean?
  ;   Reports whether the application currently presents the title or player-assignment screen.
  (define (title-scene?)
    (eq? scene 'title))

  ; fight-scene? : -> boolean?
  ;   Reports whether the application currently presents a fight, including an idle demo.
  (define (fight-scene?)
    (eq? scene 'fight))

  ; bonus-scene? : -> boolean?
  ;   Reports whether the application currently presents the ball and shield bonus.
  (define (bonus-scene?)
    (eq? scene 'bonus))

  ; bomb-scene? : -> boolean?
  ;   Reports whether the application currently presents the bomb bonus.
  (define (bomb-scene?)
    (eq? scene 'bomb))

  ; highscore-scene? : -> boolean?
  ;   Reports whether the application currently presents the Top 50 or initials entry.
  (define (highscore-scene?)
    (eq? scene 'highscores))

  ; attract : attract-session?
  ;   The idle-demo session controlling the title, computer fight and Top 50 cycle.
  (define attract (make-attract-session fight-seed))

  ; attract-error : (or/c #f string?)
  ;   The latest failure preventing the idle-demo sequence from running.
  (define attract-error #f)

  ; attract-active? : -> boolean?
  ;   Reports whether the title/demo/scores loop has been activated and not cancelled.
  (define (attract-active?)
    (not (eq? (attract-session-phase attract) 'inactive)))

  ; attract-playback? : -> (or/c #f (listof (or/c 'demo 'scores)))
  ;   Identifies the computer-fight and automatic score-browser parts of the idle loop.
  (define (attract-playback?)
    (memq (attract-session-phase attract) '(demo scores)))

  ; demo-scene? : -> boolean?
  ;   Distinguishes an attract-mode computer fight from a human campaign fight.
  (define (demo-scene?)
    (and (fight-scene?) (eq? (attract-session-phase attract) 'demo)))

  ; practice-bonus? : -> boolean?
  ;   Identifies standalone ball practice with no campaign progression attached.
  (define (practice-bonus?)
    (and (bonus-scene?) (not campaign)))

  ; practice-bomb? : -> boolean?
  ;   Identifies standalone bomb practice with no campaign progression attached.
  (define (practice-bomb?)
    (and (bomb-scene?) (not campaign)))

  ; campaign : (or/c #f campaign?)
  ;   The match progression state coordinating fights and bonus turns.
  (define campaign #f)

  ; fight : (or/c #f fight-state?)
  ;   The active fight simulation, or #f before a fight has been prepared.
  (define fight #f)

  ; fight-bank : (or/c #f fight-bank?)
  ;   The decoded original fighter animation and control tables.
  (define fight-bank #f)

  ; bomb-bank : (or/c #f bomb-bank?)
  ;   Lazily loaded original bomb parameters and animation data.
  (define bomb-bank #f)

  ; bomb-practice : (or/c #f bomb-session?)
  ;   The standalone bomb session used outside campaign progression.
  (define bomb-practice #f)

  ; bomb-current : (or/c #f bomb-session?)
  ;   The bomb session currently presented, from practice or campaign progression.
  (define bomb-current #f)

  ; fight-error : (or/c #f string?)
  ;   The error text shown when fight resources or initialization fail.
  (define fight-error #f)

  ; fight-speed-choice : (integer-in 0 4)
  ;   The selected fight speed used when preparing a new fight.
  (define fight-speed-choice initial-fight-speed)

  ; ensure-fight-art! : -> void?
  ;   Loads the fight data and creates its renderer once, reusing them across scene changes.
  (define (ensure-fight-art!)
    (unless fight-bank
      (set! fight-bank (load-fight-bank)))
    (unless (fight-renderer-ref)
      (fight-renderer-set! (make-fight-renderer fight-bank))))

  ; prepare-fight-model! : [(integer-in 1 3)] -> boolean?
  ;   Loads fight/bonus resources and creates or resets campaign progression, reporting initialization
  ;   failures for display.
  (define (prepare-fight-model! [count (if (match-sources-ref) player-count 1)])
    (with-handlers ([exn:fail? (lambda (e)
                                 (set! fight-error (exn-message e))
                                 (eprintf "IK+ could not prepare the fight: ~a\n" fight-error)
                                 #f)])
      (ensure-fight-art!)
      (unless bomb-bank
        (set! bomb-bank (load-bomb-bank)))
      (unless (bomb-renderer-ref)
        (bomb-renderer-set! (make-bomb-renderer)))
      (cond
        [campaign
         (fight-set-speed! fight fight-speed-choice)
         (campaign-reset! campaign)]
        [else
         (set! campaign
               (make-campaign-session fight-bank
                                      collision-buffers
                                      #:seed fight-seed
                                      #:speed fight-speed-choice
                                      #:master (if title
                                                   (title-state-master title)
                                                   0)
                                      #:humans (player-roster count)
                                      #:rules (player-rules count)
                                      #:sound? (sounds?-ref)
                                      #:bomb-bank bomb-bank))
         (set! fight (campaign-fight campaign))])
      (set! fight-error #f)
      #t))

  ; prepare-title-model! : -> (or/c #f title-state?)
  ;   Lazily creates the title model and renderer, remembering a load failure so callers can fall back
  ;   to ball practice.
  (define (prepare-title-model!)
    (unless (or title title-unavailable?)
      (with-handlers ([exn:fail? (lambda (e)
                                   (set! title-unavailable? #t)
                                   (eprintf "IK+ title unavailable: ~a. Starting the bonus round.\n"
                                            (exn-message e)))])
        (set! title (make-title-state (load-title-bank)))
        (title-renderer-set! (make-title-renderer))))
    (and (not title-unavailable?) title))

  ; session : (or/c #f bonus-session?)
  ;   The installed ball bonus session, from practice or campaign progression.
  (define session (make-bonus-session collision-buffers #:sound? (sounds?-ref)))

  ; simulation : (or/c #f world?)
  ;   The ball physics world belonging to the installed bonus session.
  (define simulation (bonus-session-world session))

  ; selected-slot : (integer-in 0 3)
  ;   The ball slot inspected by the diagnostics overlay.
  (define selected-slot 0)

  ; selection-box? : boolean?
  ;   The flag enabling an outline around the selected diagnostic ball.
  (define selection-box? #f)

  ; collisions? : boolean?
  ;   The flag enabling pixel-mask shield collision tests in the ball bonus.
  (define collisions? #t)

  ; player-hit? : boolean?
  ;   The flag enabling fighter-body hit detection in the ball bonus.
  (define player-hit? #t)

  ; progress : (or/c #f bonus-score?)
  ;   The ball bonus score model belonging to the installed bonus session.
  (define progress (bonus-session-score session))

  ; restart-until-ms : (or/c #f real?)
  ;   The monotonic deadline for the temporary audio reserve delay after restart.
  (define restart-until-ms #f)

  ; restart-trace-pending? : boolean?
  ;   The flag deferring trace recording until the restart audio reserve has drained.
  (define restart-trace-pending? #f)

  ; install-bonus-session! : (or/c #f bonus-session?) -> void?
  ;   Replaces the active ball session and its physics/score references, resetting the inspected ball
  ;   slot.
  (define (install-bonus-session! next)
    (set! session next)
    (set! simulation (and next (bonus-session-world next)))
    (set! progress (and next (bonus-session-score next)))
    (set! selected-slot 0))

  ; reset-bonus-session! : -> void?
  ;   Creates a fresh standalone ball bonus and resets the scenery models.
  (define (reset-bonus-session!)
    (install-bonus-session! (make-bonus-session collision-buffers #:sound? (sounds?-ref)))
    (reset-scenery!))

  ; reset-scene-timing! : -> void?
  ;   Clears frame-gap, catch-up and FPS measurements at a scene boundary.
  (define (reset-scene-timing!)
    (reset-timing-diagnostics!)
    (frame-count-set! 0)
    (callback-rate-set! 0.0)
    (fps-start-ms-set! (current-inexact-monotonic-milliseconds)))

  ; window-title : -> string?
  ;   Formats the visible scene name, practice/demo distinction and CPU/GPU renderer in the window
  ;   caption.
  (define (window-title)
    (format "IK+ — ~a (~a)"
            (case scene
              [(title) "Amiga Title"]
              [(fight) (if (demo-scene?) "Amiga Demo" "Amiga Fight")]
              [(highscores) "Amiga Top 50"]
              [(bonus) (if campaign "Amiga Ball Bonus" "Ball Bonus Practice")]
              [(bomb) (if campaign "Amiga Bomb Bonus" "Bomb Bonus Practice")])
            (if (gpu?-ref) "GPU" "CPU")))

  ; cancel-attract! : (or/c symbol? exact-positive-integer?) -> void?
  ;   Deactivates the idle loop and traces the reason when it was running.
  (define (cancel-attract! reason)
    (when (attract-active?)
      (attract-cancel! attract)
      (record-attract! 'attract-cancel reason)))

  ; finish-scene-change! : (or/c 'title 'fight 'bonus 'bomb 'highscores) [#:automatic? boolean?] ->
  ;     void?
  ;   Installs the scene selector, consumes held input, resets clocks and diagnostics, and refreshes
  ;   the caption, controls and frame.
  (define (finish-scene-change! next #:automatic? [automatic? #f])
    (set! scene next)
    (when (audio-trace-state-ref)
      (set-audio-trace-scene! (audio-trace-state-ref) next))
    (consume-scene-input!)
    (cond
      [automatic? (reset-pause-hud!)]
      [else
       (set! restart-trace-pending? #f)
       (set! restart-until-ms #f)
       (reset-pause!)])
    (reset-scene-timing!)
    (reset-clock!)
    (send (window-ref) set-label (window-title))
    (update-scene-controls!)
    (when (trace-state-ref)
      (define now (current-inexact-milliseconds))
      (if (title-scene?)
          (trace-title-span! 'scene-change now now)
          (trace-gui-span! (trace-state-ref) 'scene-change now now (list scene #f #f #f #f))))
    (refresh-labels!)
    (request-frame!)
    (when (attract-active?)
      (record-attract! 'attract-scene)))

  ; suspend-attract! : symbol? (or/c exn? string? #f) -> void?
  ;   Records and reports an idle-loop failure, then cancels further automatic transitions.
  (define (suspend-attract! failed-phase detail)
    (set! attract-error
          (if (exn? detail)
              (exn-message detail)
              detail))
    (eprintf "IK+ idle loop (~a): ~a\n" failed-phase attract-error)
    (record-attract! 'attract-error failed-phase)
    (cancel-attract! 'error))

  ; prepare-attract-assets! : -> boolean?
  ;   Ensures fight rendering and the Top 50 store are ready, cancelling the idle loop if preparation
  ;   fails.
  (define (prepare-attract-assets!)
    (with-handlers ([exn:fail? (lambda (e)
                                 (suspend-attract! 'assets e)
                                 #f)])
      (ensure-fight-art!)
      (cond
        [(ensure-score-store!) #t]
        [else
         (suspend-attract! 'assets (score-error-ref))
         #f])))

  ; fail-attract! : symbol? (or/c exn? string? #f) -> void?
  ;   Cancels a failed idle-loop stage and returns to a freshly presented title.
  (define (fail-attract! failed-phase detail)
    (suspend-attract! failed-phase detail)
    (enter-title! #:automatic? #t))

  ; enter-demo! : -> void?
  ;   Creates an all-computer fight, carries over title timing and switches the application to
  ;   automatic fight presentation.
  (define (enter-demo!)
    (with-handlers ([exn:fail? (lambda (e) (fail-attract! 'demo e))])
      (define next (make-attract-fight attract fight-bank fight-speed-choice (sounds?-ref)))
      (when title
        (set-fight-state-master! next (title-state-master title)))
      (close-title-presentation!)
      (effects-reset! (effects-ref))
      (set! fight next)
      (set! fight-error #f)
      (install-bonus-session! #f)
      (finish-scene-change! 'fight #:automatic? #t)))

  ; enter-bonus! : [#:fallback? boolean?] -> void?
  ;   Leaves title/setup and campaign state to start standalone ball practice with fresh physics and
  ;   scenery.
  (define (enter-bonus! #:fallback? [fallback? #f])
    (when (and (or (title-scene?) fallback?) (scene-open?))
      (cancel-attract! 'ball-practice)
      (leave-highscores!)
      (discard-campaign!)
      (match-sources-set! #f)
      (recovery-slot-set! #f)
      (set! setup #f)
      (close-title-presentation!)
      (effects-reset! (effects-ref))
      (reset-bonus-session!)
      (finish-scene-change! 'bonus)))

  ; enter-bomb! : -> void?
  ;   Prepares shared resources and switches from the title to a fresh standalone bomb session.
  (define (enter-bomb!)
    (when (and (title-scene?) (scene-open?) (prepare-fight-model! 1))
      (cancel-attract! 'bomb-practice)
      (set! setup #f)
      (close-title-presentation!)
      (effects-reset! (effects-ref))
      (discard-campaign!)
      (set! bomb-practice
            (make-bomb-session bomb-bank
                               fight-bank
                               #:seed bomb-seed
                               #:difficulty bomb-difficulty
                               #:sound? (sounds?-ref)))
      (set! bomb-current bomb-practice)
      (reset-scenery!)
      (finish-scene-change! 'bomb)))

  ; enter-fight! : [(or/c #f (vectorof (or/c #f 'keyboard exact-positive-integer?)))] -> void?
  ;   Leaves title or idle playback, installs human input assignments and starts a new fight campaign.
  (define (enter-fight! [sources #f])
    (when (and (scene-open?) (or (title-scene?) (attract-playback?)))
      (cancel-attract! 'campaign)
      (leave-highscores!)
      (discard-campaign!)
      (match-sources-set! sources)
      (recovery-slot-set! #f)
      (set! setup #f)
      (close-title-presentation!)
      (effects-reset! (effects-ref))
      (prepare-fight-model!)
      (install-bonus-session! #f)
      (finish-scene-change! 'fight)))

  ; choose-player-count! : symbol? -> void?
  ;   Changes the selected human count according to the title action and requests a redraw.
  (define (choose-player-count! action)
    (set! player-count (next-player-count player-count action))
    (request-frame!))

  ; start-selected-game! : (or/c 'keyboard exact-positive-integer?) -> void?
  ;   Starts solo play immediately or opens multiplayer device assignment using the initiating input
  ;   source.
  (define (start-selected-game! source)
    (when (and (scene-open?) (not setup) (or (title-scene?) (attract-playback?)))
      (when (attract-active?)
        (record-attract! 'attract-start source))
      (cond
        [(= player-count 1)
         (define sample (pad-sample source))
         (when sample
           (select-solo-pad! sample))
         (enter-fight!)]
        [else
         (define next (make-player-setup player-count source))
         (if (title-scene?)
             (begin
               (cancel-attract! 'player-setup)
               (replace-setup! next)
               (when (paused?-ref)
                 (change-pause! #f))
               (consume-scene-input! 'player-setup)
               (reset-clock!))
             (enter-title! #:setup next #:reason 'player-setup))])))

  ; replace-setup! : (or/c #f player-setup?) -> void?
  ;   Publishes changed player assignments and refreshes their trace, labels and display.
  (define (replace-setup! next)
    (unless (equal? setup next)
      (set! setup next)
      (trace-input! 'player-assignments 'setup)
      (refresh-labels!)
      (request-frame!)))

  ; setup-action! : (or/c 'keyboard exact-positive-integer?) symbol? [boolean?] -> boolean?
  ;   Applies a source's join, clear or confirm action and starts the fight only when assignment was
  ;   already ready.
  (define (setup-action! source action [can-start? #t])
    (define-values (next start?) (player-setup-act setup source action))
    (replace-setup! next)
    (and start?
         can-start?
         (begin
           (enter-fight! (player-setup-sources setup))
           #t)))

  ; enter-title! : [#:automatic? boolean?] [#:setup (or/c #f player-setup?)] [#:reason (or/c symbol?
  ;     exact-positive-integer?)] [#:fresh? boolean?] -> void?
  ;   Releases active scene state, resets the title with inherited timing and optionally starts the
  ;   idle loop or player assignment.
  (define (enter-title! #:automatic? [automatic? #f]
                        #:setup [next-setup #f]
                        #:reason [reason 'return-title]
                        #:fresh? [fresh? #f])
    (when (scene-open?)
      (define inherited-master
        (if fresh?
            0
            (cond
              [(score-session-ref) (highscore-session-master (score-session-ref))]
              [campaign (campaign-master campaign)]
              [fight (fight-state-master fight)]
              [title (title-state-master title)]
              [else 0])))
      (cond
        [(prepare-title-model!)
         (unless automatic?
           (cancel-attract! reason))
         (leave-highscores!)
         (cancel-periscope-capture!)
         (cancel-ambient-capture!)
         (effects-reset! (effects-ref))
         (discard-campaign!)
         (set! fight-error #f)
         (match-sources-set! #f)
         (recovery-slot-set! #f)
         (set! setup next-setup)
         (install-bonus-session! #f)
         (set! bomb-current #f)
         (when (fight-renderer-ref)
           (fight-renderer-close! (fight-renderer-ref)))
         (when (bomb-renderer-ref)
           (bomb-renderer-close! (bomb-renderer-ref)))
         (scenery-cancel-event! (scenery-state-ref))
         (title-reset! title #:master inherited-master)
         (when (and (not automatic?) (not setup) (not attract-error) (prepare-attract-assets!))
           (attract-activate! attract))
         (finish-scene-change! 'title #:automatic? automatic?)]
        [else (enter-bonus! #:fallback? #t)])))

  ; discard-campaign! : -> void?
  ;   Aborts any campaign handoff and clears the application references to its fight.
  (define (discard-campaign!)
    (when campaign
      (campaign-abort! campaign))
    (set! campaign #f)
    (set! fight #f))

  ; restart-bonus! : -> void?
  ;   Resets ball practice with a temporary audio-silence reserve around garbage collection, then
  ;   starts a new timed trace.
  (define (restart-bonus!)
    (unless restart-until-ms
      (cancel-periscope-capture!)
      (cancel-ambient-capture!)
      ;; Queue upcoming music across the explicit full collection.
      (define reserve-end (effects-reset! (effects-ref) #:before-gc? #t))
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

  ; restart-fight! : -> void?
  ;   The bank and renderer are reused.
  (define (restart-fight!)
    ;; The bank and renderer are reused. Restart does not force a full GC.
    (effects-reset! (effects-ref))
    (prepare-fight-model!)
    (install-bonus-session! #f)
    (set! bomb-current #f)
    (reset-scenery!)
    (finish-scene-change! 'fight)
    (trace-restart!))

  ; restart-scene! : -> void?
  ;   Replaces the active play session while preserving scene-specific restart and recording rules.
  (define (restart-scene!)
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
       (when (and (trace-state-ref) (title-scene?))
         (define now (current-inexact-milliseconds))
         (trace-title-span! 'title-restart now now))]
      [(highscore-scene?)
       (leave-highscores!)
       (restart-fight!)]
      [(or campaign (fight-scene?)) (restart-fight!)]
      [(bomb-scene?)
       (effects-reset! (effects-ref))
       (set! fight-error #f)
       (set! bomb-practice
             (make-bomb-session bomb-bank
                                fight-bank
                                #:seed bomb-seed
                                #:difficulty bomb-difficulty
                                #:sound? (sounds?-ref)))
       (set! bomb-current bomb-practice)
       (when (bomb-renderer-ref)
         (bomb-renderer-close! (bomb-renderer-ref)))
       (reset-scenery!)
       (reset-pause!)
       (reset-clock!)
       (trace-restart!)
       (refresh-labels!)
       (request-frame!)]
      [else (restart-bonus!)]))

  ; deflect-selected! : -> void?
  ;   Deliberately an injected debug action, NOT a simulated shield collision.
  (define (deflect-selected!)
    ;; Deliberately an injected debug action, NOT a simulated shield collision.
    (when (and (practice-bonus?) (vector-ref (world-balls simulation) selected-slot))
      (world-deflect! simulation selected-slot)
      (refresh-labels!)
      (request-frame!)))

  ; toggle-collisions! : -> void?
  ;   Toggles pixel-mask shield collisions only in standalone ball practice.
  (define (toggle-collisions!)
    (when (practice-bonus?)
      (set! collisions? (not collisions?))
      (refresh-labels!)
      (request-frame!)))

  ; toggle-player-hit! : -> void?
  ;   Toggles fighter-body hit detection only in standalone ball practice.
  (define (toggle-player-hit!)
    (when (practice-bonus?)
      (set! player-hit? (not player-hit?))
      (refresh-labels!)
      (request-frame!)))

  ; set-selection-box! : boolean? -> void?
  ;   Changes the selected-ball outline flag, synchronizes its checkbox and requests a redraw.
  (define (set-selection-box! enabled?)
    (set! selection-box? enabled?)
    (when (selection-box-control-ref)
      (send (selection-box-control-ref) set-value selection-box?))
    (request-frame!))

  ; toggle-selection-box! : -> void?
  ;   Inverts the selected-ball outline setting through the checkbox-synchronizing setter.
  (define (toggle-selection-box!)
    (set-selection-box! (not selection-box?)))

  ; initialize-scenes! : -> (or/c boolean? void?)
  ;   Prepares the directly requested fight, bomb or title scene, falling back to ball practice if
  ;   title resources fail.
  (define (initialize-scenes!)
    (cond
      [(and (fight-scene?) (not direct-demo?)) (prepare-fight-model!)]
      [(bomb-scene?)
       (prepare-fight-model!)
       (when bomb-bank
         (set! bomb-practice
               (make-bomb-session bomb-bank
                                  fight-bank
                                  #:seed bomb-seed
                                  #:difficulty bomb-difficulty
                                  #:sound? (sounds?-ref)))
         (set! bomb-current bomb-practice)
         (set! campaign #f)
         (set! fight #f))]
      [(and (title-scene?) (not (prepare-title-model!))) (set! scene 'bonus)]))

  ; player-count-ref : -> (integer-in 1 3)
  ;   Returns the selected number of human fighters, from one to three.
  (define (player-count-ref)
    player-count)

  ; setup-ref : -> (or/c #f player-setup?)
  ;   Returns the pre-match assignment screen for joining human players.
  (define (setup-ref)
    setup)

  ; scene-ref : -> (or/c 'title 'fight 'bonus 'bomb 'highscores)
  ;   Returns the active presentation selector, such as title, fight, bonus, bomb or highscores.
  (define (scene-ref)
    scene)

  ; title-ref : -> (or/c #f title-state?)
  ;   Returns the title animation model, or #f when its presentation is not active.
  (define (title-ref)
    title)

  ; title-unavailable?-set! : boolean? -> void?
  ;   Replaces the flag preventing repeated initialization attempts after a title resource failure.
  (define (title-unavailable?-set! value)
    (set! title-unavailable? value))

  ; title-start-ms-ref : -> (or/c #f real?)
  ;   Returns the monotonic deadline for starting the title animation in sync with audio.
  (define (title-start-ms-ref)
    title-start-ms)

  ; title-start-ms-set! : (or/c #f real?) -> void?
  ;   Replaces the monotonic deadline for starting the title animation in sync with audio.
  (define (title-start-ms-set! value)
    (set! title-start-ms value))

  ; attract-ref : -> attract-session?
  ;   Returns the idle-demo session controlling the title, computer fight and Top 50 cycle.
  (define (attract-ref)
    attract)

  ; attract-error-ref : -> (or/c #f string?)
  ;   Returns the latest failure preventing the idle-demo sequence from running.
  (define (attract-error-ref)
    attract-error)

  ; campaign-ref : -> (or/c #f campaign?)
  ;   Returns the match progression state coordinating fights and bonus turns.
  (define (campaign-ref)
    campaign)

  ; fight-ref : -> (or/c #f fight-state?)
  ;   Returns the active fight simulation, or #f before a fight has been prepared.
  (define (fight-ref)
    fight)

  ; fight-bank-ref : -> (or/c #f fight-bank?)
  ;   Returns the decoded original fighter animation and control tables.
  (define (fight-bank-ref)
    fight-bank)

  ; bomb-practice-ref : -> (or/c #f bomb-session?)
  ;   Returns the standalone bomb session used outside campaign progression.
  (define (bomb-practice-ref)
    bomb-practice)

  ; bomb-current-ref : -> (or/c #f bomb-session?)
  ;   Returns the bomb session currently presented, from practice or campaign progression.
  (define (bomb-current-ref)
    bomb-current)

  ; bomb-current-set! : (or/c #f bomb-session?) -> void?
  ;   Replaces the bomb session currently presented, from practice or campaign progression.
  (define (bomb-current-set! value)
    (set! bomb-current value))

  ; fight-error-ref : -> (or/c #f string?)
  ;   Returns the error text shown when fight resources or initialization fail.
  (define (fight-error-ref)
    fight-error)

  ; fight-error-set! : (or/c #f string?) -> void?
  ;   Replaces the error text shown when fight resources or initialization fail.
  (define (fight-error-set! value)
    (set! fight-error value))

  ; fight-speed-choice-ref : -> (integer-in 0 4)
  ;   Returns the selected fight speed used when preparing a new fight.
  (define (fight-speed-choice-ref)
    fight-speed-choice)

  ; session-ref : -> (or/c #f bonus-session?)
  ;   Returns the installed ball bonus session, from practice or campaign progression.
  (define (session-ref)
    session)

  ; simulation-ref : -> (or/c #f world?)
  ;   Returns the ball physics world belonging to the installed bonus session.
  (define (simulation-ref)
    simulation)

  ; selected-slot-ref : -> (integer-in 0 3)
  ;   Returns the ball slot inspected by the diagnostics overlay.
  (define (selected-slot-ref)
    selected-slot)

  ; selection-box?-ref : -> boolean?
  ;   Returns the flag enabling an outline around the selected diagnostic ball.
  (define (selection-box?-ref)
    selection-box?)

  ; collisions?-ref : -> boolean?
  ;   Returns the flag enabling pixel-mask shield collision tests in the ball bonus.
  (define (collisions?-ref)
    collisions?)

  ; player-hit?-ref : -> boolean?
  ;   Returns the flag enabling fighter-body hit detection in the ball bonus.
  (define (player-hit?-ref)
    player-hit?)

  ; progress-ref : -> (or/c #f bonus-score?)
  ;   Returns the ball bonus score model belonging to the installed bonus session.
  (define (progress-ref)
    progress)

  ; restart-until-ms-ref : -> (or/c #f real?)
  ;   Returns the monotonic deadline for the temporary audio reserve delay after restart.
  (define (restart-until-ms-ref)
    restart-until-ms)

  ; restart-until-ms-set! : (or/c #f real?) -> void?
  ;   Replaces the monotonic deadline for the temporary audio reserve delay after restart.
  (define (restart-until-ms-set! value)
    (set! restart-until-ms value))

  ; restart-trace-pending?-ref : -> boolean?
  ;   Returns the flag deferring trace recording until the restart audio reserve has drained.
  (define (restart-trace-pending?-ref)
    restart-trace-pending?)

  ; restart-trace-pending?-set! : boolean? -> void?
  ;   Replaces the flag deferring trace recording until the restart audio reserve has drained.
  (define (restart-trace-pending?-set! value)
    (set! restart-trace-pending? value))

  ; set-fight-speed! : (integer-in 0 4) -> void?
  ;   Selects the fight speed, applies it to an existing fight and refreshes the visible controls.
  (define (set-fight-speed! choice)
    (set! fight-speed-choice choice)
    (when fight
      (fight-set-speed! fight fight-speed-choice))
    (refresh-labels!)
    (request-frame!))

  ; select-ball! : (integer-in 0 3) -> void?
  ;   Selects the inspected ball and refreshes both its diagnostics and its optional outline.
  (define (select-ball! slot)
    (set! selected-slot slot)
    (refresh-labels!)
    (request-frame!))

  (scene-controller set-fight-speed!
                    select-ball!
                    attract-active?
                    attract-error-ref
                    attract-playback?
                    attract-ref
                    bomb-current-ref
                    bomb-current-set!
                    bomb-practice-ref
                    bomb-scene?
                    bonus-scene?
                    campaign-ref
                    cancel-attract!
                    choose-player-count!
                    collisions?-ref
                    deflect-selected!
                    demo-scene?
                    discard-campaign!
                    ensure-fight-art!
                    enter-bomb!
                    enter-bonus!
                    enter-demo!
                    enter-title!
                    fail-attract!
                    fight-bank-ref
                    fight-error-ref
                    fight-error-set!
                    fight-ref
                    fight-scene?
                    fight-speed-choice-ref
                    finish-scene-change!
                    highscore-scene?
                    initialize-scenes!
                    install-bonus-session!
                    player-count-ref
                    player-hit?-ref
                    practice-bomb?
                    practice-bonus?
                    prepare-attract-assets!
                    progress-ref
                    replace-setup!
                    restart-scene!
                    restart-trace-pending?-ref
                    restart-trace-pending?-set!
                    restart-until-ms-ref
                    restart-until-ms-set!
                    scene-ref
                    selected-slot-ref
                    selection-box?-ref
                    session-ref
                    set-selection-box!
                    setup-action!
                    setup-ref
                    simulation-ref
                    start-selected-game!
                    title-ref
                    title-scene?
                    title-start-ms-ref
                    title-start-ms-set!
                    title-unavailable?-set!
                    toggle-collisions!
                    toggle-player-hit!
                    toggle-selection-box!
                    window-title))
