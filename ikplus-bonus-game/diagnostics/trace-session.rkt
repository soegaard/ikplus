#lang racket

;;; Diagnostics / Restart-Bounded Trace Sessions

;; Coordinates optional GUI and audio recordings with application restarts and scene metadata. The
;; exported trace@ unit supplies trace^ and owns the active collectors, chosen output path and
;; automatic-save timer.
;;
;; A restart discards an unfinished recording, preserves already saved files by choosing an unused
;; filename and starts a bounded session using configured trace-ms (normally five seconds). GUI rows
;; include scene/model timing, campaign handoffs and per-player device assignments; audio rows
;; correlate intent generation and worker observations. The collectors are detached before saving so
;; later events cannot extend the completed session.
;;
;; start-event-trace-session! creates the collectors and timer, trace-restart! adds the restart
;; boundary, and save-event-trace! finalizes once. Specialized trace-input!, trace-fight-event!,
;; trace-campaign-event!, trace-highscore!, record-attract! and sound/title helpers attach the
;; relevant context without advancing the models.

(require racket/class
         racket/gui/base
         "../attract/session.rkt"
         "../christmas/state.rkt"
         "event-trace.rkt"
         "../input/controller.rkt"
         "../input/players.rkt"
         "../title/model.rkt"
         "../title/player-setup.rkt"
         "../fight/contact.rkt"
         (only-in "../game/number.rkt" bcd->integer)
         "../campaign/session.rkt"
         "../highscore/session.rkt"
         "../bonus/bomb/session.rkt"
         (only-in "../fight/state.rkt" fight-state-tick fight-state-master set-fight-state-master!
                  fight-display fight-display-hud fight-hud fight-hud-phase fight-hud-scores)
         "../audio/audio-trace.rkt"
         "../audio/effects-engine.rkt"
         "../bonus/ball/session.rkt")
(require racket/unit
         "../app/interfaces.rkt"
         "../app/state-link.rkt")

(provide trace@)

