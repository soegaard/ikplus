#lang racket

;;; App / Scenes
;; Owns active scene state, campaign transitions, restart and title/setup selection.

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
         (only-in "../fight/state.rkt" fight-state-tick fight-state-master set-fight-state-master!
                  fight-display fight-display-hud fight-hud fight-hud-phase fight-hud-scores)
         "../audio/audio-trace.rkt"
         "../audio/effects-engine.rkt"
         "../scenery/session.rkt"
         "../bonus/ball/world.rkt"
         "../bonus/ball/session.rkt"
         "../bonus/ball/collision.rkt")
(require racket/unit
         "interfaces.rkt"
         "state-link.rkt")

(provide scenes@)

; scenes@ : unit?
;   Owns scenes state and callbacks for one application instance.
(define-unit scenes@
  (import configuration^ ambient^ audio^ clock^ diagnostics^ input^ lifecycle^ pause^
          periscope^ presenter^ scenery^ scores^ timing^ trace^ window^)
  (export scenes^)

  ; audio-trace-state : syntax
  ;   Reads and writes audio trace state through its owning component; introduces no copied state.
  (define-state-link audio-trace-state audio-trace-state-ref audio-trace-state-set!)

  ; bomb-renderer : syntax
  ;   Reads and writes bomb renderer through its owning component; introduces no copied state.
  (define-state-link bomb-renderer bomb-renderer-ref bomb-renderer-set!)

  ; callback-rate : syntax
  ;   Reads and writes callback rate through its owning component; introduces no copied state.
  (define-state-link callback-rate callback-rate-ref callback-rate-set!)

  ; effects : syntax
  ;   Reads and writes effects through its owning component; introduces no copied state.
  (define-state-link effects effects-ref effects-set!)

  ; fight-renderer : syntax
  ;   Reads and writes fight renderer through its owning component; introduces no copied state.
  (define-state-link fight-renderer fight-renderer-ref fight-renderer-set!)

  ; fps-start-ms : syntax
  ;   Reads and writes fps start ms through its owning component; introduces no copied state.
  (define-state-link fps-start-ms fps-start-ms-ref fps-start-ms-set!)

  ; frame-count : syntax
  ;   Reads and writes frame count through its owning component; introduces no copied state.
  (define-state-link frame-count frame-count-ref frame-count-set!)

  ; gpu? : syntax
  ;   Reads and writes gpu through its owning component; introduces no copied state.
  (define-state-link gpu? gpu?-ref gpu?-set!)

  ; match-sources : syntax
  ;   Reads and writes match sources through its owning component; introduces no copied state.
  (define-state-link match-sources match-sources-ref match-sources-set!)

  ; paused? : syntax
  ;   Reads and writes paused through its owning component; introduces no copied state.
  (define-state-link paused? paused?-ref paused?-set!)

  ; recovery-slot : syntax
  ;   Reads and writes recovery slot through its owning component; introduces no copied state.
  (define-state-link recovery-slot recovery-slot-ref recovery-slot-set!)

  ; scenery-state : syntax
  ;   Reads and writes scenery state through its owning component; introduces no copied state.
  (define-state-link scenery-state scenery-state-ref scenery-state-set!)

  ; score-error : syntax
  ;   Reads and writes score error through its owning component; introduces no copied state.
  (define-state-link score-error score-error-ref score-error-set!)

  ; score-session : syntax
  ;   Reads and writes score session through its owning component; introduces no copied state.
  (define-state-link score-session score-session-ref score-session-set!)

  ; selection-box-control : syntax
  ;   Reads and writes selection box control through its owning component; introduces no copied
  ;   state.
  (define-state-link selection-box-control selection-box-control-ref selection-box-control-set!)

  ; sounds? : syntax
  ;   Reads and writes sounds through its owning component; introduces no copied state.
  (define-state-link sounds? sounds?-ref sounds?-set!)

  ; title-renderer : syntax
  ;   Reads and writes title renderer through its owning component; introduces no copied state.
  (define-state-link title-renderer title-renderer-ref title-renderer-set!)

  ; trace-state : syntax
  ;   Reads and writes trace state through its owning component; introduces no copied state.
  (define-state-link trace-state trace-state-ref trace-state-set!)

  ; window : syntax
  ;   Reads and writes window through its owning component; introduces no copied state.
  (define-state-link window window-ref window-set!)

  ; direct-setup? : any/c
  ;   Holds direct setup for the operations in this module.
  (define direct-setup? (and direct-fight? (> initial-player-count 1)))

  ; player-count : any/c
  ;   Holds player count for the operations in this module.
  (define player-count initial-player-count)

  ; setup : any/c
  ;   Holds setup for the operations in this module.
  (define setup (and direct-setup? (make-player-setup player-count)))

  ; collision-buffers : any/c
  ;   Holds collision buffers for the operations in this module.
  (define collision-buffers (load-visible-collision-masks))

  ; scene : any/c
  ;   Holds scene for the operations in this module.
  (define scene
    (cond [direct-bomb? 'bomb]
          [direct-highscores? 'highscores]
          [direct-demo? 'fight]
          [else (initial-scene skip-title? auto-periscope-capture? auto-ambient-capture?
                               initial-ambient (and direct-fight? (not direct-setup?)))]))

  ; title : any/c
  ;   Initializes title before this component begins servicing events.
  (define title #f)

  ; title-unavailable? : any/c
  ;   Initializes title unavailable before this component begins servicing events.
  (define title-unavailable? #f)

  ; title-start-ms : any/c
  ;   Initializes title start ms before this component begins servicing events.
  (define title-start-ms #f)

  ; title-scene? : -> boolean?
  ;   Tests whether title scene holds for the supplied state.
  (define (title-scene?) (eq? scene 'title))

  ; fight-scene? : -> boolean?
  ;   Tests whether fight scene holds for the supplied state.
  (define (fight-scene?) (eq? scene 'fight))

  ; bonus-scene? : -> boolean?
  ;   Tests whether bonus scene holds for the supplied state.
  (define (bonus-scene?) (eq? scene 'bonus))

  ; bomb-scene? : -> boolean?
  ;   Tests whether bomb scene holds for the supplied state.
  (define (bomb-scene?) (eq? scene 'bomb))

  ; highscore-scene? : -> boolean?
  ;   Tests whether highscore scene holds for the supplied state.
  (define (highscore-scene?) (eq? scene 'highscores))

  ; attract : any/c
  ;   Holds attract for the operations in this module.
  (define attract (make-attract-session fight-seed))

  ; attract-error : any/c
  ;   Initializes attract error before this component begins servicing events.
  (define attract-error #f)

  ; attract-active? : -> boolean?
  ;   Tests whether attract active holds for the supplied state.
  (define (attract-active?) (not (eq? (attract-session-phase attract) 'inactive)))

  ; attract-playback? : -> any/c
  ;   Tests whether attract playback holds for the supplied state.
  (define (attract-playback?) (memq (attract-session-phase attract) '(demo scores)))

  ; demo-scene? : -> any/c
  ;   Tests whether demo scene holds for the supplied state.
  (define (demo-scene?) (and (fight-scene?) (eq? (attract-session-phase attract) 'demo)))

  ; practice-bonus? : -> any/c
  ;   Tests whether practice bonus holds for the supplied state.
  (define (practice-bonus?) (and (bonus-scene?) (not campaign)))

  ; practice-bomb? : -> any/c
  ;   Tests whether practice bomb holds for the supplied state.
  (define (practice-bomb?) (and (bomb-scene?) (not campaign)))

  ; campaign : any/c
  ;   Initializes campaign before this component begins servicing events.
  (define campaign #f)

  ; fight : any/c
  ;   Initializes fight before this component begins servicing events.
  (define fight #f)

  ; fight-bank : any/c
  ;   Initializes fight bank before this component begins servicing events.
  (define fight-bank #f)

  ; bomb-bank : any/c
  ;   Initializes bomb bank before this component begins servicing events.
  (define bomb-bank #f)

  ; bomb-practice : any/c
  ;   Initializes bomb practice before this component begins servicing events.
  (define bomb-practice #f)

  ; bomb-current : any/c
  ;   Initializes bomb current before this component begins servicing events.
  (define bomb-current #f)

  ; fight-error : any/c
  ;   Initializes fight error before this component begins servicing events.
  (define fight-error #f)

  ; fight-speed-choice : any/c
  ;   Holds fight speed choice for the operations in this module.
  (define fight-speed-choice initial-fight-speed)

  ; ensure-fight-art! : -> void?
  ;   Ensures fight art in the component-owned state.
  (define (ensure-fight-art!)
    (unless fight-bank (set! fight-bank (load-fight-bank)))
    (unless fight-renderer (set! fight-renderer (make-fight-renderer fight-bank))))

  ; prepare-fight-model! : [any/c] -> boolean?
  ;   Applies prepare fight model to the supplied mutable state.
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
                                                   #:master (if title (title-state-master
                                                                       title) 0)
                                                   #:humans (player-roster count) #:rules
                                                   (player-rules count)
                                                   #:sound? sounds? #:bomb-bank bomb-bank))
             (set! fight (campaign-fight campaign))])
      (set! fight-error #f)
      #t))

  ; prepare-title-model! : -> any/c
  ;   Applies prepare title model to the component-owned state.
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

  ; session : any/c
  ;   Holds session for the operations in this module.
  (define session (make-bonus-session collision-buffers #:sound? sounds?))

  ; simulation : any/c
  ;   Holds simulation for the operations in this module.
  (define simulation (bonus-session-world session))

  ; selected-slot : any/c
  ;   Defines selected slot in the representation used by this module.
  (define selected-slot 0)

  ; selection-box? : any/c
  ;   Initializes selection box before this component begins servicing events.
  (define selection-box? #f)

  ; collisions? : any/c
  ;   Initializes collisions before this component begins servicing events.
  (define collisions? #t)

  ; player-hit? : any/c
  ;   Initializes player hit before this component begins servicing events.
  (define player-hit? #t)

  ; progress : any/c
  ;   Holds progress for the operations in this module.
  (define progress (bonus-session-score session))

  ; restart-until-ms : any/c
  ;   Initializes restart until ms before this component begins servicing events.
  (define restart-until-ms #f)

  ; restart-trace-pending? : any/c
  ;   Initializes restart trace pending before this component begins servicing events.
  (define restart-trace-pending? #f)

  ; install-bonus-session! : any/c -> void?
  ;   Applies install bonus session to the supplied mutable state.
  (define (install-bonus-session! next)
    (set! session next)
    (set! simulation (and next (bonus-session-world next)))
    (set! progress (and next (bonus-session-score next)))
    (set! selected-slot 0))

  ; reset-bonus-session! : -> any/c
  ;   Resets bonus session in the component-owned state.
  (define (reset-bonus-session!)
    (install-bonus-session! (make-bonus-session collision-buffers #:sound? sounds?))
    (reset-scenery!))

  ; reset-scene-timing! : -> void?
  ;   Resets scene timing in the component-owned state.
  (define (reset-scene-timing!)
    (reset-timing-diagnostics!)
    (set! frame-count 0)
    (set! callback-rate 0.0)
    (set! fps-start-ms (current-inexact-monotonic-milliseconds)))

  ; window-title : -> string?
  ;   Returns window title for the supplied state or lookup arguments.
  (define (window-title)
    (format "IK+ — ~a (~a)" (case scene
                              [(title) "Amiga Title"]
                              [(fight) (if (demo-scene?) "Amiga Demo" "Amiga Fight")]
                              [(highscores) "Amiga Top 50"]
                              [(bonus) (if campaign "Amiga Ball Bonus" "Ball Bonus Practice")]
                              [(bomb) (if campaign "Amiga Bomb Bonus" "Bomb Bonus Practice")])
            (if gpu? "GPU" "CPU")))

  ; cancel-attract! : any/c -> void?
  ;   Cancels attract in the supplied mutable state.
  (define (cancel-attract! reason)
    (when (attract-active?)
      (attract-cancel! attract)
      (record-attract! 'attract-cancel reason)))

  ; finish-scene-change! : any/c [#:automatic? boolean?] -> void?
  ;   Completes scene change in the supplied mutable state.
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

  ; suspend-attract! : any/c any/c -> any/c
  ;   Applies suspend attract to the supplied mutable state.
  (define (suspend-attract! failed-phase detail)
    (set! attract-error (if (exn? detail) (exn-message detail) detail))
    (eprintf "IK+ idle loop (~a): ~a\n" failed-phase attract-error)
    (record-attract! 'attract-error failed-phase)
    (cancel-attract! 'error))

  ; prepare-attract-assets! : -> boolean?
  ;   Applies prepare attract assets to the component-owned state.
  (define (prepare-attract-assets!)
    (with-handlers ([exn:fail? (lambda (e) (suspend-attract! 'assets e) #f)])
      (ensure-fight-art!)
      (cond [(ensure-score-store!) #t]
            [else (suspend-attract! 'assets score-error) #f])))

  ; fail-attract! : any/c any/c -> any/c
  ;   Applies fail attract to the supplied mutable state.
  (define (fail-attract! failed-phase detail)
    (suspend-attract! failed-phase detail)
    (enter-title! #:automatic? #t))

  ; enter-demo! : -> any/c
  ;   Enters demo in the component-owned state.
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

  ; enter-bonus! : [#:fallback? boolean?] -> void?
  ;   Enters bonus in the supplied mutable state.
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

  ; enter-bomb! : -> void?
  ;   Enters bomb in the component-owned state.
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

  ; enter-fight! : [any/c] -> void?
  ;   Enters fight in the supplied mutable state.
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

  ; choose-player-count! : any/c -> any/c
  ;   Chooses player count in the supplied mutable state.
  (define (choose-player-count! action)
    (set! player-count (next-player-count player-count action))
    (request-frame!))

  ; start-selected-game! : any/c -> void?
  ;   Starts selected game in the supplied mutable state.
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

  ; replace-setup! : any/c -> void?
  ;   Applies replace setup to the supplied mutable state.
  (define (replace-setup! next)
    (unless (equal? setup next)
      (set! setup next)
      (trace-input! 'player-assignments 'setup)
      (refresh-labels!)
      (request-frame!)))

  ; setup-action! : any/c any/c [boolean?] -> any/c
  ;   Applies setup action to the supplied mutable state.
  (define (setup-action! source action [can-start? #t])
    (define-values (next start?) (player-setup-act setup source action))
    (replace-setup! next)
    (and start? can-start? (begin (enter-fight! (player-setup-sources setup)) #t)))

  ; enter-title! : [#:automatic? boolean?] [#:setup any/c] [#:reason symbol?] [#:fresh? boolean?] ->
  ;     void?
  ;   Enters title in the supplied mutable state.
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

  ; discard-campaign! : -> void?
  ;   Applies discard campaign to the component-owned state.
  (define (discard-campaign!)
    (when campaign (campaign-abort! campaign))
    (set! campaign #f)
    (set! fight #f))

  ; restart-bonus! : -> void?
  ;   Applies restart bonus to the component-owned state.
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

  ; restart-fight! : -> any/c
  ;   The bank and renderer are reused.
  (define (restart-fight!)
    ;; The bank and renderer are reused. Restart does not force a full GC.
    (effects-reset! effects)
    (prepare-fight-model!)
    (install-bonus-session! #f)
    (set! bomb-current #f)
    (reset-scenery!)
    (finish-scene-change! 'fight)
    (trace-restart!))

  ; restart! : -> any/c
  ;   Replaces the active play session while preserving scene-specific restart and recording rules.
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

  ; deflect-selected! : -> void?
  ;   Deliberately an injected debug action, NOT a simulated shield collision.
  (define (deflect-selected!)
    ;; Deliberately an injected debug action, NOT a simulated shield collision.
    (when (and (practice-bonus?) (vector-ref (world-balls simulation) selected-slot))
      (world-deflect! simulation selected-slot)
      (refresh-labels!)
      (request-frame!)))

  ; toggle-collisions! : -> void?
  ;   Toggles collisions in the component-owned state.
  (define (toggle-collisions!)
    (when (practice-bonus?)
      (set! collisions? (not collisions?))
      (refresh-labels!)
      (request-frame!)))

  ; toggle-player-hit! : -> void?
  ;   Toggles player hit in the component-owned state.
  (define (toggle-player-hit!)
    (when (practice-bonus?)
      (set! player-hit? (not player-hit?))
      (refresh-labels!)
      (request-frame!)))

  ; set-selection-box! : boolean? -> any/c
  ;   Updates selection box in the supplied mutable state.
  (define (set-selection-box! enabled?)
    (set! selection-box? enabled?)
    (when selection-box-control
      (send selection-box-control set-value selection-box?))
    (request-frame!))

  ; toggle-selection-box! : -> any/c
  ;   Toggles selection box in the component-owned state.
  (define (toggle-selection-box!) (set-selection-box! (not selection-box?)))

  ; initialize-scenes! : -> any/c
  ;   Applies initialize scenes to the component-owned state.
  (define (initialize-scenes!)
    (cond [(and (fight-scene?) (not direct-demo?)) (prepare-fight-model!)]
          [(bomb-scene?) (prepare-fight-model!)
                         (when bomb-bank
                           (set! bomb-practice
                                 (make-bomb-session bomb-bank fight-bank #:seed bomb-seed
                                                    #:difficulty bomb-difficulty #:sound?
                                                    sounds?))
                           (set! bomb-current bomb-practice)
                           (set! campaign #f) (set! fight #f))]
          [(and (title-scene?) (not (prepare-title-model!))) (set! scene 'bonus)]))

  ; player-count-ref : -> any/c
  ;   Reads the current player count from this component.
  (define (player-count-ref) player-count)

  ; player-count-set! : any/c -> void?
  ;   Replaces this component’s player count with the supplied value.
  (define (player-count-set! value) (set! player-count value))

  ; setup-ref : -> any/c
  ;   Reads the current setup from this component.
  (define (setup-ref) setup)

  ; setup-set! : any/c -> void?
  ;   Replaces this component’s setup with the supplied value.
  (define (setup-set! value) (set! setup value))

  ; scene-ref : -> any/c
  ;   Reads the current scene from this component.
  (define (scene-ref) scene)

  ; scene-set! : any/c -> void?
  ;   Replaces this component’s scene with the supplied value.
  (define (scene-set! value) (set! scene value))

  ; title-ref : -> any/c
  ;   Reads the current title from this component.
  (define (title-ref) title)

  ; title-set! : any/c -> void?
  ;   Replaces this component’s title with the supplied value.
  (define (title-set! value) (set! title value))

  ; title-unavailable?-ref : -> any/c
  ;   Reads the current title unavailable from this component.
  (define (title-unavailable?-ref) title-unavailable?)

  ; title-unavailable?-set! : any/c -> void?
  ;   Replaces this component’s title unavailable with the supplied value.
  (define (title-unavailable?-set! value) (set! title-unavailable? value))

  ; title-start-ms-ref : -> any/c
  ;   Reads the current title start ms from this component.
  (define (title-start-ms-ref) title-start-ms)

  ; title-start-ms-set! : any/c -> void?
  ;   Replaces this component’s title start ms with the supplied value.
  (define (title-start-ms-set! value) (set! title-start-ms value))

  ; attract-ref : -> any/c
  ;   Reads the current attract from this component.
  (define (attract-ref) attract)

  ; attract-set! : any/c -> void?
  ;   Replaces this component’s attract with the supplied value.
  (define (attract-set! value) (set! attract value))

  ; attract-error-ref : -> any/c
  ;   Reads the current attract error from this component.
  (define (attract-error-ref) attract-error)

  ; attract-error-set! : any/c -> void?
  ;   Replaces this component’s attract error with the supplied value.
  (define (attract-error-set! value) (set! attract-error value))

  ; campaign-ref : -> any/c
  ;   Reads the current campaign from this component.
  (define (campaign-ref) campaign)

  ; campaign-set! : any/c -> void?
  ;   Replaces this component’s campaign with the supplied value.
  (define (campaign-set! value) (set! campaign value))

  ; fight-ref : -> any/c
  ;   Reads the current fight from this component.
  (define (fight-ref) fight)

  ; fight-set! : any/c -> void?
  ;   Replaces this component’s fight with the supplied value.
  (define (fight-set! value) (set! fight value))

  ; fight-bank-ref : -> any/c
  ;   Reads the current fight bank from this component.
  (define (fight-bank-ref) fight-bank)

  ; fight-bank-set! : any/c -> void?
  ;   Replaces this component’s fight bank with the supplied value.
  (define (fight-bank-set! value) (set! fight-bank value))

  ; bomb-practice-ref : -> any/c
  ;   Reads the current bomb practice from this component.
  (define (bomb-practice-ref) bomb-practice)

  ; bomb-practice-set! : any/c -> void?
  ;   Replaces this component’s bomb practice with the supplied value.
  (define (bomb-practice-set! value) (set! bomb-practice value))

  ; bomb-current-ref : -> any/c
  ;   Reads the current bomb current from this component.
  (define (bomb-current-ref) bomb-current)

  ; bomb-current-set! : any/c -> void?
  ;   Replaces this component’s bomb current with the supplied value.
  (define (bomb-current-set! value) (set! bomb-current value))

  ; fight-error-ref : -> any/c
  ;   Reads the current fight error from this component.
  (define (fight-error-ref) fight-error)

  ; fight-error-set! : any/c -> void?
  ;   Replaces this component’s fight error with the supplied value.
  (define (fight-error-set! value) (set! fight-error value))

  ; fight-speed-choice-ref : -> any/c
  ;   Reads the current fight speed choice from this component.
  (define (fight-speed-choice-ref) fight-speed-choice)

  ; fight-speed-choice-set! : any/c -> void?
  ;   Replaces this component’s fight speed choice with the supplied value.
  (define (fight-speed-choice-set! value) (set! fight-speed-choice value))

  ; session-ref : -> any/c
  ;   Reads the current session from this component.
  (define (session-ref) session)

  ; session-set! : any/c -> void?
  ;   Replaces this component’s session with the supplied value.
  (define (session-set! value) (set! session value))

  ; simulation-ref : -> any/c
  ;   Reads the current simulation from this component.
  (define (simulation-ref) simulation)

  ; simulation-set! : any/c -> void?
  ;   Replaces this component’s simulation with the supplied value.
  (define (simulation-set! value) (set! simulation value))

  ; selected-slot-ref : -> any/c
  ;   Reads the current selected slot from this component.
  (define (selected-slot-ref) selected-slot)

  ; selected-slot-set! : any/c -> void?
  ;   Replaces this component’s selected slot with the supplied value.
  (define (selected-slot-set! value) (set! selected-slot value))

  ; selection-box?-ref : -> any/c
  ;   Reads the current selection box from this component.
  (define (selection-box?-ref) selection-box?)

  ; selection-box?-set! : any/c -> void?
  ;   Replaces this component’s selection box with the supplied value.
  (define (selection-box?-set! value) (set! selection-box? value))

  ; collisions?-ref : -> any/c
  ;   Reads the current collisions from this component.
  (define (collisions?-ref) collisions?)

  ; collisions?-set! : any/c -> void?
  ;   Replaces this component’s collisions with the supplied value.
  (define (collisions?-set! value) (set! collisions? value))

  ; player-hit?-ref : -> any/c
  ;   Reads the current player hit from this component.
  (define (player-hit?-ref) player-hit?)

  ; player-hit?-set! : any/c -> void?
  ;   Replaces this component’s player hit with the supplied value.
  (define (player-hit?-set! value) (set! player-hit? value))

  ; progress-ref : -> any/c
  ;   Reads the current progress from this component.
  (define (progress-ref) progress)

  ; progress-set! : any/c -> void?
  ;   Replaces this component’s progress with the supplied value.
  (define (progress-set! value) (set! progress value))

  ; restart-until-ms-ref : -> any/c
  ;   Reads the current restart until ms from this component.
  (define (restart-until-ms-ref) restart-until-ms)

  ; restart-until-ms-set! : any/c -> void?
  ;   Replaces this component’s restart until ms with the supplied value.
  (define (restart-until-ms-set! value) (set! restart-until-ms value))

  ; restart-trace-pending?-ref : -> any/c
  ;   Reads the current restart trace pending from this component.
  (define (restart-trace-pending?-ref) restart-trace-pending?)

  ; restart-trace-pending?-set! : any/c -> void?
  ;   Replaces this component’s restart trace pending with the supplied value.
  (define (restart-trace-pending?-set! value) (set! restart-trace-pending? value)))
