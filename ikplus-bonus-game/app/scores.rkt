#lang racket

;;; Application / High-Score Scene and Persistence Bridge

;; Connects the Top 50/initials model to asynchronous disk storage and scene navigation. The exported
;; scores@ unit supplies scores^, owning the latest table, score session, controlling input source
;; and pending campaign or attract handoff.
;;
;; Store replies return through the GUI eventspace. Request serials reject stale replies; attract
;; generations separately reject an obsolete automatic browser handoff. The origin distinguishes
;; manual browsing, solo qualification and attract playback. A completed attempt is merged locally
;; for prompt display and queued for persistence; a later store merge can report that concurrent
;; scores displaced it from the Top 50.
;;
;; ensure-score-store! loads assets and starts storage. enter-highscores! prepares the correct
;; session once a table is available. highscore-single-step! routes its selected controls and handles
;; model results. finalize-highscore! submits once, and leave-highscores! retires presentation state.
;; Closing can wait for the final store reply before lifecycle releases the window.

(require racket/gui/base
         "../attract/scenes.rkt"
         "../input/actions.rkt"
         "../input/controller.rkt"
         "../input/players.rkt"
         (only-in "../input/state.rkt" controls-up? controls-down?)
         "../fight/render.rkt"
         "../fight/session.rkt"
         "../campaign/session.rkt"
         "../highscore/bank.rkt"
         "../highscore/session.rkt"
         "../highscore/store.rkt"
         "../highscore/table.rkt"
         "../audio/effects-engine.rkt")
(require racket/unit
         "interfaces.rkt"
         "state-link.rkt")

(provide scores@)