; trace@ : unit?
;   Starts, annotates and saves bounded GUI/audio trace sessions for one game window.
(define-unit trace@
  (import configuration^ audio^ input^ scenes^ scores^ theme^)
  (export trace^)

  ; attract : syntax
  ;   Shared access to the idle-demo session controlling the title, computer fight and Top 50 cycle.
  (define-state-link attract attract-ref attract-set!)

  ; bomb-current : syntax
  ;   Shared access to the bomb session currently presented, from practice or campaign progression.
  (define-state-link bomb-current bomb-current-ref bomb-current-set!)

  ; campaign : syntax
  ;   Shared access to the match progression state coordinating fights and bonus turns.
  (define-state-link campaign campaign-ref campaign-set!)

  ; christmas : syntax
  ;   Shared access to the Christmas-mode activation state and decorative animation clock.
  (define-state-link christmas christmas-ref christmas-set!)

  ; effects : syntax
  ;   Shared access to the audio engine that sends music and sound-effect commands to its worker.
  (define-state-link effects effects-ref effects-set!)

  ; fight : syntax
  ;   Shared access to the active fight simulation, or #f before a fight has been prepared.
  (define-state-link fight fight-ref fight-set!)

  ; input : syntax
  ;   Shared access to the held keyboard controls and input-edge state for the local player.
  (define-state-link input input-ref input-set!)

  ; match-sources : syntax
  ;   Shared access to the vector assigning each human fighter a keyboard or controller source.
  (define-state-link match-sources match-sources-ref match-sources-set!)

  ; scene : syntax
  ;   Shared access to the active presentation selector, such as title, fight, bonus, bomb or
  ;   highscores.
  (define-state-link scene scene-ref scene-set!)

  ; score-session : syntax
  ;   Shared access to the Top 50 browsing and joystick initials-entry state.
  (define-state-link score-session score-session-ref score-session-set!)

  ; score-source : syntax
  ;   Shared access to the input source allowed to control high-score browsing or initials entry.
  (define-state-link score-source score-source-ref score-source-set!)

  ; session : syntax
  ;   Shared access to the installed ball bonus session, from practice or campaign progression.
  (define-state-link session session-ref session-set!)

  ; setup : syntax
  ;   Shared access to the pre-match assignment screen for joining human players.
  (define-state-link setup setup-ref setup-set!)

  ; solo-pad : syntax
  ;   Shared access to the SDL instance ID of the controller selected for solo play, or #f.
  (define-state-link solo-pad solo-pad-ref solo-pad-set!)

  ; title : syntax
  ;   Shared access to the title animation model, or #f when its presentation is not active.
  (define-state-link title title-ref title-set!)

  ; trace-state : (or/c #f tracer?)
  ;   The active GUI event-timing recorder.
  (define trace-state #f)

  ; trace-output-path : (or/c #f path?)
  ;   Actual output path chosen for the current recording without overwriting earlier trace files.
  (define trace-output-path #f)

  ; trace-auto-save-timer : (or/c #f (is-a?/c timer%))
  ;   Timer that ends and saves the bounded trace session after its configured duration.
  (define trace-auto-save-timer #f)

  ; audio-trace-state : (or/c #f audio-trace?)
  ;   The collector for audio timing and buffer-depth diagnostics.
  (define audio-trace-state #f)

  ; stop-trace-auto-save! : -> void?
  ;   Cancels the pending automatic save callback and clears its timer reference.
  (define (stop-trace-auto-save!)
    (when trace-auto-save-timer
      (send trace-auto-save-timer stop)
      (set! trace-auto-save-timer #f)))

  ; next-trace-output-path : path-string? -> path?
  ;   A repeated restart must preserve already captured evidence.
  (define (next-trace-output-path path)
    ;; A repeated restart must preserve already captured evidence.  Keep the
    ;; requested name for the first capture, then add -2, -3, and so on.
    (define base-path (if (path? path) path (string->path path)))
    (define file-name (path->string (file-name-from-path base-path)))
    (define name-parts (regexp-match #rx"^(.+)(\\.[^.]+)$" file-name))
    (define stem (if name-parts (cadr name-parts) file-name))
    (define extension (if name-parts (caddr name-parts) ""))
    (define directory (or (path-only base-path) (current-directory)))
    (let loop ([index 1])
      (define candidate
        (if (= index 1)
            base-path
            (build-path directory (format "~a-~a~a" stem index extension))))
      (if (file-exists? candidate)
          (loop (add1 index))
          candidate)))

  ; start-event-trace-session! : -> void?
  ;   Replaces the previous recording and schedules a bounded automatic save after restart.
  (define (start-event-trace-session!)
    (define audio-scene? (or (bonus-scene?) (bomb-scene?) (fight-scene?)))
    (when (or event-trace-path (and audio-trace-path audio-scene?))
      ;; Restart replaces an unfinished attempt rather than mixing its events
      ;; with the new round.  No partial CSV is written for the discarded run.
      (stop-trace-auto-save!)
      (when trace-state
        (discard-gui-event-tracer! trace-state)
        (set! trace-state #f))
      (when event-trace-path
        (set! trace-output-path (next-trace-output-path event-trace-path))
        (set! trace-state (start-gui-event-tracer trace-output-path))
        (trace-input! 'christmas-state (christmas-state-enabled? christmas))
        (eprintf "IK+ event trace started: ~a (auto-save in ~a s)\n"
                 trace-output-path (/ trace-ms 1000)))
      (when audio-trace-state
        (set! audio-trace-state #f)
        (effects-trace! effects #f))
      (when (and audio-trace-path audio-scene?)
        (set! audio-trace-state (make-audio-trace #:scene scene))
        (effects-trace! effects #t))
      (set! trace-auto-save-timer
            (new timer%
                 [notify-callback
                  (lambda ()
                    (set! trace-auto-save-timer #f)
                    (save-event-trace!))]))
      (send trace-auto-save-timer start trace-ms #t)))

  ; trace-input! : symbol? any/c [(or/c #f real?)] [(or/c #f real?)] [#:code (or/c #f (integer-in 0
  ;     31))] [#:codes (or/c #f (vectorof (integer-in 0 31)))] [#:slot (or/c #f (integer-in 0 2))]
  ;     [#:device (or/c #f exact-positive-integer?)] -> void?
  ;   Records scene input with device identity, connection/sample serials, sample age and per-player
  ;   assignments/codes.
  (define (trace-input! name detail [began #f] [finished #f]
                        #:code [code #f] #:codes [codes #f] #:slot [slot #f] #:device [id #f])
    (when trace-state
      (define now (or finished (current-inexact-milliseconds)))
      (define source (or id (and slot (input-source slot))))
      (define sample (pad-sample source))
      (define slots (or match-sources (and setup (player-setup-sources setup))
                        (and (attract-playback?) '#(#f #f #f))))
      (trace-gui-span! trace-state name (or began now) now
                       #:input (list scene
                                     (and sample (controller-sample-sequence sample))
                                     (and sample (controller-sample-generation sample))
                                     code
                                     (and code sample (player-input-pad-ready? input source)
                                          (- (current-inexact-monotonic-milliseconds)
                                             (controller-sample-time-ms sample)))
                                     detail (and slot (add1 slot)) (and (number? source) source)
                                     (or slots (vector 'keyboard solo-pad))
                                     (and codes (vector-ref codes 0))
                                     (and codes (vector-ref codes 1))
                                     (and codes (vector-ref codes 2))
                                     (and codes
                                          (for/vector #:length 3 ([i (in-range 3)])
                                            (define s (pad-sample (input-source i)))
                                            (and s (controller-sample-generation s))))))))

  ; trace-title-span! : symbol? real? real? -> void?
  ;   Records a timed title operation with its animation stage, tick, preview frame and publication
  ;   revision.
  (define (trace-title-span! name start end)
    (trace-gui-span! trace-state name start end
                     (list 'title (title-state-stage title) (title-state-tick title)
                           (title-state-preview-frame title) (title-frame-revision title))))

  ; trace-bonus-sound! : symbol? (or/c #f byte?) (or/c #f symbol?) (or/c #f symbol?) (or/c #f
  ;     exact-nonnegative-integer?) exact-nonnegative-integer? exact-nonnegative-integer?
  ;     exact-nonnegative-integer? -> void?
  ;   Records a bonus sound request using the active campaign or practice tick and current audio
  ;   generation.
  (define (trace-bonus-sound! phase id context source slot impact deflection delay)
    (audio-trace-model! audio-trace-state
                        (cond [campaign (campaign-tick campaign)]
                              [(bomb-scene?) (bomb-session-tick bomb-current)]
                              [else (bonus-session-tick session)])
                        (effects-engine-generation effects)
                        phase id context source slot impact deflection delay))

  ; trace-campaign-event! : symbol? any/c -> void?
  ;   Routes fight events to their specialized trace and formats progression events with decimal
  ;   scores and bonus metadata.
  (define (trace-campaign-event! kind detail)
    (if (memq kind '(publication round-phase contact sound))
        (trace-fight-event! kind detail)
        (when trace-state
          (define now (current-inexact-milliseconds))
          (match-define (list generation tick round nominal played difficulty slot phase totals
                              ball-difficulty bomb-difficulty payload)
            detail)
          (trace-gui-span! trace-state kind now now
                           #:campaign (list generation tick (bcd->integer round) nominal played
                                            difficulty slot phase (map bcd->integer totals)
                                            ball-difficulty bomb-difficulty payload)))))

  ; trace-fight-event! : symbol? any/c -> void?
  ;   Records fight publication, phase, contact and pause events, routing sound requests to the audio
  ;   trace when enabled.
  (define (trace-fight-event! kind detail)
    (when trace-state
      (define at (current-inexact-milliseconds))
      (case kind
        [(publication)
         (match-define (list tick frame phase) detail)
         (trace-gui-span! trace-state 'fight-publication at at
                          #:fight (list tick frame phase #f #f #f #f #f))]
        [(round-phase)
         (match-define (list phase round ticks id) detail)
         (trace-gui-span! trace-state 'fight-phase at at
                          #:fight (list (fight-state-tick fight) #f phase round #f #f #f #f))]
        [(contact)
         (trace-gui-span! trace-state 'fight-contact at at
                          #:fight (list (fight-state-tick fight) #f #f #f
                                        (fight-contact-attacker detail)
                                        (fight-contact-target detail)
                                        (fight-contact-attack-index detail)
                                        (fight-contact-class detail)))]
        [(pause-entered pause-resumed)
         (trace-gui-span! trace-state kind at at detail)]))
    (when (and audio-trace-state (eq? kind 'sound))
      (match-define (list phase id lane source slot delay) detail)
      (audio-trace-model! audio-trace-state (if campaign (campaign-tick campaign)
                                                (fight-state-tick fight))
                          (effects-engine-generation effects) phase id lane source slot
                          #f #f delay)))

  ; record-attract! : symbol? [any/c] -> void?
  ;   Records idle-loop phase, generation, cycle and seed, and forwards the same observation to an
  ;   optional test callback.
  (define (record-attract! kind [detail #f])
    (when (or trace-state on-attract-event)
      (define phase (attract-session-phase attract))
      (define generation (attract-session-generation attract))
      (define cycles (attract-session-cycles attract))
      (define seed (attract-session-seed attract))
      (define tick (case scene
                     [(title) (and title (title-state-service-count title))]
                     [(fight) (and fight (fight-state-tick fight))]
                     [(highscores) (and score-session (highscore-session-tick score-session))]
                     [else #f]))
      (trace-input! kind (list phase generation cycles tick seed detail)
                    #:device (and (memq kind '(attract-start attract-cancel)) (number?
                                                                               detail) detail))
      (when on-attract-event
        (on-attract-event (attract-event kind phase generation cycles scene tick seed detail)))))

  ; trace-highscore! : symbol? any/c [(or/c #f string?)] -> void?
  ;   Records a score-screen event with its attempt ID, fighter slot and controlling device.
  (define (trace-highscore! event detail [id #f])
    (when trace-state
      (define entry (and score-session (highscore-session-entry score-session)))
      (trace-input! event (list (or id (and entry (initials-entry-id entry))) detail)
                    #:slot (and entry (initials-entry-slot entry))
                    #:device (and score-source (not (eq? score-source 'keyboard)) solo-pad))))

  ; trace-restart! : -> void?
  ;   Starts a fresh bounded recording and writes the restart input boundary and current
  ;   scene/progression state.
  (define (trace-restart!)
    (start-event-trace-session!)
    (trace-input! 'input-boundary 'restart)
    (when trace-state
      (if campaign
          (trace-campaign-event! 'game-restart (append (campaign-diagnostics campaign) '(#f)))
          (let ([now (current-inexact-milliseconds)])
            (trace-gui-span! trace-state 'game-restart now now (list scene #f #f #f #f))))))

  ; save-event-trace! : -> void?
  ;   Stops the pending save timer and writes the current trace at most once.
  (define (save-event-trace!)
    (stop-trace-auto-save!)
    (when audio-trace-state
      (define active-audio-trace audio-trace-state)
      (set! audio-trace-state #f)
      (effects-trace! effects #f)
      (save-audio-trace! active-audio-trace audio-trace-path))
    (when trace-state
      (define active-trace trace-state)
      (set! trace-state #f)
      (set! trace-output-path #f)
      (with-handlers ([exn:fail?
                       (lambda (exn)
                         (eprintf "IK+ could not save GUI trace: ~a\n"
                                  (exn-message exn)))])
        (finish-gui-event-tracer! active-trace))))

  ; trace-state-ref : -> (or/c #f tracer?)
  ;   Returns the active GUI event-timing recorder.
  (define (trace-state-ref) trace-state)

  ; trace-state-set! : (or/c #f tracer?) -> void?
  ;   Replaces the active GUI event-timing recorder.
  (define (trace-state-set! value) (set! trace-state value))

  ; audio-trace-state-ref : -> (or/c #f audio-trace?)
  ;   Returns the collector for audio timing and buffer-depth diagnostics.
  (define (audio-trace-state-ref) audio-trace-state)

  ; audio-trace-state-set! : (or/c #f audio-trace?) -> void?
  ;   Replaces the collector for audio timing and buffer-depth diagnostics.
  (define (audio-trace-state-set! value) (set! audio-trace-state value)))
