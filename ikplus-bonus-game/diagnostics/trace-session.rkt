#lang racket

;;; Diagnostics / Trace Session
;; Owns trace sessions, restart generations and automatic five-second saving.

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
;   Owns trace state and callbacks for one application instance.
(define-unit trace@
  (import configuration^ audio^ input^ scenes^ scores^ theme^)
  (export trace^)

  ; attract : syntax
  ;   Reads and writes attract through its owning component; introduces no copied state.
  (define-state-link attract attract-ref attract-set!)

  ; bomb-current : syntax
  ;   Reads and writes bomb current through its owning component; introduces no copied state.
  (define-state-link bomb-current bomb-current-ref bomb-current-set!)

  ; campaign : syntax
  ;   Reads and writes campaign through its owning component; introduces no copied state.
  (define-state-link campaign campaign-ref campaign-set!)

  ; christmas : syntax
  ;   Reads and writes christmas through its owning component; introduces no copied state.
  (define-state-link christmas christmas-ref christmas-set!)

  ; effects : syntax
  ;   Reads and writes effects through its owning component; introduces no copied state.
  (define-state-link effects effects-ref effects-set!)

  ; fight : syntax
  ;   Reads and writes fight through its owning component; introduces no copied state.
  (define-state-link fight fight-ref fight-set!)

  ; input : syntax
  ;   Reads and writes input through its owning component; introduces no copied state.
  (define-state-link input input-ref input-set!)

  ; match-sources : syntax
  ;   Reads and writes match sources through its owning component; introduces no copied state.
  (define-state-link match-sources match-sources-ref match-sources-set!)

  ; scene : syntax
  ;   Reads and writes scene through its owning component; introduces no copied state.
  (define-state-link scene scene-ref scene-set!)

  ; score-session : syntax
  ;   Reads and writes score session through its owning component; introduces no copied state.
  (define-state-link score-session score-session-ref score-session-set!)

  ; score-source : syntax
  ;   Reads and writes score source through its owning component; introduces no copied state.
  (define-state-link score-source score-source-ref score-source-set!)

  ; session : syntax
  ;   Reads and writes session through its owning component; introduces no copied state.
  (define-state-link session session-ref session-set!)

  ; setup : syntax
  ;   Reads and writes setup through its owning component; introduces no copied state.
  (define-state-link setup setup-ref setup-set!)

  ; solo-pad : syntax
  ;   Reads and writes solo pad through its owning component; introduces no copied state.
  (define-state-link solo-pad solo-pad-ref solo-pad-set!)

  ; title : syntax
  ;   Reads and writes title through its owning component; introduces no copied state.
  (define-state-link title title-ref title-set!)

  ; trace-state : any/c
  ;   Initializes trace state before this component begins servicing events.
  (define trace-state #f)

  ; trace-output-path : any/c
  ;   Initializes trace output path before this component begins servicing events.
  (define trace-output-path #f)

  ; trace-auto-save-timer : any/c
  ;   Initializes trace auto save timer before this component begins servicing events.
  (define trace-auto-save-timer #f)

  ; audio-trace-state : any/c
  ;   Initializes audio trace state before this component begins servicing events.
  (define audio-trace-state #f)

  ; stop-trace-auto-save! : -> void?
  ;   Applies stop trace auto save to the component-owned state.
  (define (stop-trace-auto-save!)
    (when trace-auto-save-timer
      (send trace-auto-save-timer stop)
      (set! trace-auto-save-timer #f)))

  ; next-trace-output-path : any/c -> any/c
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

  ; trace-input! : any/c any/c [any/c] [any/c] [#:code any/c] [#:codes any/c] [#:slot any/c]
  ;     [#:device any/c] -> void?
  ;   Records input in the supplied mutable state.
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

  ; trace-title-span! : any/c any/c any/c -> any/c
  ;   Records title span in the supplied mutable state.
  (define (trace-title-span! name start end)
    (trace-gui-span! trace-state name start end
                     (list 'title (title-state-stage title) (title-state-tick title)
                           (title-state-preview-frame title) (title-frame-revision title))))

  ; trace-bonus-sound! : any/c any/c any/c any/c any/c any/c any/c any/c -> any/c
  ;   Records bonus sound in the supplied mutable state.
  (define (trace-bonus-sound! phase id context source slot impact deflection delay)
    (audio-trace-model! audio-trace-state
                        (cond [campaign (campaign-tick campaign)]
                              [(bomb-scene?) (bomb-session-tick bomb-current)]
                              [else (bonus-session-tick session)])
                        (effects-engine-generation effects)
                        phase id context source slot impact deflection delay))

  ; trace-campaign-event! : any/c any/c -> any/c
  ;   Records campaign event in the supplied mutable state.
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

  ; trace-fight-event! : any/c any/c -> void?
  ;   Records fight event in the supplied mutable state.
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

  ; record-attract! : any/c [any/c] -> void?
  ;   Records attract in the supplied mutable state.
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

  ; trace-highscore! : any/c any/c [any/c] -> void?
  ;   Records highscore in the supplied mutable state.
  (define (trace-highscore! event detail [id #f])
    (when trace-state
      (define entry (and score-session (highscore-session-entry score-session)))
      (trace-input! event (list (or id (and entry (initials-entry-id entry))) detail)
                    #:slot (and entry (initials-entry-slot entry))
                    #:device (and score-source (not (eq? score-source 'keyboard)) solo-pad))))

  ; trace-restart! : -> void?
  ;   Records restart in the component-owned state.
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

  ; trace-state-ref : -> any/c
  ;   Reads the current trace state from this component.
  (define (trace-state-ref) trace-state)

  ; trace-state-set! : any/c -> void?
  ;   Replaces this component’s trace state with the supplied value.
  (define (trace-state-set! value) (set! trace-state value))

  ; audio-trace-state-ref : -> any/c
  ;   Reads the current audio trace state from this component.
  (define (audio-trace-state-ref) audio-trace-state)

  ; audio-trace-state-set! : any/c -> void?
  ;   Replaces this component’s audio trace state with the supplied value.
  (define (audio-trace-state-set! value) (set! audio-trace-state value)))
