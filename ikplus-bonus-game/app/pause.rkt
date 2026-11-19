#lang racket

;;; Application / Pause, Freeze and Manual Stepping

;; Coordinates two different pauses: the fight model's continuing animated dance and a complete
;; application freeze. The exported pause@ unit supplies pause^, synchronizing those modes with input
;; release gates, audio and elapsed-time accumulation.
;;
;; pause-control records full-freeze reason/revision, while fight pause requests are latched until a
;; publication boundary. Missing player devices prevent resume. A separate wall-clock reference can
;; blink the pause HUD without stepping a frozen model. Scene changes reset these clocks so
;; accumulated time cannot become an unintended catch-up burst.
;;
;; toggle-pause! chooses animated or full pause; change-pause! applies a reasoned freeze/resume.
;; advance-one! performs one permitted silent manual service, and next-spawn! advances bounded
;; ball-practice steps to the next birth. reset-pause!, cancel-fight-pause-request! and the pause-HUD
;; helpers restore consistent transition state.

(require racket/class
         "../game/pause-control.rkt"
         "../diagnostics/event-trace.rkt"
         "../fight/session.rkt"
         "../campaign/session.rkt"
         "../highscore/session.rkt"
         (only-in "../fight/state.rkt" fight-state-tick fight-state-master set-fight-state-master!
                  fight-display fight-display-hud fight-hud fight-hud-phase fight-hud-scores)
         "../bonus/ball/world.rkt"
         "../bonus/ball/session.rkt")
(require racket/unit
         "interfaces.rkt"
         "state-link.rkt")

(provide pause@)

