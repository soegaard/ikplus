#lang racket

;;; Diagnostics / Restart-Bounded Trace Sessions

;; Coordinates optional GUI and audio recordings with application restarts and scene metadata.
;; make-trace-controller returns operations over the active collectors, chosen output path and
;; automatic-save timer. Scene queries and notifications are explicit callback arguments.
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
         "../bonus/ball/session.rkt")

(provide make-trace-controller
         (struct-out trace-controller))

(struct trace-controller
        (audio-trace-state-ref record-attract!
                               save-event-trace!
                               start-event-trace-session!
                               trace-bonus-sound!
                               trace-campaign-event!
                               trace-fight-event!
                               trace-highscore!
                               trace-input!
                               trace-restart!
                               trace-state-ref
                               trace-title-span!)
  #:transparent)
;; audio-trace-state-ref : (-> (or/c #f audio-trace?))
;;   Returns the collector for audio timing and buffer-depth diagnostics.
;; record-attract! : (->* (symbol?) (any/c) void?)
;;   Records idle-loop phase, generation, cycle and seed, and forwards the same observation to an
;;   optional test callback.
;; save-event-trace! : (-> void?)
;;   Stops the pending save timer and writes the current trace at most once.
;; start-event-trace-session! : (-> void?)
;;   Replaces the previous recording and schedules a bounded automatic save after restart.
;; trace-bonus-sound! : (-> symbol? (or/c #f byte?) (or/c #f symbol?) (or/c #f symbol?) (or/c #f
;;     exact-nonnegative-integer?) exact-nonnegative-integer? exact-nonnegative-integer?
;;     exact-nonnegative-integer? void?)
;;   Records a bonus sound request using the active campaign or practice tick and current audio
;;   generation.
;; trace-campaign-event! : (-> symbol? any/c void?)
;;   Routes fight events to their specialized trace and formats progression events with decimal scores
;;   and bonus metadata.
;; trace-fight-event! : (-> symbol? any/c void?)
;;   Records fight publication, phase, contact and pause events, routing sound requests to the audio
;;   trace when enabled.
;; trace-highscore! : (->* (symbol? any/c) ((or/c #f string?)) void?)
;;   Records a score-screen event with its attempt ID, fighter slot and controlling device.
;; trace-input! : (->* (symbol? any/c) ((or/c #f real?) (or/c #f real?) #:code (or/c #f (integer-in 0
;;     31)) #:codes (or/c #f (vectorof (integer-in 0 31))) #:slot (or/c #f (integer-in 0 2)) #:device
;;     (or/c #f exact-positive-integer?)) void?)
;;   Records scene input with device identity, connection/sample serials, sample age and per-player
;;   assignments/codes.
;; trace-restart! : (-> void?)
;;   Starts a fresh bounded recording and writes the restart input boundary and current
;;   scene/progression state.
;; trace-state-ref : (-> (or/c #f tracer?))
;;   Returns the active GUI event-timing recorder.
;; trace-title-span! : (-> symbol? real? real? void?)
;;   Records a timed title operation with its animation stage, tick, preview frame and publication
;;   revision.

; make-trace-controller : #:audio-trace-path (or/c #f path-string?) #:bomb-difficulty (integer-in 0 7)
;     #:event-trace-path (or/c #f path-string?) #:on-attract-event (or/c #f (-> attract-event? void?))
;     #:trace-ms exact-positive-integer? #:attract-playback? (-> (or/c #f (listof (or/c 'demo
;     'scores)))) #:attract-ref (-> attract-session?) #:bomb-current-ref (-> (or/c #f bomb-session?))
;     #:bomb-scene? (-> boolean?) #:bonus-scene? (-> boolean?) #:campaign-ref (-> (or/c #f campaign?))
;     #:christmas-ref (-> christmas-state?) #:effects-ref (-> effects-engine?) #:fight-ref (-> (or/c
;     #f fight-state?)) #:fight-scene? (-> boolean?) #:input-ref (-> player-input?) #:input-source (->
;     (integer-in 0 2) (or/c #f 'keyboard exact-positive-integer?)) #:match-sources-ref (-> (or/c #f
;     (vectorof (or/c #f 'keyboard exact-positive-integer?)))) #:pad-sample (-> (or/c #f symbol?
;     exact-positive-integer?) (or/c #f controller-sample?)) #:scene-ref (-> (or/c 'title 'fight
;     'bonus 'bomb 'highscores)) #:score-session-ref (-> (or/c #f highscore-session?))
;     #:score-source-ref (-> (or/c #f 'solo 'pad 'keyboard)) #:session-ref (-> (or/c #f
;     bonus-session?)) #:setup-ref (-> (or/c #f player-setup?)) #:solo-pad-ref (-> (or/c #f
;     exact-positive-integer?)) #:title-ref (-> (or/c #f title-state?)) -> trace-controller?
;   Creates trace-session coordination; a restart starts collectors and the automatic-save timer.
(define (make-trace-controller #:audio-trace-path audio-trace-path
                               #:bomb-difficulty bomb-difficulty
                               #:event-trace-path event-trace-path
                               #:on-attract-event on-attract-event
                               #:trace-ms trace-ms
                               #:attract-playback? attract-playback?
                               #:attract-ref attract-ref
                               #:bomb-current-ref bomb-current-ref
                               #:bomb-scene? bomb-scene?
                               #:bonus-scene? bonus-scene?
                               #:campaign-ref campaign-ref
                               #:christmas-ref christmas-ref
                               #:effects-ref effects-ref
                               #:fight-ref fight-ref
                               #:fight-scene? fight-scene?
                               #:input-ref input-ref
                               #:input-source input-source
                               #:match-sources-ref match-sources-ref
                               #:pad-sample pad-sample
                               #:scene-ref scene-ref
                               #:score-session-ref score-session-ref
                               #:score-source-ref score-source-ref
                               #:session-ref session-ref
                               #:setup-ref setup-ref
                               #:solo-pad-ref solo-pad-ref
                               #:title-ref title-ref)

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
    (define base-path
      (if (path? path)
          path
          (string->path path)))
    (define file-name (path->string (file-name-from-path base-path)))
    (define name-parts (regexp-match #rx"^(.+)(\\.[^.]+)$" file-name))
    (define stem
      (if name-parts
          (cadr name-parts)
          file-name))
    (define extension
      (if name-parts
          (caddr name-parts)
          ""))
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
        (trace-input! 'christmas-state (christmas-state-enabled? (christmas-ref)))
        (eprintf "IK+ event trace started: ~a (auto-save in ~a s)\n"
                 trace-output-path
                 (/ trace-ms 1000)))
      (when audio-trace-state
        (set! audio-trace-state #f)
        (effects-trace! (effects-ref) #f))
      (when (and audio-trace-path audio-scene?)
        (set! audio-trace-state (make-audio-trace #:scene (scene-ref)))
        (effects-trace! (effects-ref) #t))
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
  (define (trace-input! name
                        detail
                        [began #f]
                        [finished #f]
                        #:code [code #f]
                        #:codes [codes #f]
                        #:slot [slot #f]
                        #:device [id #f])
    (when trace-state
      (define now (or finished (current-inexact-milliseconds)))
      (define source (or id (and slot (input-source slot))))
      (define sample (pad-sample source))
      (define slots
        (or (match-sources-ref)
            (and (setup-ref) (player-setup-sources (setup-ref)))
            (and (attract-playback?) '#(#f #f #f))))
      (trace-gui-span! trace-state
                       name
                       (or began now)
                       now
                       #:input (list (scene-ref)
                                     (and sample (controller-sample-sequence sample))
                                     (and sample (controller-sample-generation sample))
                                     code
                                     (and code
                                          sample
                                          (player-input-pad-ready? (input-ref) source)
                                          (- (current-inexact-monotonic-milliseconds)
                                             (controller-sample-time-ms sample)))
                                     detail
                                     (and slot (add1 slot))
                                     (and (number? source) source)
                                     (or slots (vector 'keyboard (solo-pad-ref)))
                                     (and codes (vector-ref codes 0))
                                     (and codes (vector-ref codes 1))
                                     (and codes (vector-ref codes 2))
                                     (and codes
                                          (for/vector #:length 3
                                                      ([i (in-range 3)])
                                            (define s (pad-sample (input-source i)))
                                            (and s (controller-sample-generation s))))))))

  ; trace-title-span! : symbol? real? real? -> void?
  ;   Records a timed title operation with its animation stage, tick, preview frame and publication
  ;   revision.
  (define (trace-title-span! name start end)
    (trace-gui-span! trace-state
                     name
                     start
                     end
                     (list 'title
                           (title-state-stage (title-ref))
                           (title-state-tick (title-ref))
                           (title-state-preview-frame (title-ref))
                           (title-frame-revision (title-ref)))))

  ; trace-bonus-sound! : symbol? (or/c #f byte?) (or/c #f symbol?) (or/c #f symbol?) (or/c #f
  ;     exact-nonnegative-integer?) exact-nonnegative-integer? exact-nonnegative-integer?
  ;     exact-nonnegative-integer? -> void?
  ;   Records a bonus sound request using the active campaign or practice tick and current audio
  ;   generation.
  (define (trace-bonus-sound! phase id context source slot impact deflection delay)
    (audio-trace-model! audio-trace-state
                        (cond
                          [(campaign-ref) (campaign-tick (campaign-ref))]
                          [(bomb-scene?) (bomb-session-tick (bomb-current-ref))]
                          [else (bonus-session-tick (session-ref))])
                        (effects-engine-generation (effects-ref))
                        phase
                        id
                        context
                        source
                        slot
                        impact
                        deflection
                        delay))

  ; trace-campaign-event! : symbol? any/c -> void?
  ;   Routes fight events to their specialized trace and formats progression events with decimal
  ;   scores and bonus metadata.
  (define (trace-campaign-event! kind detail)
    (if (memq kind '(publication round-phase contact sound))
        (trace-fight-event! kind detail)
        (when trace-state
          (define now (current-inexact-milliseconds))
          (match-define (list generation
                              tick
                              round
                              nominal
                              played
                              difficulty
                              slot
                              phase
                              totals
                              ball-difficulty
                              bomb-difficulty
                              payload)
            detail)
          (trace-gui-span! trace-state
                           kind
                           now
                           now
                           #:campaign (list generation
                                            tick
                                            (bcd->integer round)
                                            nominal
                                            played
                                            difficulty
                                            slot
                                            phase
                                            (map bcd->integer totals)
                                            ball-difficulty
                                            bomb-difficulty
                                            payload)))))

  ; trace-fight-event! : symbol? any/c -> void?
  ;   Records fight publication, phase, contact and pause events, routing sound requests to the audio
  ;   trace when enabled.
  (define (trace-fight-event! kind detail)
    (when trace-state
      (define at (current-inexact-milliseconds))
      (case kind
        [(publication)
         (match-define (list tick frame phase) detail)
         (trace-gui-span! trace-state
                          'fight-publication
                          at
                          at
                          #:fight (list tick frame phase #f #f #f #f #f))]
        [(round-phase)
         (match-define (list phase round ticks id) detail)
         (trace-gui-span! trace-state
                          'fight-phase
                          at
                          at
                          #:fight (list (fight-state-tick (fight-ref)) #f phase round #f #f #f #f))]
        [(contact)
         (trace-gui-span! trace-state
                          'fight-contact
                          at
                          at
                          #:fight (list (fight-state-tick (fight-ref))
                                        #f
                                        #f
                                        #f
                                        (fight-contact-attacker detail)
                                        (fight-contact-target detail)
                                        (fight-contact-attack-index detail)
                                        (fight-contact-class detail)))]
        [(pause-entered pause-resumed) (trace-gui-span! trace-state kind at at detail)]))
    (when (and audio-trace-state (eq? kind 'sound))
      (match-define (list phase id lane source slot delay) detail)
      (audio-trace-model! audio-trace-state
                          (if (campaign-ref)
                              (campaign-tick (campaign-ref))
                              (fight-state-tick (fight-ref)))
                          (effects-engine-generation (effects-ref))
                          phase
                          id
                          lane
                          source
                          slot
                          #f
                          #f
                          delay)))

  ; record-attract! : symbol? [any/c] -> void?
  ;   Records idle-loop phase, generation, cycle and seed, and forwards the same observation to an
  ;   optional test callback.
  (define (record-attract! kind [detail #f])
    (when (or trace-state on-attract-event)
      (define phase (attract-session-phase (attract-ref)))
      (define generation (attract-session-generation (attract-ref)))
      (define cycles (attract-session-cycles (attract-ref)))
      (define seed (attract-session-seed (attract-ref)))
      (define tick
        (case (scene-ref)
          [(title) (and (title-ref) (title-state-service-count (title-ref)))]
          [(fight) (and (fight-ref) (fight-state-tick (fight-ref)))]
          [(highscores) (and (score-session-ref) (highscore-session-tick (score-session-ref)))]
          [else #f]))
      (trace-input! kind
                    (list phase generation cycles tick seed detail)
                    #:device
                    (and (memq kind '(attract-start attract-cancel)) (number? detail) detail))
      (when on-attract-event
        (on-attract-event
         (attract-event kind phase generation cycles (scene-ref) tick seed detail)))))

  ; trace-highscore! : symbol? any/c [(or/c #f string?)] -> void?
  ;   Records a score-screen event with its attempt ID, fighter slot and controlling device.
  (define (trace-highscore! event detail [id #f])
    (when trace-state
      (define entry (and (score-session-ref) (highscore-session-entry (score-session-ref))))
      (trace-input!
       event
       (list (or id (and entry (initials-entry-id entry))) detail)
       #:slot (and entry (initials-entry-slot entry))
       #:device (and (score-source-ref) (not (eq? (score-source-ref) 'keyboard)) (solo-pad-ref)))))

  ; trace-restart! : -> void?
  ;   Starts a fresh bounded recording and writes the restart input boundary and current
  ;   scene/progression state.
  (define (trace-restart!)
    (start-event-trace-session!)
    (trace-input! 'input-boundary 'restart)
    (when trace-state
      (if (campaign-ref)
          (trace-campaign-event! 'game-restart (append (campaign-diagnostics (campaign-ref)) '(#f)))
          (let ([now (current-inexact-milliseconds)])
            (trace-gui-span! trace-state 'game-restart now now (list (scene-ref) #f #f #f #f))))))

  ; save-event-trace! : -> void?
  ;   Stops the pending save timer and writes the current trace at most once.
  (define (save-event-trace!)
    (stop-trace-auto-save!)
    (when audio-trace-state
      (define active-audio-trace audio-trace-state)
      (set! audio-trace-state #f)
      (effects-trace! (effects-ref) #f)
      (save-audio-trace! active-audio-trace audio-trace-path))
    (when trace-state
      (define active-trace trace-state)
      (set! trace-state #f)
      (set! trace-output-path #f)
      (with-handlers ([exn:fail? (lambda (exn)
                                   (eprintf "IK+ could not save GUI trace: ~a\n" (exn-message exn)))])
        (finish-gui-event-tracer! active-trace))))

  ; trace-state-ref : -> (or/c #f tracer?)
  ;   Returns the active GUI event-timing recorder.
  (define (trace-state-ref)
    trace-state)

  ; audio-trace-state-ref : -> (or/c #f audio-trace?)
  ;   Returns the collector for audio timing and buffer-depth diagnostics.
  (define (audio-trace-state-ref)
    audio-trace-state)

  (trace-controller audio-trace-state-ref
                    record-attract!
                    save-event-trace!
                    start-event-trace-session!
                    trace-bonus-sound!
                    trace-campaign-event!
                    trace-fight-event!
                    trace-highscore!
                    trace-input!
                    trace-restart!
                    trace-state-ref
                    trace-title-span!))
