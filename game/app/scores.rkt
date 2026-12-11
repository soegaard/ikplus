#lang racket

;;; Application / High-Score Scene and Persistence Bridge

;; Connects the Top 50/initials model to asynchronous disk storage and scene navigation.
;; make-score-controller returns operations over the latest table, score session, controlling input
;; source and pending campaign or attract handoff.
;;
;; Store replies return through the GUI eventspace. Request serials reject stale replies; attract
;; generations separately reject an obsolete automatic browser handoff. The origin distinguishes
;; manual browsing, solo qualification and attract playback. A completed attempt is merged locally for
;; prompt display and queued for persistence; a later store merge can report that concurrent scores
;; displaced it from the Top 50.
;;
;; ensure-score-store! loads assets and starts storage. enter-highscores! prepares the correct session
;; once a table is available. highscore-single-step! routes its selected controls and handles model
;; results. finalize-highscore! submits once, and leave-highscores! retires presentation state.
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

(provide make-score-controller
         (struct-out score-controller))

(struct score-controller
        (ensure-score-store! enter-highscores!
                             finalize-highscore!
                             highscore-single-step!
                             leave-highscores!
                             score-assets-ref
                             score-closing?-ref
                             score-closing?-set!
                             score-displaced?-ref
                             score-error-ref
                             score-handoff-set!
                             score-origin-ref
                             score-serial-ref
                             score-session-ref
                             score-source-ref
                             score-store-ref)
  #:transparent)
;; ensure-score-store! : (-> (or/c #f async-channel?))
;;   Loads score assets and starts the persistent-table worker once, routing its replies back to the
;;   GUI eventspace.
;; enter-highscores! : (->* () ((or/c symbol? exact-positive-integer?) #:origin (or/c 'manual
;;     'campaign 'attract) #:handoff (or/c #f campaign-match-over? attract-score?)) void?)
;;   Selects the score-screen input source and origin, prepares persistence and switches presentation
;;   after preserving any handoff.
;; finalize-highscore! : (-> void?)
;;   Submits the current entry once if the model has an unfinalized result.
;; highscore-single-step! : (-> void?)
;;   Routes the selected input to the score model, traces changes and handles submission or
;;   return-to-title results.
;; leave-highscores! : (-> void?)
;;   Finalizes any entry and releases score presentation state before another scene starts.
;; score-assets-ref : (-> (or/c #f highscore-bank?))
;;   Returns the decoded Top 50 font, border and presentation assets.
;; score-closing?-ref : (-> boolean?)
;;   Returns the flag holding window shutdown until the high-score store has finished saving.
;; score-closing?-set! : (-> boolean? void?)
;;   Replaces the flag holding window shutdown until the high-score store has finished saving.
;; score-displaced?-ref : (-> boolean?)
;;   Returns the flag indicating that a submitted entry fell outside the Top 50 during the store
;;   update.
;; score-error-ref : (-> (or/c #f string?))
;;   Returns the latest high-score loading, saving or presentation error.
;; score-handoff-set! : (-> (or/c #f campaign-match-over? attract-score?) void?)
;;   Replaces the campaign or attract-demo result waiting for the high-score screen to initialize.
;; score-origin-ref : (-> (or/c 'manual 'campaign 'attract))
;;   Returns the reason for showing the Top 50: manual browsing, campaign completion or attract mode.
;; score-serial-ref : (-> exact-nonnegative-integer?)
;;   Returns the latest high-score store request serial used to reject stale replies.
;; score-session-ref : (-> (or/c #f highscore-session?))
;;   Returns the Top 50 browsing and joystick initials-entry state.
;; score-source-ref : (-> (or/c #f 'solo 'pad 'keyboard))
;;   Returns the input source allowed to control high-score browsing or initials entry.
;; score-store-ref : (-> (or/c #f async-channel?))
;;   Returns the asynchronous service that loads and persists the Top 50 table.

; make-score-controller : #:fight-seed (integer-in 0 #xffffffff) #:score-file path-string?
;     #:start-score-store (-> path-string? (vectorof score-row?) (-> highscore-update? any/c)
;     async-channel?) #:attract-ref (-> attract-session?) #:cancel-attract! (-> (or/c symbol?
;     exact-positive-integer?) void?) #:close-title-presentation! (-> void?) #:close-window-now! (->
;     void?) #:closed?-ref (-> boolean?) #:discard-campaign! (-> void?) #:effects-ref (->
;     effects-engine?) #:ensure-fight-art! (-> void?) #:enter-title! (->* () (#:automatic? boolean?
;     #:setup (or/c #f player-setup?) #:reason (or/c symbol? exact-positive-integer?) #:fresh?
;     boolean?) void?) #:eventspace-ref (-> eventspace?) #:fail-attract! (-> symbol? (or/c exn?
;     string? #f) void?) #:fight-bank-ref (-> (or/c #f fight-bank?)) #:fight-renderer-ref (-> (or/c #f
;     fight-renderer?)) #:fight-speed-choice-ref (-> (integer-in 0 4)) #:finish-scene-change! (->*
;     ((or/c 'title 'fight 'bonus 'bomb 'highscores)) (#:automatic? boolean?) void?)
;     #:highscore-scene? (-> boolean?) #:input-ref (-> player-input?) #:pad-ref (-> (or/c #f
;     controller?)) #:pad-sample (-> (or/c #f symbol? exact-positive-integer?) (or/c #f
;     controller-sample?)) #:record-attract! (->* (symbol?) (any/c) void?) #:refresh-labels! (->
;     void?) #:request-frame! (-> void?) #:reset-clock! (-> void?) #:reset-pause-hud! (-> void?)
;     #:reset-scenery! (-> void?) #:scene-open? (-> boolean?) #:scenery-service-step! (->* () ((or/c
;     #f service-context?)) void?) #:select-solo-pad! (-> controller-sample? void?) #:solo-pad-ref (->
;     (or/c #f exact-positive-integer?)) #:trace-highscore! (->* (symbol? any/c) ((or/c #f string?))
;     void?) #:trace-state-ref (-> (or/c #f tracer?)) -> score-controller?
;   Creates score-session and persistence coordination; storage starts on first request.
(define (make-score-controller #:fight-seed fight-seed
                               #:score-file score-file
                               #:start-score-store start-score-store
                               #:attract-ref attract-ref
                               #:cancel-attract! cancel-attract!
                               #:close-title-presentation! close-title-presentation!
                               #:close-window-now! close-window-now!
                               #:closed?-ref closed?-ref
                               #:discard-campaign! discard-campaign!
                               #:effects-ref effects-ref
                               #:ensure-fight-art! ensure-fight-art!
                               #:enter-title! enter-title!
                               #:eventspace-ref eventspace-ref
                               #:fail-attract! fail-attract!
                               #:fight-bank-ref fight-bank-ref
                               #:fight-renderer-ref fight-renderer-ref
                               #:fight-speed-choice-ref fight-speed-choice-ref
                               #:finish-scene-change! finish-scene-change!
                               #:highscore-scene? highscore-scene?
                               #:input-ref input-ref
                               #:pad-ref pad-ref
                               #:pad-sample pad-sample
                               #:record-attract! record-attract!
                               #:refresh-labels! refresh-labels!
                               #:request-frame! request-frame!
                               #:reset-clock! reset-clock!
                               #:reset-pause-hud! reset-pause-hud!
                               #:reset-scenery! reset-scenery!
                               #:scene-open? scene-open?
                               #:scenery-service-step! scenery-service-step!
                               #:select-solo-pad! select-solo-pad!
                               #:solo-pad-ref solo-pad-ref
                               #:trace-highscore! trace-highscore!
                               #:trace-state-ref trace-state-ref)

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
    (when (and (not (closed?-ref)) (>= (highscore-update-serial update) score-serial))
      (define error (highscore-update-error update))
      (when (and error (not (equal? error score-error)))
        (eprintf "IK+ Top 50: ~a\n" error))
      (set! score-error error)
      (set! score-table (highscore-update-table update))
      (trace-highscore! 'highscore-store
                        (or error (highscore-update-rank update))
                        (highscore-update-id update))
      (when (and (highscore-scene?) (scene-open?))
        (unless score-session
          (initialize-highscore-session!))
        (when score-session
          (define entry (highscore-session-entry score-session))
          (highscore-refresh-table! score-session score-table)
          (when (and entry
                     (eq? (initials-entry-outcome entry) 'qualified)
                     (equal? (initials-entry-id entry) (highscore-update-id update)))
            (set! score-displaced? (not (or error (highscore-update-rank update))))))
        (refresh-labels!)
        (request-frame!)))
    (when (highscore-update-closing? update)
      (close-window-now!)))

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
              (start-score-store score-file
                                 (make-default-highscore-table score-assets)
                                 (lambda (update)
                                   (parameterize ([current-eventspace (eventspace-ref)])
                                     (queue-callback (lambda () (receive-score-update! update))
                                                     #f)))))))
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
              [(attract)
               (and score-handoff (make-attract-browser (attract-ref) score-handoff score-table))]
              [(campaign)
               (make-highscore-entry score-table
                                     (campaign-match-over-presentation score-handoff)
                                     (make-score-id)
                                     (campaign-match-over-slot score-handoff)
                                     (campaign-match-over-total score-handoff))]
              [else
               (make-highscore-browser score-table
                                       (make-fight-session (fight-bank-ref)
                                                           #:humans '(0 0 0)
                                                           #:speed (fight-speed-choice-ref)
                                                           #:seed fight-seed
                                                           #:effects? #f))]))
          (cond
            [next
             (set! score-session next)
             (set! score-handoff #f)
             (reset-clock!)
             (reset-pause-hud!)
             (define entry (highscore-session-entry next))
             (when entry
               (trace-highscore! 'highscore-qualification
                                 (list (initials-entry-outcome entry) (initials-entry-score entry))))
             #t]
            [else #f]))))

  ; enter-highscores! : [(or/c symbol? exact-positive-integer?)] [#:origin (or/c 'manual 'campaign
  ;     'attract)] [#:handoff (or/c #f campaign-match-over? attract-score?)] -> void?
  ;   Selects the score-screen input source and origin, prepares persistence and switches presentation
  ;   after preserving any handoff.
  (define (enter-highscores! [source 'keyboard] #:origin [origin 'manual] #:handoff [handoff #f])
    (when (scene-open?)
      (unless (eq? origin 'attract)
        (cancel-attract! 'manual-scores))
      (close-title-presentation!)
      (set! score-origin origin)
      (set! score-source
            (cond
              [(eq? origin 'attract) #f]
              [(pad-sample source)
               =>
               (lambda (sample)
                 (select-solo-pad! sample)
                 'pad)]
              [else source]))
      (set! score-session #f)
      (set! score-handoff handoff)
      (set! score-displaced? #f)
      (discard-campaign!)
      (effects-reset! (effects-ref))
      (when (eq? origin 'manual)
        (reset-scenery!))
      (cond
        [(ensure-score-store!)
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
    (when attempt
      (submit-highscore! attempt)))

  ; leave-highscores! : -> void?
  ;   Finalizes any entry and releases score presentation state before another scene starts.
  (define (leave-highscores!)
    (when (highscore-scene?)
      (finalize-highscore!)
      (trace-highscore! 'highscore-exit (and score-session (highscore-session-phase score-session)))
      (set! score-session #f)
      (when (fight-renderer-ref)
        (fight-renderer-close! (fight-renderer-ref))))
    (set! score-handoff #f)
    (set! score-origin 'manual))

  ; browse-direction : controls? -> (or/c #f 'up 'down)
  ;   Converts normalized Up/Down controls to a table-scroll direction, or #f when neutral.
  (define (browse-direction controls)
    (cond
      [(controls-up? controls) 'up]
      [(controls-down? controls) 'down]
      [else #f]))

  ; attract-browse-direction : -> (or/c #f 'up 'down)
  ;   Allows a focused keyboard or any sampled controller to scroll the idle score browser.
  (define (attract-browse-direction)
    (and (player-input-focused? (input-ref))
         (or (browse-direction (player-input-controls (input-ref) 'keyboard))
             (for/or ([sample (in-list (controller-samples (pad-ref)))])
               (browse-direction (player-input-controls (input-ref)
                                                        (controller-sample-id sample)))))))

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
        (cond
          [(eq? score-origin 'attract)
           (attract-browser-step! (attract-ref)
                                  score-session
                                  (attract-browse-direction)
                                  #:scenery-step! scenery-service-step!)]
          [else
           (define controls
             (case score-source
               [(keyboard) (player-input-controls (input-ref) 'keyboard)]
               [(pad) (player-input-controls (input-ref) (solo-pad-ref))]
               [else (player-input-controls (input-ref) 'keyboard (solo-pad-ref))]))
           (highscore-step! score-session
                            (controls-fight-code controls)
                            #:scroll (browse-direction controls)
                            #:scenery-step! scenery-service-step!
                            #:armed? (and (player-input-focused? (input-ref))
                                          (or (not (eq? score-source 'pad))
                                              (player-input-pad-ready? (input-ref)
                                                                       (solo-pad-ref)))))]))
      (when (and (trace-state-ref) (not (eq? old-phase (highscore-session-phase score-session))))
        (trace-highscore! 'highscore-phase (highscore-session-phase score-session)))
      (when (and (trace-state-ref) entry (not (eq? accepted (initials-entry-accepted entry))))
        (trace-highscore! 'highscore-initials (bytes->list (initials-entry-accepted entry))))
      (when (and (trace-state-ref)
                 (highscore-browsing? score-session)
                 (not (= old-row (highscore-session-displayed-row score-session))))
        (trace-highscore! 'highscore-row (highscore-session-displayed-row score-session)))
      (cond
        [(eq? outcome 'begin-title)
         (record-attract! 'attract-complete 'scores)
         (enter-title! #:automatic? #t)]
        [(eq? outcome 'title) (enter-title!)]
        [(score-attempt? outcome) (submit-highscore! outcome)])))

  ; score-assets-ref : -> (or/c #f highscore-bank?)
  ;   Returns the decoded Top 50 font, border and presentation assets.
  (define (score-assets-ref)
    score-assets)

  ; score-store-ref : -> (or/c #f async-channel?)
  ;   Returns the asynchronous service that loads and persists the Top 50 table.
  (define (score-store-ref)
    score-store)

  ; score-session-ref : -> (or/c #f highscore-session?)
  ;   Returns the Top 50 browsing and joystick initials-entry state.
  (define (score-session-ref)
    score-session)

  ; score-handoff-set! : (or/c #f campaign-match-over? attract-score?) -> void?
  ;   Replaces the campaign or attract-demo result waiting for the high-score screen to initialize.
  (define (score-handoff-set! value)
    (set! score-handoff value))

  ; score-origin-ref : -> (or/c 'manual 'campaign 'attract)
  ;   Returns the reason for showing the Top 50: manual browsing, campaign completion or attract mode.
  (define (score-origin-ref)
    score-origin)

  ; score-source-ref : -> (or/c #f 'solo 'pad 'keyboard)
  ;   Returns the input source allowed to control high-score browsing or initials entry.
  (define (score-source-ref)
    score-source)

  ; score-serial-ref : -> exact-nonnegative-integer?
  ;   Returns the latest high-score store request serial used to reject stale replies.
  (define (score-serial-ref)
    score-serial)

  ; score-error-ref : -> (or/c #f string?)
  ;   Returns the latest high-score loading, saving or presentation error.
  (define (score-error-ref)
    score-error)

  ; score-displaced?-ref : -> boolean?
  ;   Returns the flag indicating that a submitted entry fell outside the Top 50 during the store
  ;   update.
  (define (score-displaced?-ref)
    score-displaced?)

  ; score-closing?-ref : -> boolean?
  ;   Returns the flag holding window shutdown until the high-score store has finished saving.
  (define (score-closing?-ref)
    score-closing?)

  ; score-closing?-set! : boolean? -> void?
  ;   Replaces the flag holding window shutdown until the high-score store has finished saving.
  (define (score-closing?-set! value)
    (set! score-closing? value))
  (score-controller ensure-score-store!
                    enter-highscores!
                    finalize-highscore!
                    highscore-single-step!
                    leave-highscores!
                    score-assets-ref
                    score-closing?-ref
                    score-closing?-set!
                    score-displaced?-ref
                    score-error-ref
                    score-handoff-set!
                    score-origin-ref
                    score-serial-ref
                    score-session-ref
                    score-source-ref
                    score-store-ref))
