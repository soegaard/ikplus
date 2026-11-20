#lang racket

;;; Application / Pause, Freeze and Manual Stepping

;; Coordinates two different pauses: the fight model's continuing animated dance and a complete
;; application freeze. make-pause-controller returns operations that synchronize those modes with
;; input release gates, audio and elapsed-time accumulation.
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
         (only-in "../fight/state.rkt"
                  fight-state-tick
                  fight-state-master
                  set-fight-state-master!
                  fight-display
                  fight-display-hud
                  fight-hud
                  fight-hud-phase
                  fight-hud-scores)
         "../bonus/ball/world.rkt"
         "../bonus/ball/session.rkt")

(provide make-pause-controller
         (struct-out pause-controller))

(struct pause-controller
        (advance-one! cancel-fight-pause-request!
                      change-pause!
                      fight-pause-phase?-ref
                      fight-pause-phase?-set!
                      fight-pause-start-ms-ref
                      fight-pause-tick
                      next-spawn!
                      pause-control-ref
                      paused?-ref
                      reset-pause!
                      reset-pause-hud!
                      toggle-pause!)
  #:transparent)
;; advance-one! : (-> void?)
;;   Performs one permitted manual simulation step while paused and refreshes the frame and
;;   diagnostics.
;; cancel-fight-pause-request! : (-> void?)
;;   Cancels a queued animated-pause request and records the cancellation when GUI tracing is active.
;; change-pause! : (->* (boolean?) (#:reason symbol?) void?)
;;   Applies a pause request with its reason and synchronizes input, clock and audio gates.
;; fight-pause-phase?-ref : (-> boolean?)
;;   Returns the latched bit-4 phase used for paused HUD blinking.
;; fight-pause-phase?-set! : (-> boolean? void?)
;;   Replaces the latched bit-4 phase used for paused HUD blinking.
;; fight-pause-start-ms-ref : (-> (or/c #f real?))
;;   Returns the monotonic reference time used for paused HUD blinking.
;; fight-pause-tick : (-> (or/c #f exact-nonnegative-integer?))
;;   Selects the active fight, campaign-bonus or attract-score counter used for pause-HUD blinking.
;; next-spawn! : (-> void?)
;;   Pauses ball practice and advances at most 2,000 ticks until another ball spawns or the bonus
;;   ends.
;; pause-control-ref : (-> pause-control?)
;;   Returns the controller for manual pause, animated fight pause and forced freezes.
;; paused?-ref : (-> boolean?)
;;   Returns the application freeze flag checked before simulation updates.
;; reset-pause! : (-> void?)
;;   Clears pause state unless a device-recovery slot requires a freeze, then synchronizes the button
;;   label and audio.
;; reset-pause-hud! : (-> void?)
;;   Starts a wall-clock reference for paused HUD blinking from the active scene counter's bit 4.
;; toggle-pause! : (-> void?)
;;   Requests the fight's animated pause or toggles a full freeze, refusing to resume while an input
;;   device is still missing.

; make-pause-controller : #:bomb-scene? (-> boolean?) #:bonus-scene? (-> boolean?) #:campaign-ref (->
;     (or/c #f campaign?)) #:consume-scene-input! (->* () (symbol?) void?)
;     #:controller-disconnected?-set! (-> boolean? void?) #:fight-ref (-> (or/c #f fight-state?))
;     #:fight-scene? (-> boolean?) #:highscore-scene? (-> boolean?) #:last-render-finished-ms-set! (->
;     (or/c #f real?) void?) #:pause-button-ref (-> (or/c #f (is-a?/c button%))) #:practice-bonus? (->
;     boolean?) #:recovery-slot-ref (-> (or/c #f (integer-in 0 2))) #:refresh-labels! (-> void?)
;     #:request-frame! (-> void?) #:reset-clock! (-> void?) #:score-origin-ref (-> (or/c 'manual
;     'campaign 'attract)) #:score-session-ref (-> (or/c #f highscore-session?))
;     #:service-single-step! (-> (or/c void? #f effect-intent?)) #:session-ref (-> (or/c #f
;     bonus-session?)) #:simulation-ref (-> (or/c #f world?)) #:step-without-playback! (-> void?)
;     #:sync-audio-pause! (-> void?) #:title-scene? (-> boolean?) #:title-start-ms-set! (-> (or/c #f
;     real?) void?) #:trace-state-ref (-> (or/c #f tracer?)) -> pause-controller?
;   Creates independent freeze, animated-pause and manual-step coordination for one window.
(define (make-pause-controller #:bomb-scene? bomb-scene?
                               #:bonus-scene? bonus-scene?
                               #:campaign-ref campaign-ref
                               #:consume-scene-input! consume-scene-input!
                               #:controller-disconnected?-set! controller-disconnected?-set!
                               #:fight-ref fight-ref
                               #:fight-scene? fight-scene?
                               #:highscore-scene? highscore-scene?
                               #:last-render-finished-ms-set! last-render-finished-ms-set!
                               #:pause-button-ref pause-button-ref
                               #:practice-bonus? practice-bonus?
                               #:recovery-slot-ref recovery-slot-ref
                               #:refresh-labels! refresh-labels!
                               #:request-frame! request-frame!
                               #:reset-clock! reset-clock!
                               #:score-origin-ref score-origin-ref
                               #:score-session-ref score-session-ref
                               #:service-single-step! service-single-step!
                               #:session-ref session-ref
                               #:simulation-ref simulation-ref
                               #:step-without-playback! step-without-playback!
                               #:sync-audio-pause! sync-audio-pause!
                               #:title-scene? title-scene?
                               #:title-start-ms-set! title-start-ms-set!
                               #:trace-state-ref trace-state-ref)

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
    (when (fight-ref)
      (define cancelled (fight-cancel-pause-request! (fight-ref)))
      (when (and cancelled (trace-state-ref))
        (define at (current-inexact-milliseconds))
        (trace-gui-span! (trace-state-ref)
                         'pause-cancelled
                         at
                         at
                         (list cancelled (fight-state-tick (fight-ref)))))))

  ; toggle-pause! : -> void?
  ;   Requests the fight's animated pause or toggles a full freeze, refusing to resume while an input
  ;   device is still missing.
  (define (toggle-pause!)
    (unless (and paused? (recovery-slot-ref))
      (cond
        [paused? (change-pause! #f)]
        [(and (fight-scene?)
              (fight-ref)
              (or (fight-pause-active? (fight-ref))
                  (eq? (fight-hud-phase (fight-display-hud (fight-presented-frame (fight-ref))))
                       'fight)))
         (when (fight-request-pause! (fight-ref))
           (when (trace-state-ref)
             (define at (current-inexact-milliseconds))
             (trace-gui-span! (trace-state-ref)
                              'pause-requested
                              at
                              at
                              (list (fight-state-tick (fight-ref))
                                    (fight-pause-active? (fight-ref)))))
           (consume-scene-input! 'pause)
           (when (pause-button-ref)
             (send (pause-button-ref) set-label
                   (if (fight-pause-active? (fight-ref)) "Pause" "Resume")))
           (request-frame!))]
        [else (change-pause! #t)])))

  ; change-pause! : boolean? [#:reason symbol?] -> void?
  ;   Applies a pause request with its reason and synchronizes input, clock and audio gates.
  (define (change-pause! pause? #:reason [reason 'manual])
    (set! paused? pause?)
    (if pause?
        (pause-control-freeze! pause-control reason)
        (pause-control-resume! pause-control))
    (when pause?
      (cancel-fight-pause-request!))
    (consume-scene-input! (if paused? 'pause 'resume))
    (highscore-disarm! (score-session-ref))
    (unless paused?
      (controller-disconnected?-set! #f))
    (reset-pause-hud!)
    (sync-audio-pause!)
    ;; Do not treat an intentional pause as a missed render callback.
    (last-render-finished-ms-set! #f)
    (reset-clock!)
    (when (pause-button-ref)
      (send (pause-button-ref) set-label (if paused? "Resume" "Pause")))
    (refresh-labels!)
    (request-frame!))

  ; advance-one! : -> void?
  ;   Performs one permitted manual simulation step while paused and refreshes the frame and
  ;   diagnostics.
  (define (advance-one!)
    (cond
      [(title-scene?)
       (when paused?
         (title-start-ms-set! #f)
         (service-single-step!))]
      [(and (not (recovery-slot-ref)) (or paused? (practice-bonus?)))
       (unless paused?
         (toggle-pause!))
       (step-without-playback!)])
    (refresh-labels!)
    (request-frame!))

  ; next-spawn! : -> void?
  ;   Pauses ball practice and advances at most 2,000 ticks until another ball spawns or the bonus
  ;   ends.
  (define (next-spawn!)
    (when (practice-bonus?)
      (unless paused?
        (toggle-pause!))
      (define previous-count (world-spawned (simulation-ref)))
      (let loop ([remaining 2000])
        (when (and (positive? remaining)
                   (= previous-count (world-spawned (simulation-ref)))
                   (not (bonus-finished? (session-ref))))
          (step-without-playback!)
          (loop (sub1 remaining))))
      (refresh-labels!)
      (request-frame!)))

  ; reset-pause! : -> void?
  ;   Clears pause state unless a device-recovery slot requires a freeze, then synchronizes the button
  ;   label and audio.
  (define (reset-pause!)
    (set! paused? (and (recovery-slot-ref) #t))
    (pause-control-reset! pause-control (and (recovery-slot-ref) 'controller-loss))
    (controller-disconnected?-set! #f)
    (reset-pause-hud!)
    (when (pause-button-ref)
      (send (pause-button-ref) set-label (if paused? "Resume" "Pause")))
    (sync-audio-pause!))

  ; fight-pause-tick : -> (or/c #f exact-nonnegative-integer?)
  ;   Selects the active fight, campaign-bonus or attract-score counter used for pause-HUD blinking.
  (define (fight-pause-tick)
    (cond
      [(and (campaign-ref) (or (bonus-scene?) (bomb-scene?))) (campaign-tick (campaign-ref))]
      [(and (fight-scene?) (fight-ref)) (fight-state-master (fight-ref))]
      [(and (highscore-scene?) (eq? (score-origin-ref) 'attract) (score-session-ref))
       (highscore-session-master (score-session-ref))]
      [else #f]))

  ; reset-pause-hud! : -> void?
  ;   Starts a wall-clock reference for paused HUD blinking from the active scene counter's bit 4.
  (define (reset-pause-hud!)
    (define base (and paused? (fight-pause-tick)))
    (set! fight-pause-start-ms (and base (current-inexact-monotonic-milliseconds)))
    (set! fight-pause-phase? (and base (bitwise-bit-set? base 4))))

  ; paused?-ref : -> boolean?
  ;   Returns the application freeze flag checked before simulation updates.
  (define (paused?-ref)
    paused?)

  ; pause-control-ref : -> pause-control?
  ;   Returns the controller for manual pause, animated fight pause and forced freezes.
  (define (pause-control-ref)
    pause-control)

  ; fight-pause-start-ms-ref : -> (or/c #f real?)
  ;   Returns the monotonic reference time used for paused HUD blinking.
  (define (fight-pause-start-ms-ref)
    fight-pause-start-ms)

  ; fight-pause-phase?-ref : -> boolean?
  ;   Returns the latched bit-4 phase used for paused HUD blinking.
  (define (fight-pause-phase?-ref)
    fight-pause-phase?)

  ; fight-pause-phase?-set! : boolean? -> void?
  ;   Replaces the latched bit-4 phase used for paused HUD blinking.
  (define (fight-pause-phase?-set! value)
    (set! fight-pause-phase? value))
  (pause-controller advance-one!
                    cancel-fight-pause-request!
                    change-pause!
                    fight-pause-phase?-ref
                    fight-pause-phase?-set!
                    fight-pause-start-ms-ref
                    fight-pause-tick
                    next-spawn!
                    pause-control-ref
                    paused?-ref
                    reset-pause!
                    reset-pause-hud!
                    toggle-pause!))
