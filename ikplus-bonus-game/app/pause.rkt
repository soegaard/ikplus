#lang racket

;;; App / Pause
;; Coordinates whole-window freezes, animated fight pause, single stepping and resume gates.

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
;   Owns pause state and callbacks for one application instance.
(define-unit pause@
  (import configuration^ audio^ clock^ diagnostics^ input^ presenter^ scenes^ scores^
          service^ timing^ trace^)
  (export pause^)

  ; attract : syntax
  ;   Reads and writes attract through its owning component; introduces no copied state.
  (define-state-link attract attract-ref attract-set!)

  ; campaign : syntax
  ;   Reads and writes campaign through its owning component; introduces no copied state.
  (define-state-link campaign campaign-ref campaign-set!)

  ; controller-disconnected? : syntax
  ;   Reads and writes controller disconnected through its owning component; introduces no copied
  ;   state.
  (define-state-link controller-disconnected? controller-disconnected?-ref
    controller-disconnected?-set!)

  ; fight : syntax
  ;   Reads and writes fight through its owning component; introduces no copied state.
  (define-state-link fight fight-ref fight-set!)

  ; last-render-finished-ms : syntax
  ;   Reads and writes last render finished ms through its owning component; introduces no copied
  ;   state.
  (define-state-link last-render-finished-ms last-render-finished-ms-ref
    last-render-finished-ms-set!)

  ; pause-button : syntax
  ;   Reads and writes pause button through its owning component; introduces no copied state.
  (define-state-link pause-button pause-button-ref pause-button-set!)

  ; recovery-slot : syntax
  ;   Reads and writes recovery slot through its owning component; introduces no copied state.
  (define-state-link recovery-slot recovery-slot-ref recovery-slot-set!)

  ; score-origin : syntax
  ;   Reads and writes score origin through its owning component; introduces no copied state.
  (define-state-link score-origin score-origin-ref score-origin-set!)

  ; score-session : syntax
  ;   Reads and writes score session through its owning component; introduces no copied state.
  (define-state-link score-session score-session-ref score-session-set!)

  ; session : syntax
  ;   Reads and writes session through its owning component; introduces no copied state.
  (define-state-link session session-ref session-set!)

  ; simulation : syntax
  ;   Reads and writes simulation through its owning component; introduces no copied state.
  (define-state-link simulation simulation-ref simulation-set!)

  ; title-start-ms : syntax
  ;   Reads and writes title start ms through its owning component; introduces no copied state.
  (define-state-link title-start-ms title-start-ms-ref title-start-ms-set!)

  ; trace-state : syntax
  ;   Reads and writes trace state through its owning component; introduces no copied state.
  (define-state-link trace-state trace-state-ref trace-state-set!)

  ; fight-pause-start-ms : any/c
  ;   Initializes fight pause start ms before this component begins servicing events.
  (define fight-pause-start-ms #f)

  ; fight-pause-phase? : any/c
  ;   Initializes fight pause phase before this component begins servicing events.
  (define fight-pause-phase? #f)

  ; paused? : any/c
  ;   Initializes paused before this component begins servicing events.
  (define paused? #f)

  ; pause-control : any/c
  ;   Holds pause control for the operations in this module.
  (define pause-control (make-pause-control))

  ; cancel-fight-pause-request! : -> void?
  ;   Cancels fight pause request in the component-owned state.
  (define (cancel-fight-pause-request!)
    (when fight
      (define cancelled (fight-cancel-pause-request! fight))
      (when (and cancelled trace-state)
        (define at (current-inexact-milliseconds))
        (trace-gui-span! trace-state 'pause-cancelled at at
                         (list cancelled (fight-state-tick fight))))))

  ; toggle-pause! : -> void?
  ;   Toggles pause in the component-owned state.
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

  ; change-pause! : boolean? [#:reason symbol?] -> any/c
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

  ; advance-one! : -> any/c
  ;   Advances one in the component-owned state.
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
  ;   Applies next spawn to the component-owned state.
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

  ; reset-pause! : -> any/c
  ;   Resets pause in the component-owned state.
  (define (reset-pause!)
    (set! paused? (and recovery-slot #t))
    (pause-control-reset! pause-control (and recovery-slot 'controller-loss))
    (set! controller-disconnected? #f)
    (reset-pause-hud!)
    (when pause-button (send pause-button set-label (if paused? "Resume" "Pause")))
    (sync-audio-pause!))

  ; fight-pause-tick : -> any/c
  ;   Returns fight pause tick for the supplied state or lookup arguments.
  (define (fight-pause-tick)
    (cond [(and campaign (or (bonus-scene?) (bomb-scene?))) (campaign-tick campaign)]
          [(and (fight-scene?) fight) (fight-state-master fight)]
          [(and (highscore-scene?) (eq? score-origin 'attract) score-session)
           (highscore-session-master score-session)]
          [else #f]))

  ; reset-pause-hud! : -> void?
  ;   Resets pause hud in the component-owned state.
  (define (reset-pause-hud!)
    (define base (and paused? (fight-pause-tick)))
    (set! fight-pause-start-ms (and base (current-inexact-monotonic-milliseconds)))
    (set! fight-pause-phase? (and base (bitwise-bit-set? base 4))))

  ; paused?-ref : -> any/c
  ;   Reads the current paused from this component.
  (define (paused?-ref) paused?)

  ; paused?-set! : any/c -> void?
  ;   Replaces this component’s paused with the supplied value.
  (define (paused?-set! value) (set! paused? value))

  ; pause-control-ref : -> any/c
  ;   Reads the current pause control from this component.
  (define (pause-control-ref) pause-control)

  ; pause-control-set! : any/c -> void?
  ;   Replaces this component’s pause control with the supplied value.
  (define (pause-control-set! value) (set! pause-control value))

  ; fight-pause-start-ms-ref : -> any/c
  ;   Reads the current fight pause start ms from this component.
  (define (fight-pause-start-ms-ref) fight-pause-start-ms)

  ; fight-pause-start-ms-set! : any/c -> void?
  ;   Replaces this component’s fight pause start ms with the supplied value.
  (define (fight-pause-start-ms-set! value) (set! fight-pause-start-ms value))

  ; fight-pause-phase?-ref : -> any/c
  ;   Reads the current fight pause phase from this component.
  (define (fight-pause-phase?-ref) fight-pause-phase?)

  ; fight-pause-phase?-set! : any/c -> void?
  ;   Replaces this component’s fight pause phase with the supplied value.
  (define (fight-pause-phase?-set! value) (set! fight-pause-phase? value)))
