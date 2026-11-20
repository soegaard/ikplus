#lang racket

;;; Application / Audio State and GUI Reports

;; Connects the application's sound/music preferences and pause state to the audio supervisor.
;; make-audio-controller returns operations over a private effects-engine reference, enable flags and
;; the eventspace used for worker reports.
;;
;; Worker notifications are delivered back to the GUI eventspace before changing UI state.
;; Readiness/failure information feeds diagnostics; the music-start reference aligns title animation
;; with audible playback. Effect generation in the active fight/bonus model is coordinated with output
;; gain, while the independent music enable flag remains separate. A cached audio-paused? value avoids
;; publishing unchanged pause state repeatedly.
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
(require "../game/timing.rkt")

(provide make-audio-controller
         (struct-out audio-controller))

(struct audio-controller
        (audio-status effects-ref
                      eventspace-ref
                      music?-ref
                      sounds?-ref
                      sync-audio-pause!
                      toggle-music!
                      toggle-sounds!)
  #:transparent)
;; audio-status : (-> string?)
;;   Formats the current mute, capture, startup or playback condition for the diagnostics window.
;; effects-ref : (-> effects-engine?)
;;   Returns the audio engine that sends music and sound-effect commands to its worker.
;; eventspace-ref : (-> eventspace?)
;;   Returns the GUI eventspace to which asynchronous audio reports are delivered.
;; music?-ref : (-> boolean?)
;;   Returns the flag enabling music playback independently of effect volume.
;; sounds?-ref : (-> boolean?)
;;   Returns the flag enabling audible sound effects.
;; sync-audio-pause! : (-> void?)
;;   Publishes a pause change only when application freeze or capture mode changes the desired audio
;;   state.
;; toggle-music! : (-> void?)
;;   Toggles independent music playback and refreshes its diagnostics label.
;; toggle-sounds! : (-> void?)
;;   Toggles effect generation and output gain, clears stale playback and starts audio when needed.

; make-audio-controller : #:audio-gain (real-in 0 1) #:initial-christmas? boolean? #:initial-music?
;     boolean? #:music-gain (real-in 0 1) #:sound? boolean? #:audio-trace-state-ref (-> (or/c #f
;     audio-trace?)) #:bomb-practice-ref (-> (or/c #f bomb-session?)) #:campaign-ref (-> (or/c #f
;     campaign?)) #:capture-active? (-> (or/c #f (vectorof (or/c #f captured-periscope-frame?
;     captured-ambient-frame?)) (is-a?/c timer%))) #:closed?-ref (-> boolean?) #:demo-scene? (->
;     boolean?) #:failed?-ref (-> boolean?) #:fight-ref (-> (or/c #f fight-state?)) #:paused?-ref (->
;     boolean?) #:practice-bomb? (-> boolean?) #:practice-bonus? (-> boolean?) #:refresh-labels! (->
;     void?) #:session-ref (-> (or/c #f bonus-session?)) #:title-start-ms-ref (-> (or/c #f real?))
;     #:title-start-ms-set! (-> (or/c #f real?) void?) -> audio-controller?
;   Creates audio preferences and report callbacks around an initially stopped effects engine.
(define (make-audio-controller #:audio-gain audio-gain
                               #:initial-christmas? initial-christmas?
                               #:initial-music? initial-music?
                               #:music-gain music-gain
                               #:sound? sound?
                               #:audio-trace-state-ref audio-trace-state-ref
                               #:bomb-practice-ref bomb-practice-ref
                               #:campaign-ref campaign-ref
                               #:capture-active? capture-active?
                               #:closed?-ref closed?-ref
                               #:demo-scene? demo-scene?
                               #:failed?-ref failed?-ref
                               #:fight-ref fight-ref
                               #:paused?-ref paused?-ref
                               #:practice-bomb? practice-bomb?
                               #:practice-bonus? practice-bonus?
                               #:refresh-labels! refresh-labels!
                               #:session-ref session-ref
                               #:title-start-ms-ref title-start-ms-ref
                               #:title-start-ms-set! title-start-ms-set!)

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
     #:music? music?
     #:music-gain music-gain
     #:christmas? initial-christmas?
     #:report
     (lambda (kind value)
       (case kind
         [(unavailable) (eprintf "IK+ audio unavailable: ~a\n" value)]
         [(music-unavailable) (eprintf "IK+ music unavailable: ~a\n" value)]
         [(christmas-music-unavailable) (eprintf "IK+ Christmas music unavailable: ~a\n" value)]
         [(restart-prefill-timeout) (eprintf "IK+ audio disabled after restart reserve timed out\n")]
         [(shutdown-timeout) (eprintf "IK+ audio worker exceeded its shutdown deadline\n")])
       (parameterize ([current-eventspace eventspace])
         (queue-callback
          (lambda ()
            (unless (closed?-ref)
              (case kind
                [(event)
                 (when (and (audio-trace-state-ref)
                            (= (effects-engine-generation effects)
                               (play-effect-generation (audio-output-event-play value))))
                   (audio-trace-output! (audio-trace-state-ref) value))]
                [(music-unavailable)
                 (set! music-available? #f)
                 (title-start-ms-set! #f)
                 (refresh-labels!)]
                [(music-started)
                 (when (title-start-ms-ref)
                   (title-start-ms-set! (min (title-start-ms-ref)
                                             (+ value title-start-after-music-ms))))]
                [(unavailable restart-prefill-timeout)
                 (title-start-ms-set! #f)
                 (refresh-labels!)]
                [(ready) (refresh-labels!)])))
          #f)))))

  ; audio-paused? : boolean?
  ;   Last pause state sent to the worker, used to avoid redundant pause publications.
  (define audio-paused? #f)

  ; audio-status : -> string?
  ;   Formats the current mute, capture, startup or playback condition for the diagnostics window.
  (define (audio-status)
    (cond
      [(not sounds?) "OFF"]
      [(capture-active?) "muted for capture"]
      [else
       (case (effects-engine-status effects)
         [(ready) (if (and music? music-available?) "music + original samples" "original samples")]
         [(unavailable stopped) "unavailable (see terminal)"]
         [else "starting"])]))

  ; toggle-sounds! : -> void?
  ;   Toggles effect generation and output gain, clears stale playback and starts audio when needed.
  (define (toggle-sounds!)
    (unless (or (closed?-ref) (failed?-ref))
      (set! sounds? (not sounds?))
      (cond
        [(campaign-ref) (campaign-set-sound! (campaign-ref) sounds?)]
        [(demo-scene?) (fight-set-sound! (fight-ref) sounds?)]
        [(practice-bomb?) (sound-set-enabled! (bomb-session-sound (bomb-practice-ref)) sounds?)]
        [(practice-bonus?) (sound-set-enabled! (bonus-session-sound (session-ref)) sounds?)])
      (effects-reset! effects)
      (effects-set-gain! effects (if sounds? audio-gain 0))
      (when (and sounds? (not (capture-active?)))
        (effects-start! effects))
      (refresh-labels!)))

  ; toggle-music! : -> void?
  ;   Toggles independent music playback and refreshes its diagnostics label.
  (define (toggle-music!)
    (set! music? (not music?))
    (effects-configure-music! effects music? music-gain)
    (when (and music? sounds? (not (capture-active?)))
      (effects-start! effects))
    (refresh-labels!))

  ; sync-audio-pause! : -> void?
  ;   Publishes a pause change only when application freeze or capture mode changes the desired audio
  ;   state.
  (define (sync-audio-pause!)
    (define wanted (or (paused?-ref) (capture-active?)))
    (unless (eq? wanted audio-paused?)
      (set! audio-paused? wanted)
      (effects-pause! effects wanted)))

  ; sounds?-ref : -> boolean?
  ;   Returns the flag enabling audible sound effects.
  (define (sounds?-ref)
    sounds?)

  ; music?-ref : -> boolean?
  ;   Returns the flag enabling music playback independently of effect volume.
  (define (music?-ref)
    music?)

  ; effects-ref : -> effects-engine?
  ;   Returns the audio engine that sends music and sound-effect commands to its worker.
  (define (effects-ref)
    effects)

  ; eventspace-ref : -> eventspace?
  ;   Returns the GUI eventspace to which asynchronous audio reports are delivered.
  (define (eventspace-ref)
    eventspace)

  (audio-controller audio-status
                    effects-ref
                    eventspace-ref
                    music?-ref
                    sounds?-ref
                    sync-audio-pause!
                    toggle-music!
                    toggle-sounds!))
