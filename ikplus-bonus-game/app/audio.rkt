#lang racket

;;; App / Audio
;; Owns the audio engine and coordinates sound, music and pause state with the GUI.

(require racket/gui/base
         "../fight/session.rkt"
         "../campaign/session.rkt"
         "../bonus/bomb/session.rkt"
         "../audio/audio-trace.rkt"
         "../audio/effects-engine.rkt"
         "../audio/protocol.rkt"
         "../bonus/ball/session.rkt"
         "../bonus/common/sound.rkt")
(require racket/unit
         "../game/timing.rkt"
         "interfaces.rkt"
         "state-link.rkt")

(provide audio@)

; audio@ : unit?
;   Owns audio state and callbacks for one application instance.
(define-unit audio@
  (import configuration^ captures^ diagnostics^ lifecycle^ pause^ scenes^ trace^)
  (export audio^)

  ; audio-trace-state : syntax
  ;   Reads and writes audio trace state through its owning component; introduces no copied state.
  (define-state-link audio-trace-state audio-trace-state-ref audio-trace-state-set!)

  ; bomb-practice : syntax
  ;   Reads and writes bomb practice through its owning component; introduces no copied state.
  (define-state-link bomb-practice bomb-practice-ref bomb-practice-set!)

  ; campaign : syntax
  ;   Reads and writes campaign through its owning component; introduces no copied state.
  (define-state-link campaign campaign-ref campaign-set!)

  ; closed? : syntax
  ;   Reads and writes closed through its owning component; introduces no copied state.
  (define-state-link closed? closed?-ref closed?-set!)

  ; failed? : syntax
  ;   Reads and writes failed through its owning component; introduces no copied state.
  (define-state-link failed? failed?-ref failed?-set!)

  ; fight : syntax
  ;   Reads and writes fight through its owning component; introduces no copied state.
  (define-state-link fight fight-ref fight-set!)

  ; paused? : syntax
  ;   Reads and writes paused through its owning component; introduces no copied state.
  (define-state-link paused? paused?-ref paused?-set!)

  ; session : syntax
  ;   Reads and writes session through its owning component; introduces no copied state.
  (define-state-link session session-ref session-set!)

  ; title-start-ms : syntax
  ;   Reads and writes title start ms through its owning component; introduces no copied state.
  (define-state-link title-start-ms title-start-ms-ref title-start-ms-set!)

  ; sounds? : any/c
  ;   Holds sounds for the operations in this module.
  (define sounds? sound?)

  ; music? : any/c
  ;   Holds music for the operations in this module.
  (define music? initial-music?)

  ; music-available? : any/c
  ;   Initializes music available before this component begins servicing events.
  (define music-available? #t)

  ; eventspace : any/c
  ;   Holds eventspace for the operations in this module.
  (define eventspace (current-eventspace))

  ; effects : any/c
  ;   Holds effects for the operations in this module.
  (define effects
    (make-effects-engine
     #:gain (if sounds? audio-gain 0)
     #:music? music? #:music-gain music-gain
     #:christmas? initial-christmas?
     #:report
     (lambda (kind value)
       (case kind
         [(unavailable) (eprintf "IK+ audio unavailable: ~a\n" value)]
         [(music-unavailable) (eprintf "IK+ music unavailable: ~a\n" value)]
         [(christmas-music-unavailable) (eprintf "IK+ Christmas music unavailable: ~a\n" value)]
         [(restart-prefill-timeout)
          (eprintf "IK+ audio disabled after restart reserve timed out\n")]
         [(shutdown-timeout) (eprintf "IK+ audio worker exceeded its shutdown deadline\n")])
       (parameterize ([current-eventspace eventspace])
         (queue-callback
          (lambda ()
            (unless closed?
              (case kind
                [(event)
                 (when (and audio-trace-state
                            (= (effects-engine-generation effects)
                               (play-effect-generation (audio-output-event-play value))))
                   (audio-trace-output! audio-trace-state value))]
                [(music-unavailable)
                 (set! music-available? #f)
                 (set! title-start-ms #f)
                 (refresh-labels!)]
                [(music-started)
                 (when title-start-ms
                   (set! title-start-ms (min title-start-ms (+ value
                                                               title-start-after-music-ms))))]
                [(unavailable restart-prefill-timeout)
                 (set! title-start-ms #f)
                 (refresh-labels!)]
                [(ready) (refresh-labels!)])))
          #f)))))

  ; audio-paused? : any/c
  ;   Initializes audio paused before this component begins servicing events.
  (define audio-paused? #f)

  ; audio-status : -> any/c
  ;   Returns audio status for the supplied state or lookup arguments.
  (define (audio-status)
    (cond [(not sounds?) "OFF"]
          [(capture-active?) "muted for capture"]
          [else (case (effects-engine-status effects)
                  [(ready) (if (and music? music-available?)
                               "music + original samples" "original samples")]
                  [(unavailable stopped) "unavailable (see terminal)"]
                  [else "starting"])]))

  ; toggle-sounds! : -> void?
  ;   Toggles sounds in the component-owned state.
  (define (toggle-sounds!)
    (unless (or closed? failed?)
      (set! sounds? (not sounds?))
      (cond [campaign (campaign-set-sound! campaign sounds?)]
            [(demo-scene?) (fight-set-sound! fight sounds?)]
            [(practice-bomb?) (sound-set-enabled! (bomb-session-sound bomb-practice) sounds?)]
            [(practice-bonus?) (sound-set-enabled! (bonus-session-sound session) sounds?)])
      (effects-reset! effects)
      (effects-set-gain! effects (if sounds? audio-gain 0))
      (when (and sounds? (not (capture-active?))) (effects-start! effects))
      (refresh-labels!)))

  ; toggle-music! : -> any/c
  ;   Toggles music in the component-owned state.
  (define (toggle-music!)
    (set! music? (not music?))
    (effects-configure-music! effects music? music-gain)
    (when (and music? sounds? (not (capture-active?))) (effects-start! effects))
    (refresh-labels!))

  ; sync-audio-pause! : -> void?
  ;   Applies sync audio pause to the component-owned state.
  (define (sync-audio-pause!)
    (define wanted (or paused? (capture-active?)))
    (unless (eq? wanted audio-paused?)
      (set! audio-paused? wanted)
      (effects-pause! effects wanted)))

  ; sounds?-ref : -> any/c
  ;   Reads the current sounds from this component.
  (define (sounds?-ref) sounds?)

  ; sounds?-set! : any/c -> void?
  ;   Replaces this component’s sounds with the supplied value.
  (define (sounds?-set! value) (set! sounds? value))

  ; music?-ref : -> any/c
  ;   Reads the current music from this component.
  (define (music?-ref) music?)

  ; music?-set! : any/c -> void?
  ;   Replaces this component’s music with the supplied value.
  (define (music?-set! value) (set! music? value))

  ; effects-ref : -> any/c
  ;   Reads the current effects from this component.
  (define (effects-ref) effects)

  ; effects-set! : any/c -> void?
  ;   Replaces this component’s effects with the supplied value.
  (define (effects-set! value) (set! effects value))

  ; eventspace-ref : -> any/c
  ;   Reads the current eventspace from this component.
  (define (eventspace-ref) eventspace)

  ; eventspace-set! : any/c -> void?
  ;   Replaces this component’s eventspace with the supplied value.
  (define (eventspace-set! value) (set! eventspace value)))