; scores@ : unit?
;   Connects the Top-50 presentation and initials entry to the asynchronous persistent store.
(define-unit scores@
  (import configuration^ audio^ clock^ diagnostics^ input^ lifecycle^ pause^ presenter^
          scenery^ scenes^ trace^)
  (export scores^)

  ; attract : syntax
  ;   Shared access to the idle-demo session controlling the title, computer fight and Top 50 cycle.
  (define-state-link attract attract-ref attract-set!)

  ; campaign : syntax
  ;   Shared access to the match progression state coordinating fights and bonus turns.
  (define-state-link campaign campaign-ref campaign-set!)

  ; closed? : syntax
  ;   Shared access to the flag preventing callbacks from using resources after window shutdown.
  (define-state-link closed? closed?-ref closed?-set!)

  ; effects : syntax
  ;   Shared access to the audio engine that sends music and sound-effect commands to its worker.
  (define-state-link effects effects-ref effects-set!)

  ; eventspace : syntax
  ;   Shared access to the GUI eventspace to which asynchronous audio reports are delivered.
  (define-state-link eventspace eventspace-ref eventspace-set!)

  ; fight-bank : syntax
  ;   Shared access to the decoded original fighter animation and control tables.
  (define-state-link fight-bank fight-bank-ref fight-bank-set!)

  ; fight-renderer : syntax
  ;   Shared access to the cached fighter drawing resources shared by fights and score presentations.
  (define-state-link fight-renderer fight-renderer-ref fight-renderer-set!)

  ; fight-speed-choice : syntax
  ;   Shared access to the selected fight speed used when preparing a new fight.
  (define-state-link fight-speed-choice fight-speed-choice-ref fight-speed-choice-set!)

  ; input : syntax
  ;   Shared access to the held keyboard controls and input-edge state for the local player.
  (define-state-link input input-ref input-set!)

  ; pad : syntax
  ;   Shared access to the controller manager responsible for polling SDL devices and tracking
  ;   connections.
  (define-state-link pad pad-ref pad-set!)

  ; solo-pad : syntax
  ;   Shared access to the SDL instance ID of the controller selected for solo play, or #f.
  (define-state-link solo-pad solo-pad-ref solo-pad-set!)

  ; title : syntax
  ;   Shared access to the title animation model, or #f when its presentation is not active.
  (define-state-link title title-ref title-set!)

  ; trace-state : syntax
  ;   Shared access to the active GUI event-timing recorder.
  (define-state-link trace-state trace-state-ref trace-state-set!)

  ; score-assets : (or/c #f highscore-bank?)
  ;   The decoded Top 50 font, border and presentation assets.
  (define score-assets #f)

  ; score-store : (or/c #f async-channel?)
  ;   The asynchronous service that loads and persists the Top 50 table.
  (define score-store #f)

  ; score-table : (or/c #f (vectorof score-row?))
  ;   Most recent table loaded or merged by the storage service, or #f before its first reply.
  (define score-table #f)

  ; score-session : (or/c #f highscore-session?)
  ;   The Top 50 browsing and joystick initials-entry state.
  (define score-session #f)

  ; score-handoff : (or/c #f campaign-match-over? attract-score?)
  ;   The campaign or attract-demo result waiting for the high-score screen to initialize.
  (define score-handoff #f)

  ; score-origin : (or/c 'manual 'campaign 'attract)
  ;   The reason for showing the Top 50: manual browsing, campaign completion or attract mode.
  (define score-origin 'manual)

  ; score-source : (or/c #f 'solo 'pad 'keyboard)
  ;   The input source allowed to control high-score browsing or initials entry.
  (define score-source 'solo)

  ; score-serial : exact-nonnegative-integer?
  ;   The latest high-score store request serial used to reject stale replies.
  (define score-serial 0)

  ; score-error : (or/c #f string?)
  ;   The latest high-score loading, saving or presentation error.
  (define score-error #f)

  ; score-displaced? : boolean?
  ;   The flag indicating that a submitted entry fell outside the Top 50 during the store update.
  (define score-displaced? #f)

  ; score-closing? : boolean?
  ;   The flag holding window shutdown until the high-score store has finished saving.
  (define score-closing? #f)

  ; receive-score-update! : highscore-update? -> void?
  ;   Accepts nonstale store replies, updates browsing/errors and completes a pending window close on
  ;   the final reply.
  (define (receive-score-update! update)
    (when (and (not closed?) (>= (highscore-update-serial update) score-serial))
      (define error (highscore-update-error update))
      (when (and error (not (equal? error score-error))) (eprintf "IK+ Top 50: ~a\n" error))
      (set! score-error error)
      (set! score-table (highscore-update-table update))
      (trace-highscore! 'highscore-store (or error (highscore-update-rank update))
                        (highscore-update-id update))
      (when (and (highscore-scene?) (scene-open?))
        (unless score-session (initialize-highscore-session!))
        (when score-session
          (define entry (highscore-session-entry score-session))
          (highscore-refresh-table! score-session score-table)
          (when (and entry (eq? (initials-entry-outcome entry) 'qualified)
                     (equal? (initials-entry-id entry) (highscore-update-id update)))
            (set! score-displaced? (not (or error (highscore-update-rank update))))))
        (refresh-labels!)
        (request-frame!)))
    (when (highscore-update-closing? update) (close-window-now!)))

  ; ensure-score-store! : -> (or/c #f async-channel?)
  ;   Loads score assets and starts the persistent-table worker once, routing its replies back to the
  ;   GUI eventspace.
  (define (ensure-score-store!)
    (unless score-store
      (with-handlers ([exn:fail? (lambda (e)
                                   (set! score-error (exn-message e))
                                   (eprintf "IK+ Top 50: ~a\n" score-error))])
        (set! score-assets (load-highscore-bank))
        (set! score-store
              (start-score-store score-file (make-default-highscore-table score-assets)
                                 (lambda (update)
                                   (parameterize ([current-eventspace eventspace])
                                     (queue-callback
                                      (lambda () (receive-score-update! update)) #f)))))))
    score-store)

  ; initialize-highscore-session! : -> boolean?
  ;   Builds a manual browser, campaign initials entry or generation-checked attract browser once the
  ;   table is available.
  (define (initialize-highscore-session!)
    (or (not score-table)
        (with-handlers ([exn:fail? (lambda (e)
                                     (if (eq? score-origin 'attract)
                                         (fail-attract! 'scores e)
                                         (begin
                                           (set! score-error (exn-message e))
                                           (eprintf "IK+ Top 50: ~a\n" score-error)))
                                     #f)])
          (ensure-fight-art!)
          (define next
            (case score-origin
              [(attract) (and score-handoff (make-attract-browser attract score-handoff
                                                                  score-table))]
              [(campaign)
               (make-highscore-entry score-table (campaign-match-over-presentation score-handoff)
                                     (make-score-id) (campaign-match-over-slot score-handoff)
                                     (campaign-match-over-total score-handoff))]
              [else
               (make-highscore-browser score-table
                                       (make-fight-session fight-bank #:humans '(0 0 0)
                                                           #:speed fight-speed-choice
                                                           #:seed fight-seed #:effects? #f))]))
          (cond [next
                 (set! score-session next)
                 (set! score-handoff #f)
                 (reset-clock!)
                 (reset-pause-hud!)
                 (define entry (highscore-session-entry next))
                 (when entry
                   (trace-highscore! 'highscore-qualification
                                     (list (initials-entry-outcome entry)
                                           (initials-entry-score entry))))
                 #t]
                [else #f]))))

  ; enter-highscores! : [(or/c symbol? exact-positive-integer?)] [#:origin (or/c 'manual 'campaign
  ;     'attract)] [#:handoff (or/c #f campaign-match-over? attract-score?)] -> void?
  ;   Selects the score-screen input source and origin, prepares persistence and switches presentation
  ;   after preserving any handoff.
  (define (enter-highscores! [source 'keyboard] #:origin [origin 'manual] #:handoff [handoff #f])
    (when (scene-open?)
      (unless (eq? origin 'attract) (cancel-attract! 'manual-scores))
      (close-title-presentation!)
      (set! score-origin origin)
      (set! score-source
            (cond [(eq? origin 'attract) #f]
                  [(pad-sample source)
                   => (lambda (sample) (select-solo-pad! sample) 'pad)]
                  [else source]))
      (set! score-session #f)
      (set! score-handoff handoff)
      (set! score-displaced? #f)
      (discard-campaign!)
      (effects-reset! effects)
      (when (eq? origin 'manual) (reset-scenery!))
      (cond [(ensure-score-store!)
             (when (and score-error (not (eq? origin 'attract)))
               (highscore-store-retry! score-store score-serial))
             (when (or (initialize-highscore-session!) (not (eq? origin 'attract)))
               (finish-scene-change! 'highscores #:automatic? (not (eq? origin 'manual))))]
            [(eq? origin 'attract) (fail-attract! 'scores score-error)]
            [else (finish-scene-change! 'highscores)])))

  ; submit-highscore! : score-attempt? -> void?
  ;   Merges an attempt into the local table and queues persistence under a new request serial.
  (define (submit-highscore! attempt)
    (set! score-serial (add1 score-serial))
    (set! score-table (apply-highscore-attempt score-table attempt))
    (highscore-refresh-table! score-session score-table)
    (trace-highscore! 'highscore-submit (score-attempt-score attempt))
    (highscore-store-submit! score-store score-serial attempt)
    (reset-clock!))

  ; finalize-highscore! : -> void?
  ;   Submits the current entry once if the model has an unfinalized result.
  (define (finalize-highscore!)
    (define attempt (highscore-finalize! score-session))
    (when attempt (submit-highscore! attempt)))

  ; leave-highscores! : -> void?
  ;   Finalizes any entry and releases score presentation state before another scene starts.
  (define (leave-highscores!)
    (when (highscore-scene?)
      (finalize-highscore!)
      (trace-highscore! 'highscore-exit (and score-session (highscore-session-phase
                                                            score-session)))
      (set! score-session #f)
      (when fight-renderer (fight-renderer-close! fight-renderer)))
    (set! score-handoff #f)
    (set! score-origin 'manual))

  ; browse-direction : controls? -> (or/c #f 'up 'down)
  ;   Converts normalized Up/Down controls to a table-scroll direction, or #f when neutral.
  (define (browse-direction controls)
    (cond [(controls-up? controls) 'up] [(controls-down? controls) 'down] [else #f]))

  ; attract-browse-direction : -> (or/c #f 'up 'down)
  ;   Allows a focused keyboard or any sampled controller to scroll the idle score browser.
  (define (attract-browse-direction)
    (and (player-input-focused? input)
         (or (browse-direction (player-input-controls input 'keyboard))
             (for/or ([sample (in-list (controller-samples pad))])
               (browse-direction (player-input-controls input (controller-sample-id sample)))))))

  ; highscore-single-step! : -> void?
  ;   Routes the selected input to the score model, traces changes and handles submission or
  ;   return-to-title results.
  (define (highscore-single-step!)
    (when score-session
      (define old-phase (highscore-session-phase score-session))
      (define old-row (highscore-session-displayed-row score-session))
      (define entry (highscore-session-entry score-session))
      (define accepted (and entry (initials-entry-accepted entry)))
      (define outcome
        (cond [(eq? score-origin 'attract)
               (attract-browser-step! attract score-session (attract-browse-direction)
                                      #:scenery-step! scenery-service-step!)]
              [else
               (define controls
                 (case score-source
                   [(keyboard) (player-input-controls input 'keyboard)]
                   [(pad) (player-input-controls input solo-pad)]
                   [else (player-input-controls input 'keyboard solo-pad)]))
               (highscore-step! score-session (controls-fight-code controls) #:scroll
                                (browse-direction controls)
                                #:scenery-step! scenery-service-step!
                                #:armed? (and (player-input-focused? input)
                                              (or (not (eq? score-source 'pad))
                                                  (player-input-pad-ready? input solo-pad))))]))
      (when (and trace-state (not (eq? old-phase (highscore-session-phase score-session))))
        (trace-highscore! 'highscore-phase (highscore-session-phase score-session)))
      (when (and trace-state entry (not (eq? accepted (initials-entry-accepted entry))))
        (trace-highscore! 'highscore-initials (bytes->list (initials-entry-accepted entry))))
      (when (and trace-state (highscore-browsing? score-session)
                 (not (= old-row (highscore-session-displayed-row score-session))))
        (trace-highscore! 'highscore-row (highscore-session-displayed-row score-session)))
      (cond [(eq? outcome 'begin-title)
             (record-attract! 'attract-complete 'scores)
             (enter-title! #:automatic? #t)]
            [(eq? outcome 'title) (enter-title!)]
            [(score-attempt? outcome) (submit-highscore! outcome)])))

  ; score-assets-ref : -> (or/c #f highscore-bank?)
  ;   Returns the decoded Top 50 font, border and presentation assets.
  (define (score-assets-ref) score-assets)

  ; score-assets-set! : (or/c #f highscore-bank?) -> void?
  ;   Replaces the decoded Top 50 font, border and presentation assets.
  (define (score-assets-set! value) (set! score-assets value))

  ; score-store-ref : -> (or/c #f async-channel?)
  ;   Returns the asynchronous service that loads and persists the Top 50 table.
  (define (score-store-ref) score-store)

  ; score-store-set! : (or/c #f async-channel?) -> void?
  ;   Replaces the asynchronous service that loads and persists the Top 50 table.
  (define (score-store-set! value) (set! score-store value))

  ; score-session-ref : -> (or/c #f highscore-session?)
  ;   Returns the Top 50 browsing and joystick initials-entry state.
  (define (score-session-ref) score-session)

  ; score-session-set! : (or/c #f highscore-session?) -> void?
  ;   Replaces the Top 50 browsing and joystick initials-entry state.
  (define (score-session-set! value) (set! score-session value))

  ; score-handoff-ref : -> (or/c #f campaign-match-over? attract-score?)
  ;   Returns the campaign or attract-demo result waiting for the high-score screen to initialize.
  (define (score-handoff-ref) score-handoff)

  ; score-handoff-set! : (or/c #f campaign-match-over? attract-score?) -> void?
  ;   Replaces the campaign or attract-demo result waiting for the high-score screen to initialize.
  (define (score-handoff-set! value) (set! score-handoff value))

  ; score-origin-ref : -> (or/c 'manual 'campaign 'attract)
  ;   Returns the reason for showing the Top 50: manual browsing, campaign completion or attract mode.
  (define (score-origin-ref) score-origin)

  ; score-origin-set! : (or/c 'manual 'campaign 'attract) -> void?
  ;   Replaces the reason for showing the Top 50: manual browsing, campaign completion or attract
  ;   mode.
  (define (score-origin-set! value) (set! score-origin value))

  ; score-source-ref : -> (or/c #f 'solo 'pad 'keyboard)
  ;   Returns the input source allowed to control high-score browsing or initials entry.
  (define (score-source-ref) score-source)

  ; score-source-set! : (or/c #f 'solo 'pad 'keyboard) -> void?
  ;   Replaces the input source allowed to control high-score browsing or initials entry.
  (define (score-source-set! value) (set! score-source value))

  ; score-serial-ref : -> exact-nonnegative-integer?
  ;   Returns the latest high-score store request serial used to reject stale replies.
  (define (score-serial-ref) score-serial)

  ; score-serial-set! : exact-nonnegative-integer? -> void?
  ;   Replaces the latest high-score store request serial used to reject stale replies.
  (define (score-serial-set! value) (set! score-serial value))

  ; score-error-ref : -> (or/c #f string?)
  ;   Returns the latest high-score loading, saving or presentation error.
  (define (score-error-ref) score-error)

  ; score-error-set! : (or/c #f string?) -> void?
  ;   Replaces the latest high-score loading, saving or presentation error.
  (define (score-error-set! value) (set! score-error value))

  ; score-displaced?-ref : -> boolean?
  ;   Returns the flag indicating that a submitted entry fell outside the Top 50 during the store
  ;   update.
  (define (score-displaced?-ref) score-displaced?)

  ; score-displaced?-set! : boolean? -> void?
  ;   Replaces the flag indicating that a submitted entry fell outside the Top 50 during the store
  ;   update.
  (define (score-displaced?-set! value) (set! score-displaced? value))

  ; score-closing?-ref : -> boolean?
  ;   Returns the flag holding window shutdown until the high-score store has finished saving.
  (define (score-closing?-ref) score-closing?)

  ; score-closing?-set! : boolean? -> void?
  ;   Replaces the flag holding window shutdown until the high-score store has finished saving.
  (define (score-closing?-set! value) (set! score-closing? value)))
