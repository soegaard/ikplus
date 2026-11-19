#lang racket

;;; Application / Audio State and GUI Reports

;; Connects the application's sound/music preferences and pause state to the audio supervisor. The
;; exported audio@ unit supplies audio^ and owns the effects-engine reference, enable flags and the
;; eventspace used for worker reports.
;;
;; Worker notifications are delivered back to the GUI eventspace before changing UI state.
;; Readiness/failure information feeds diagnostics; the music-start reference aligns title animation
;; with audible playback. Effect generation in the active fight/bonus model is coordinated with
;; output gain, while the independent music enable flag remains separate. A cached audio-paused?
;; value avoids publishing unchanged pause state repeatedly.
;;
;; toggle-sounds! and toggle-music! update their preferences and engine configuration.
;; sync-audio-pause! reconciles full freeze/capture state with playback, and audio-status describes
;; mute, startup, capture or effects-only conditions for diagnostics. Engine/eventspace accessors
;; support startup and shutdown.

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
;   Connects application sound/music preferences and pause state to the audio engine.
(define-unit audio@
  (import configuration^ captures^ diagnostics^ lifecycle^ pause^ scenes^ trace^)
  (export audio^)

  ; audio-trace-state : syntax
  ;   Shared access to the collector for audio timing and buffer-depth diagnostics.
  (define-state-link audio-trace-state audio-trace-state-ref audio-trace-state-set!)

  ; bomb-practice : syntax
  ;   Shared access to the standalone bomb session used outside campaign progression.
  (define-state-link bomb-practice bomb-practice-ref bomb-practice-set!)

  ; campaign : syntax
  ;   Shared access to the match progression state coordinating fights and bonus turns.
  (define-state-link campaign campaign-ref campaign-set!)

  ; closed? : syntax
  ;   Shared access to the flag preventing callbacks from using resources after window shutdown.
  (define-state-link closed? closed?-ref closed?-set!)

  ; failed? : syntax
  ;   Shared access to the flag that stops normal servicing after a fatal renderer error.
  (define-state-link failed? failed?-ref failed?-set!)

  ; fight : syntax
  ;   Shared access to the active fight simulation, or #f before a fight has been prepared.
  (define-state-link fight fight-ref fight-set!)

  ; paused? : syntax
  ;   Shared access to the application freeze flag checked before simulation updates.
  (define-state-link paused? paused?-ref paused?-set!)

  ; session : syntax
  ;   Shared access to the installed ball bonus session, from practice or campaign progression.
  (define-state-link session session-ref session-set!)

  ; title-start-ms : syntax
  ;   Shared access to the monotonic deadline for starting the title animation in sync with audio.
  (define-state-link title-start-ms title-start-ms-ref title-start-ms-set!)

  ; sounds? : boolean?
  ;   The flag enabling audible sound effects.
  (define sounds? sound?)

  ; music? : boolean?
  ;   The flag enabling music playback independently of effect volume.
  (define music? initial-music?)

  ; music-available? : boolean?
  ;   Tracks whether music initialization succeeded, so diagnostics can distinguish effects-only
  ;   playback.
  (define music-available? #t)

  ; eventspace : eventspace?
  ;   The GUI eventspace to which asynchronous audio reports are delivered.
  (define eventspace (current-eventspace))

  ; effects : effects-engine?
  ;   The audio engine that sends music and sound-effect commands to its worker.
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

  ; audio-paused? : boolean?
  ;   Last pause state sent to the worker, used to avoid redundant pause publications.
  (define audio-paused? #f)

  ; audio-status : -> string?
  ;   Formats the current mute, capture, startup or playback condition for the diagnostics window.
  (define (audio-status)
    (cond [(not sounds?) "OFF"]
          [(capture-active?) "muted for capture"]
          [else (case (effects-engine-status effects)
                  [(ready) (if (and music? music-available?)
                               "music + original samples" "original samples")]
                  [(unavailable stopped) "unavailable (see terminal)"]
                  [else "starting"])]))

  ; toggle-sounds! : -> void?
  ;   Toggles effect generation and output gain, clears stale playback and starts audio when needed.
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

  ; toggle-music! : -> void?
  ;   Toggles independent music playback and refreshes its diagnostics label.
  (define (toggle-music!)
    (set! music? (not music?))
    (effects-configure-music! effects music? music-gain)
    (when (and music? sounds? (not (capture-active?))) (effects-start! effects))
    (refresh-labels!))

  ; sync-audio-pause! : -> void?
  ;   Publishes a pause change only when application freeze or capture mode changes the desired audio
  ;   state.
  (define (sync-audio-pause!)
    (define wanted (or paused? (capture-active?)))
    (unless (eq? wanted audio-paused?)
      (set! audio-paused? wanted)
      (effects-pause! effects wanted)))

  ; sounds?-ref : -> boolean?
  ;   Returns the flag enabling audible sound effects.
  (define (sounds?-ref) sounds?)

  ; sounds?-set! : boolean? -> void?
  ;   Replaces the flag enabling audible sound effects.
  (define (sounds?-set! value) (set! sounds? value))

  ; music?-ref : -> boolean?
  ;   Returns the flag enabling music playback independently of effect volume.
  (define (music?-ref) music?)

  ; music?-set! : boolean? -> void?
  ;   Replaces the flag enabling music playback independently of effect volume.
  (define (music?-set! value) (set! music? value))

  ; effects-ref : -> effects-engine?
  ;   Returns the audio engine that sends music and sound-effect commands to its worker.
  (define (effects-ref) effects)

  ; effects-set! : effects-engine? -> void?
  ;   Replaces the audio engine that sends music and sound-effect commands to its worker.
  (define (effects-set! value) (set! effects value))

  ; eventspace-ref : -> eventspace?
  ;   Returns the GUI eventspace to which asynchronous audio reports are delivered.
  (define (eventspace-ref) eventspace)

  ; eventspace-set! : eventspace? -> void?
  ;   Replaces the GUI eventspace to which asynchronous audio reports are delivered.
  (define (eventspace-set! value) (set! eventspace value)))
