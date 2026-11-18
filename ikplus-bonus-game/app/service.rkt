#lang racket

;;; App / Service
;; Services controller input, 50 Hz scene steps and frame requests in their original order.

(require racket/class
         racket/gui/base
         racket/list
         "../attract/session.rkt"
         "../attract/scenes.rkt"
         "../christmas/state.rkt"
         "../game/pause-control.rkt"
         "../diagnostics/event-trace.rkt"
         "../input/actions.rkt"
         "../input/players.rkt"
         "../title/model.rkt"
         "../fight/session.rkt"
         "../campaign/session.rkt"
         "../bonus/bomb/session.rkt"
         "../bonus/bomb/render.rkt"
         "../audio/audio-trace.rkt"
         "../audio/effects-engine.rkt"
         "../scenery/background.rkt"
         "../scenery/ambient.rkt"
         "../scenery/water.rkt"
         "../bonus/ball/session.rkt")
(require racket/unit
         "../game/timing.rkt"
         "../diagnostics/captures/config.rkt"
         "interfaces.rkt"
         "state-link.rkt")

(provide service@)

; service@ : unit?
;   Owns service state and callbacks for one application instance.
(define-unit service@
  (import configuration^ ambient^ audio^ captures^ clock^ diagnostics^ input^ lifecycle^
          pause^ periscope^ presenter^ scenery^ scenes^ scores^ theme^ timing^ trace^ window^)
  (export service^)

  ; ambient-capture-target : syntax
  ;   Reads and writes ambient capture target through its owning component; introduces no copied
  ;   state.
  (define-state-link ambient-capture-target ambient-capture-target-ref ambient-capture-target-set!)

  ; ambient-panel-order : syntax
  ;   Reads and writes ambient panel order through its owning component; introduces no copied state.
  (define-state-link ambient-panel-order ambient-panel-order-ref ambient-panel-order-set!)

  ; ambient-recorded-count : syntax
  ;   Reads and writes ambient recorded count through its owning component; introduces no copied
  ;   state.
  (define-state-link ambient-recorded-count ambient-recorded-count-ref ambient-recorded-count-set!)

  ; ambient-recording : syntax
  ;   Reads and writes ambient recording through its owning component; introduces no copied state.
  (define-state-link ambient-recording ambient-recording-ref ambient-recording-set!)

  ; ambient-showcase-state : syntax
  ;   Reads and writes ambient showcase state through its owning component; introduces no copied
  ;   state.
  (define-state-link ambient-showcase-state ambient-showcase-state-ref ambient-showcase-state-set!)

  ; attract : syntax
  ;   Reads and writes attract through its owning component; introduces no copied state.
  (define-state-link attract attract-ref attract-set!)

  ; audio-trace-state : syntax
  ;   Reads and writes audio trace state through its owning component; introduces no copied state.
  (define-state-link audio-trace-state audio-trace-state-ref audio-trace-state-set!)

  ; background-animations? : syntax
  ;   Reads and writes background animations through its owning component; introduces no copied
  ;   state.
  (define-state-link background-animations? background-animations?-ref background-animations?-set!)

  ; bomb-current : syntax
  ;   Reads and writes bomb current through its owning component; introduces no copied state.
  (define-state-link bomb-current bomb-current-ref bomb-current-set!)

  ; bomb-practice : syntax
  ;   Reads and writes bomb practice through its owning component; introduces no copied state.
  (define-state-link bomb-practice bomb-practice-ref bomb-practice-set!)

  ; bomb-renderer : syntax
  ;   Reads and writes bomb renderer through its owning component; introduces no copied state.
  (define-state-link bomb-renderer bomb-renderer-ref bomb-renderer-set!)

  ; campaign : syntax
  ;   Reads and writes campaign through its owning component; introduces no copied state.
  (define-state-link campaign campaign-ref campaign-set!)

  ; catch-up-bursts : syntax
  ;   Reads and writes catch up bursts through its owning component; introduces no copied state.
  (define-state-link catch-up-bursts catch-up-bursts-ref catch-up-bursts-set!)

  ; christmas : syntax
  ;   Reads and writes christmas through its owning component; introduces no copied state.
  (define-state-link christmas christmas-ref christmas-set!)

  ; clock-revision : syntax
  ;   Reads and writes clock revision through its owning component; introduces no copied state.
  (define-state-link clock-revision clock-revision-ref clock-revision-set!)

  ; closed? : syntax
  ;   Reads and writes closed through its owning component; introduces no copied state.
  (define-state-link closed? closed?-ref closed?-set!)

  ; collisions? : syntax
  ;   Reads and writes collisions through its owning component; introduces no copied state.
  (define-state-link collisions? collisions?-ref collisions?-set!)

  ; effects : syntax
  ;   Reads and writes effects through its owning component; introduces no copied state.
  (define-state-link effects effects-ref effects-set!)

  ; extra-catch-up-ticks : syntax
  ;   Reads and writes extra catch up ticks through its owning component; introduces no copied
  ;   state.
  (define-state-link extra-catch-up-ticks extra-catch-up-ticks-ref extra-catch-up-ticks-set!)

  ; failed? : syntax
  ;   Reads and writes failed through its owning component; introduces no copied state.
  (define-state-link failed? failed?-ref failed?-set!)

  ; fight : syntax
  ;   Reads and writes fight through its owning component; introduces no copied state.
  (define-state-link fight fight-ref fight-set!)

  ; fight-error : syntax
  ;   Reads and writes fight error through its owning component; introduces no copied state.
  (define-state-link fight-error fight-error-ref fight-error-set!)

  ; fight-pause-phase? : syntax
  ;   Reads and writes fight pause phase through its owning component; introduces no copied state.
  (define-state-link fight-pause-phase? fight-pause-phase?-ref fight-pause-phase?-set!)

  ; fight-pause-start-ms : syntax
  ;   Reads and writes fight pause start ms through its owning component; introduces no copied
  ;   state.
  (define-state-link fight-pause-start-ms fight-pause-start-ms-ref fight-pause-start-ms-set!)

  ; input : syntax
  ;   Reads and writes input through its owning component; introduces no copied state.
  (define-state-link input input-ref input-set!)

  ; leaf-panel-backgrounds : syntax
  ;   Reads and writes leaf panel backgrounds through its owning component; introduces no copied
  ;   state.
  (define-state-link leaf-panel-backgrounds leaf-panel-backgrounds-ref leaf-panel-backgrounds-set!)

  ; match-sources : syntax
  ;   Reads and writes match sources through its owning component; introduces no copied state.
  (define-state-link match-sources match-sources-ref match-sources-set!)

  ; max-timer-gap-ms : syntax
  ;   Reads and writes max timer gap ms through its owning component; introduces no copied state.
  (define-state-link max-timer-gap-ms max-timer-gap-ms-ref max-timer-gap-ms-set!)

  ; music? : syntax
  ;   Reads and writes music through its owning component; introduces no copied state.
  (define-state-link music? music?-ref music?-set!)

  ; pause-control : syntax
  ;   Reads and writes pause control through its owning component; introduces no copied state.
  (define-state-link pause-control pause-control-ref pause-control-set!)

  ; paused? : syntax
  ;   Reads and writes paused through its owning component; introduces no copied state.
  (define-state-link paused? paused?-ref paused?-set!)

  ; periscope-recorded-count : syntax
  ;   Reads and writes periscope recorded count through its owning component; introduces no copied
  ;   state.
  (define-state-link periscope-recorded-count periscope-recorded-count-ref
    periscope-recorded-count-set!)

  ; periscope-recording : syntax
  ;   Reads and writes periscope recording through its owning component; introduces no copied state.
  (define-state-link periscope-recording periscope-recording-ref periscope-recording-set!)

  ; periscope-showcase-state : syntax
  ;   Reads and writes periscope showcase state through its owning component; introduces no copied
  ;   state.
  (define-state-link periscope-showcase-state periscope-showcase-state-ref
    periscope-showcase-state-set!)

  ; player-hit? : syntax
  ;   Reads and writes player hit through its owning component; introduces no copied state.
  (define-state-link player-hit? player-hit?-ref player-hit?-set!)

  ; previous-ms : syntax
  ;   Reads and writes previous ms through its owning component; introduces no copied state.
  (define-state-link previous-ms previous-ms-ref previous-ms-set!)

  ; remainder-ms : syntax
  ;   Reads and writes remainder ms through its owning component; introduces no copied state.
  (define-state-link remainder-ms remainder-ms-ref remainder-ms-set!)

  ; restart-trace-pending? : syntax
  ;   Reads and writes restart trace pending through its owning component; introduces no copied
  ;   state.
  (define-state-link restart-trace-pending? restart-trace-pending?-ref restart-trace-pending?-set!)

  ; restart-until-ms : syntax
  ;   Reads and writes restart until ms through its owning component; introduces no copied state.
  (define-state-link restart-until-ms restart-until-ms-ref restart-until-ms-set!)

  ; scene : syntax
  ;   Reads and writes scene through its owning component; introduces no copied state.
  (define-state-link scene scene-ref scene-set!)

  ; score-closing? : syntax
  ;   Reads and writes score closing through its owning component; introduces no copied state.
  (define-state-link score-closing? score-closing?-ref score-closing?-set!)

  ; session : syntax
  ;   Reads and writes session through its owning component; introduces no copied state.
  (define-state-link session session-ref session-set!)

  ; solo-pad : syntax
  ;   Reads and writes solo pad through its owning component; introduces no copied state.
  (define-state-link solo-pad solo-pad-ref solo-pad-set!)

  ; sounds? : syntax
  ;   Reads and writes sounds through its owning component; introduces no copied state.
  (define-state-link sounds? sounds?-ref sounds?-set!)

  ; title : syntax
  ;   Reads and writes title through its owning component; introduces no copied state.
  (define-state-link title title-ref title-set!)

  ; title-start-ms : syntax
  ;   Reads and writes title start ms through its owning component; introduces no copied state.
  (define-state-link title-start-ms title-start-ms-ref title-start-ms-set!)

  ; title-unavailable? : syntax
  ;   Reads and writes title unavailable through its owning component; introduces no copied state.
  (define-state-link title-unavailable? title-unavailable?-ref title-unavailable?-set!)

  ; trace-state : syntax
  ;   Reads and writes trace state through its owning component; introduces no copied state.
  (define-state-link trace-state trace-state-ref trace-state-set!)

  ; view : syntax
  ;   Reads and writes view through its owning component; introduces no copied state.
  (define-state-link view view-ref view-set!)

  ; water-state : syntax
  ;   Reads and writes water state through its owning component; introduces no copied state.
  (define-state-link water-state water-state-ref water-state-set!)

  ; ticker : any/c
  ;   Initializes ticker before this component begins servicing events.
  (define ticker #f)

  ; bonus-single-step! : any/c -> void?
  ;   Applies bonus single step to the supplied mutable state.
  (define (bonus-single-step! code)
    (unless (or failed? closed?)
      (scenery-service-step!)
      ;; Sample EACH logical 50 Hz tick, not GPU callbacks. A skipped or
      ;; coalesced render therefore cannot omit poses from the diagnostic.
      (when periscope-showcase-state
        (periscope-showcase-step! periscope-showcase-state)
        (vector-set!
         periscope-recording periscope-recorded-count
         (captured-periscope-frame
          (periscope-showcase-views periscope-showcase-state)
          (for/vector ([row (in-range 21)])
            (water-reflection-frame water-state row))
          (for/vector ([point (in-range 18)])
            (water-shore-frame water-state point))))
        (set! periscope-recorded-count (add1 periscope-recorded-count))
        (when (= periscope-recorded-count periscope-capture-length)
          (set! periscope-showcase-state #f)
          (begin-periscope-export!)))
      (when ambient-showcase-state
        (when leaf-panel-backgrounds
          ;; Erase yesterday's crawler footprint, before its next pose.
          ;; Capture each panel's independent leaf pixels without affecting
          ;; normal scenery, the other ambient captures or the ball game.
          (for ([panel (in-list leaf-ambient-panels)]
                [bg (in-vector leaf-panel-backgrounds)])
            (for ([view (in-list (ambient-showcase-views ambient-showcase-state panel))])
              (background-erase-crawler-trail!
               bg (ambient-view-x view) (ambient-view-y view)))))
        (ambient-showcase-step! ambient-showcase-state)
        (vector-set!
         ambient-recording ambient-recorded-count
         (captured-ambient-frame
          (for/list ([panel (in-list ambient-panel-order)])
            (ambient-showcase-views ambient-showcase-state panel))
          (for/vector ([row (in-range 21)])
            (water-reflection-frame water-state row))
          (for/vector ([point (in-range 18)])
            (water-shore-frame water-state point))
          (and leaf-panel-backgrounds
               (for/list ([bg (in-vector leaf-panel-backgrounds)])
                 (append*
                  (for/list ([leaf (in-list (background-world-grounded bg))])
                    (grounded-leaf-visible-parts leaf)))))))
        (set! ambient-recorded-count (add1 ambient-recorded-count))
        (when (= ambient-recorded-count ambient-capture-target)
          (set! ambient-showcase-state #f)
          (begin-ambient-export!)))
      (define intent
        (bonus-step! session code
                     #:collisions? collisions? #:player-hit? player-hit?
                     #:trace (and audio-trace-state trace-bonus-sound!)))
      (bonus-take-awards! session)
      intent))

  ; title-single-step! : -> void?
  ;   Applies title single step to the component-owned state.
  (define (title-single-step!)
    (with-handlers ([exn:fail?
                     (lambda (e)
                       (set! title-unavailable? #t)
                       (eprintf "IK+ title stopped: ~a. Starting the bonus round.\n"
                                (exn-message e))
                       (enter-bonus!))])
      (define started (and trace-state (current-inexact-milliseconds)))
      (when (title-finished? title) (title-reset! title))
      (define transition (attract-title-step! attract title))
      (when trace-state (trace-title-span! 'title-step started (current-inexact-milliseconds)))
      (when (eq? transition 'begin-demo)
        (record-attract! 'attract-complete 'title)
        (enter-demo!))))

  ; mark-fight-error! : any/c -> void?
  ;   Applies mark fight error to the supplied mutable state.
  (define (mark-fight-error! e)
    (unless fight-error
      (set! fight-error (exn-message e))
      (effects-reset! effects)
      (eprintf "IK+ campaign stopped: ~a\n" fight-error)
      (refresh-labels!)
      (request-frame!)))

  ; campaign-single-step! : any/c -> any/c
  ;   Applies campaign single step to the supplied mutable state.
  (define (campaign-single-step! codes)
    (and (not fight-error) campaign
         (with-handlers ([exn:fail? (lambda (e) (mark-fight-error! e) #f)])
           (define result
             (campaign-step! campaign codes
                             #:scenery-step! scenery-service-step!
                             #:trace (and (or trace-state audio-trace-state)
                                          trace-campaign-event!)
                             #:bonus-trace (and audio-trace-state trace-bonus-sound!)))
           (define transition (campaign-service-transition result))
           (cond
             [(campaign-match-over? transition)
              (when (= (campaign-match-over-generation transition) (campaign-generation campaign))
                (enter-highscores! 'solo #:origin 'campaign #:handoff transition))]
             [(or (eq? transition 'title) (fight-demo-finished? transition)) (enter-title!)]
             [(eq? transition 'enter-bonus)
              (effects-reset! effects)
              (if (eq? (campaign-bonus-kind campaign) 'bomb)
                  (begin (set! bomb-current (campaign-bonus-session campaign))
                         (finish-scene-change! 'bomb #:automatic? #t))
                  (begin (install-bonus-session! (campaign-bonus-session campaign))
                         (finish-scene-change! 'bonus #:automatic? #t)))]
             [(eq? transition 'next-turn)
              (if (bomb-scene?)
                  (set! bomb-current (campaign-bonus-session campaign))
                  (install-bonus-session! (campaign-bonus-session campaign)))
              (consume-scene-input! 'participant)
              (reset-clock!)
              (refresh-labels!)]
             [(eq? transition 'resume-fight)
              (effects-reset! effects)
              (install-bonus-session! #f)
              (set! bomb-current #f)
              (when bomb-renderer (bomb-renderer-close! bomb-renderer))
              (finish-scene-change! 'fight #:automatic? #t)])
           (campaign-service-intent result))))

  ; demo-single-step! : -> any/c
  ;   Applies demo single step to the component-owned state.
  (define (demo-single-step!)
    (with-handlers ([exn:fail? (lambda (e) (fail-attract! 'demo e) #f)])
      (when fight-error (error 'demo "~a" fight-error))
      (define-values (intent transition)
        (attract-fight-step! attract fight
                             #:scenery-step! scenery-service-step!
                             #:trace (and (or trace-state audio-trace-state) trace-fight-event!)))
      (cond [(eq? transition 'begin-score-browser)
             (record-attract! 'attract-complete 'demo)
             (enter-highscores! #:origin 'attract #:handoff (capture-attract-score attract fight))
             #f]
            [else intent])))

  ; game-single-step! : -> any/c
  ;   Applies game single step to the component-owned state.
  (define (game-single-step!)
    (cond
      [(highscore-scene?) (highscore-single-step!) #f]
      [(demo-scene?) (demo-single-step!)]
      [campaign
       (define codes
         (if match-sources
             (for/vector #:length 3 ([source (in-vector match-sources)])
               (controls-fight-code (player-input-controls input source)))
             (vector (controls-fight-code (player-input-controls input 'keyboard
                                                                 solo-pad)) #x0f #x0f)))
       (when trace-state
         (define slot (campaign-participant campaign))
         (trace-input! 'input-tick #f #:slot (or slot (and (not match-sources) 0))
                       #:code (vector-ref codes (or slot 0)) #:codes codes))
       (campaign-single-step! codes)]
      [else
       (define c (player-input-controls input 'keyboard solo-pad))
       (define code (if (practice-bonus?) (controls-shield-nibble c) (controls-fight-code c)))
       (trace-input! 'input-tick #f #:slot 0 #:code code #:codes (and trace-state (vector
                                                                                   code #x0f #x0f)))
       (cond [(practice-bomb?)
              (scenery-service-step!)
              (bomb-step! bomb-practice code #:trace (and audio-trace-state trace-bonus-sound!))]
             [(practice-bonus?) (bonus-single-step! code)]
             [else #f])]))

  ; service-single-step! : -> any/c
  ;   Advances one logical service tick and publishes the resulting scene state.
  (define (service-single-step!)
    (unless (capture-active?)
      (christmas-step! christmas #:weather? background-animations?))
    (if (title-scene?)
        (begin (title-single-step!) #f)
        (game-single-step!)))

  ; step-without-playback! : -> void?
  ;   Advances the current scene manually without scheduling normal audio playback.
  (define (step-without-playback!)
    (define intent (service-single-step!))
    (when (and intent audio-trace-state)
      (audio-trace-program! audio-trace-state (effects-engine-generation effects)
                            intent 'suppressed-output #f)))

  ; make-game-timer! : -> void?
  ;   Creates the GUI timer that drains elapsed 20 ms steps, then requests a frame.
  (define (make-game-timer!)
    (set! ticker
          (new timer% [notify-callback
                       (lambda ()
                         (define trace-start
                           (and trace-state (current-inexact-milliseconds)))
                         ;; Poll even if paused or the title/restart is waiting.
                         ;; Dispatch first: an action can reset the clock.
                         (service-controller!)
                         (define now (current-inexact-monotonic-milliseconds))
                         (sync-audio-pause!)
                         ;; Blink the pause label without stepping the models.
                         (define pause-tick (and fight-pause-start-ms (fight-pause-tick)))
                         (when (and pause-tick (not fight-error))
                           (define elapsed
                             (inexact->exact
                              (floor (/ (- now fight-pause-start-ms) step-ms))))
                           (define phase? (bitwise-bit-set? (+ pause-tick elapsed) 4))
                           (unless (eq? phase? fight-pause-phase?)
                             (set! fight-pause-phase? phase?)
                             (request-frame!)))
                         (when title-start-ms
                           (cond
                             [(not (and sounds? music?)) (set! title-start-ms #f)]
                             [(>= now title-start-ms)
                              (set! previous-ms (max previous-ms title-start-ms))
                              (set! title-start-ms #f)]))
                         (when (and restart-until-ms (>= now restart-until-ms))
                           (set! restart-until-ms #f)
                           (when (bonus-scene?) (reset-clock!))
                           (when restart-trace-pending?
                             (set! restart-trace-pending? #f)
                             (trace-restart!)))
                         (define callback-clock-revision clock-revision)
                         (define tick-gap (- now previous-ms))
                         (unless (or paused? failed? closed? score-closing? title-start-ms
                                     (and restart-until-ms (bonus-scene?)))
                           ;; Bound catch-up after a stalled UI thread.
                           (set! max-timer-gap-ms
                                 (max max-timer-gap-ms (max 0.0 tick-gap)))
                           (when (and trace-state (title-scene?) (> tick-gap 100.0))
                             (define wall-now (current-inexact-milliseconds))
                             (trace-title-span! 'title-time-dropped (- wall-now (-
                                                                                 tick-gap
                                                                                 100.0))
                                                wall-now))
                           (when (and trace-state (or campaign (demo-scene?)) (> tick-gap 100.0))
                             (define wall-now (current-inexact-milliseconds))
                             (trace-gui-span! trace-state (if (fight-scene?) 'fight-time-dropped
                                                              'bonus-time-dropped)
                                              (- wall-now (- tick-gap 100.0)) wall-now))
                           (set! remainder-ms (+ remainder-ms (min 100.0 (max 0.0 tick-gap))))
                           (let ([steps (min 5 (inexact->exact (floor (/ remainder-ms
                                                                         step-ms))))])
                             (set! remainder-ms (- remainder-ms (* steps step-ms)))
                             (when (positive? steps)
                               (define latest #f)
                               (define latest-due #f)
                               (define stepping-scene scene)
                               (define stepping-revision (and campaign (campaign-revision
                                                                        campaign)))
                               (define stepping-attract-generation
                                 (attract-session-generation attract))
                               (define stepping-effect-generation
                                 (effects-engine-generation effects))
                               (define stepping-fight-pause (and fight
                                                                 (fight-pause-active? fight)))
                               (define stepping-pause-revision (pause-control-revision
                                                                pause-control))
                               (define batch-remainder remainder-ms)
                               (define executed 0)
                               (define (same-turn?)
                                 (and (eq? scene stepping-scene)
                                      (eqv? stepping-revision (and campaign
                                                                   (campaign-revision campaign)))
                                      (= stepping-attract-generation
                                         (attract-session-generation attract))
                                      (eq? stepping-fight-pause (and fight
                                                                     (fight-pause-active? fight)))
                                      (= stepping-pause-revision (pause-control-revision
                                                                  pause-control))
                                      (= callback-clock-revision clock-revision)))
                               (for ([i (in-range steps)] #:break (not (same-turn?)))
                                 (set! executed (add1 executed))
                                 (define capturing? (capture-active?))
                                 (define intent (service-single-step!))
                                 ;; Drop older intents at a participant change,
                                 ;; but keep a shared bonus sound promoted on
                                 ;; the service that completed the previous turn.
                                 (unless (same-turn?) (set! latest #f))
                                 (when intent
                                   (define due (if (same-turn?)
                                                   (- now batch-remainder (* (- steps i
                                                                                1) step-ms))
                                                   now))
                                   (define suppress? (or capturing? (not sounds?)))
                                   (when audio-trace-state
                                     (audio-trace-program!
                                      audio-trace-state (effects-engine-generation effects) intent
                                      (if suppress? 'suppressed-output 'programmed) due))
                                   (unless suppress?
                                     (set! latest intent)
                                     (set! latest-due due))))
                               (when (and (> executed 1) (= callback-clock-revision
                                                            clock-revision))
                                 (set! extra-catch-up-ticks (+ extra-catch-up-ticks (sub1
                                                                                     executed)))
                                 (set! catch-up-bursts (add1 catch-up-bursts)))
                               (when (and sounds? (not (capture-active?)))
                                 (when (eq? (effects-engine-status effects) 'idle)
                                   (effects-start! effects))
                                 (when (and latest (eq? scene stepping-scene)
                                            (= stepping-effect-generation
                                               (effects-engine-generation effects))
                                            (not fight-error))
                                   (define audio-start (and trace-state
                                                            (current-inexact-milliseconds)))
                                   (effects-submit! effects latest latest-due)
                                   (when trace-state
                                     (trace-gui-span! trace-state 'audio-submit
                                                      audio-start
                                                      (current-inexact-milliseconds)))))
                               (request-frame!))))
                         (unless (or failed? closed?) (maybe-refresh-labels!))
                         (when (= callback-clock-revision clock-revision)
                           (set! previous-ms now))
                         (when trace-state
                           (trace-gui-span! trace-state 'timer-notify
                                            trace-start
                                            (current-inexact-milliseconds))))])))

  ; ticker-ref : -> any/c
  ;   Reads the current ticker from this component.
  (define (ticker-ref) ticker)

  ; ticker-set! : any/c -> void?
  ;   Replaces this component’s ticker with the supplied value.
  (define (ticker-set! value) (set! ticker value)))