; pause@ : unit?
;   Coordinates manual freezes, animated fight pause and audio/clock/input synchronization.
(define-unit pause@
  (import configuration^ audio^ clock^ diagnostics^ input^ presenter^ scenes^ scores^
          service^ timing^ trace^)
  (export pause^)

  ; attract : syntax
  ;   Shared access to the idle-demo session controlling the title, computer fight and Top 50 cycle.
  (define-state-link attract attract-ref attract-set!)

  ; campaign : syntax
  ;   Shared access to the match progression state coordinating fights and bonus turns.
  (define-state-link campaign campaign-ref campaign-set!)

  ; controller-disconnected? : syntax
  ;   Shared access to the flag recording a controller loss that requires play to pause.
  (define-state-link controller-disconnected? controller-disconnected?-ref
    controller-disconnected?-set!)

  ; fight : syntax
  ;   Shared access to the active fight simulation, or #f before a fight has been prepared.
  (define-state-link fight fight-ref fight-set!)

  ; last-render-finished-ms : syntax
  ;   Shared access to the previous running frame's monotonic completion time, or #f after a pause or
  ;   reset.
  (define-state-link last-render-finished-ms last-render-finished-ms-ref
    last-render-finished-ms-set!)

  ; pause-button : syntax
  ;   Shared access to the diagnostics button whose label alternates between Pause and Resume.
  (define-state-link pause-button pause-button-ref pause-button-set!)

  ; recovery-slot : syntax
  ;   Shared access to the human fighter slot waiting for a replacement input device, or #f.
  (define-state-link recovery-slot recovery-slot-ref recovery-slot-set!)

  ; score-origin : syntax
  ;   Shared access to the reason for showing the Top 50: manual browsing, campaign completion or
  ;   attract mode.
  (define-state-link score-origin score-origin-ref score-origin-set!)

  ; score-session : syntax
  ;   Shared access to the Top 50 browsing and joystick initials-entry state.
  (define-state-link score-session score-session-ref score-session-set!)

  ; session : syntax
  ;   Shared access to the installed ball bonus session, from practice or campaign progression.
  (define-state-link session session-ref session-set!)

  ; simulation : syntax
  ;   Shared access to the ball physics world belonging to the installed bonus session.
  (define-state-link simulation simulation-ref simulation-set!)

  ; title-start-ms : syntax
  ;   Shared access to the monotonic deadline for starting the title animation in sync with audio.
  (define-state-link title-start-ms title-start-ms-ref title-start-ms-set!)

  ; trace-state : syntax
  ;   Shared access to the active GUI event-timing recorder.
  (define-state-link trace-state trace-state-ref trace-state-set!)

  ; fight-pause-start-ms : (or/c #f real?)
  ;   The monotonic reference time used for paused HUD blinking.
  (define fight-pause-start-ms #f)

  ; fight-pause-phase? : boolean?
  ;   The latched bit-4 phase used for paused HUD blinking.
  (define fight-pause-phase? #f)

  ; paused? : boolean?
  ;   The application freeze flag checked before simulation updates.
  (define paused? #f)

  ; pause-control : pause-control?
  ;   The controller for manual pause, animated fight pause and forced freezes.
  (define pause-control (make-pause-control))

  ; cancel-fight-pause-request! : -> void?
  ;   Cancels a queued animated-pause request and records the cancellation when GUI tracing is active.
  (define (cancel-fight-pause-request!)
    (when fight
      (define cancelled (fight-cancel-pause-request! fight))
      (when (and cancelled trace-state)
        (define at (current-inexact-milliseconds))
        (trace-gui-span! trace-state 'pause-cancelled at at
                         (list cancelled (fight-state-tick fight))))))

  ; toggle-pause! : -> void?
  ;   Requests the fight's animated pause or toggles a full freeze, refusing to resume while an input
  ;   device is still missing.
  (define (toggle-pause!)
    (unless (and paused? recovery-slot)
      (cond [paused? (change-pause! #f)]
            [(and (fight-scene?) fight
                  (or (fight-pause-active? fight)
                      (eq? (fight-hud-phase (fight-display-hud (fight-presented-frame
                                                                fight))) 'fight)))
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

  ; change-pause! : boolean? [#:reason symbol?] -> void?
  ;   Applies a pause request with its reason and synchronizes input, clock and audio gates.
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

  ; advance-one! : -> void?
  ;   Performs one permitted manual simulation step while paused and refreshes the frame and
  ;   diagnostics.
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

  ; next-spawn! : -> void?
  ;   Pauses ball practice and advances at most 2,000 ticks until another ball spawns or the bonus
  ;   ends.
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

  ; reset-pause! : -> void?
  ;   Clears pause state unless a device-recovery slot requires a freeze, then synchronizes the button
  ;   label and audio.
  (define (reset-pause!)
    (set! paused? (and recovery-slot #t))
    (pause-control-reset! pause-control (and recovery-slot 'controller-loss))
    (set! controller-disconnected? #f)
    (reset-pause-hud!)
    (when pause-button (send pause-button set-label (if paused? "Resume" "Pause")))
    (sync-audio-pause!))

  ; fight-pause-tick : -> (or/c #f exact-nonnegative-integer?)
  ;   Selects the active fight, campaign-bonus or attract-score counter used for pause-HUD blinking.
  (define (fight-pause-tick)
    (cond [(and campaign (or (bonus-scene?) (bomb-scene?))) (campaign-tick campaign)]
          [(and (fight-scene?) fight) (fight-state-master fight)]
          [(and (highscore-scene?) (eq? score-origin 'attract) score-session)
           (highscore-session-master score-session)]
          [else #f]))

  ; reset-pause-hud! : -> void?
  ;   Starts a wall-clock reference for paused HUD blinking from the active scene counter's bit 4.
  (define (reset-pause-hud!)
    (define base (and paused? (fight-pause-tick)))
    (set! fight-pause-start-ms (and base (current-inexact-monotonic-milliseconds)))
    (set! fight-pause-phase? (and base (bitwise-bit-set? base 4))))

  ; paused?-ref : -> boolean?
  ;   Returns the application freeze flag checked before simulation updates.
  (define (paused?-ref) paused?)

  ; paused?-set! : boolean? -> void?
  ;   Replaces the application freeze flag checked before simulation updates.
  (define (paused?-set! value) (set! paused? value))

  ; pause-control-ref : -> pause-control?
  ;   Returns the controller for manual pause, animated fight pause and forced freezes.
  (define (pause-control-ref) pause-control)

  ; pause-control-set! : pause-control? -> void?
  ;   Replaces the controller for manual pause, animated fight pause and forced freezes.
  (define (pause-control-set! value) (set! pause-control value))

  ; fight-pause-start-ms-ref : -> (or/c #f real?)
  ;   Returns the monotonic reference time used for paused HUD blinking.
  (define (fight-pause-start-ms-ref) fight-pause-start-ms)

  ; fight-pause-start-ms-set! : (or/c #f real?) -> void?
  ;   Replaces the monotonic reference time used for paused HUD blinking.
  (define (fight-pause-start-ms-set! value) (set! fight-pause-start-ms value))

  ; fight-pause-phase?-ref : -> boolean?
  ;   Returns the latched bit-4 phase used for paused HUD blinking.
  (define (fight-pause-phase?-ref) fight-pause-phase?)

  ; fight-pause-phase?-set! : boolean? -> void?
  ;   Replaces the latched bit-4 phase used for paused HUD blinking.
  (define (fight-pause-phase?-set! value) (set! fight-pause-phase? value)))
