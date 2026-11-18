#lang racket

;;; App / Scores
;; Coordinates the asynchronous score store with scene entry, submission and shutdown.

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
;   Owns scores state and callbacks for one application instance.
(define-unit scores@
  (import configuration^ audio^ clock^ diagnostics^ input^ lifecycle^ pause^ presenter^
          scenery^ scenes^ trace^)
  (export scores^)

  ; attract : syntax
  ;   Reads and writes attract through its owning component; introduces no copied state.
  (define-state-link attract attract-ref attract-set!)

  ; campaign : syntax
  ;   Reads and writes campaign through its owning component; introduces no copied state.
  (define-state-link campaign campaign-ref campaign-set!)

  ; closed? : syntax
  ;   Reads and writes closed through its owning component; introduces no copied state.
  (define-state-link closed? closed?-ref closed?-set!)

  ; effects : syntax
  ;   Reads and writes effects through its owning component; introduces no copied state.
  (define-state-link effects effects-ref effects-set!)

  ; eventspace : syntax
  ;   Reads and writes eventspace through its owning component; introduces no copied state.
  (define-state-link eventspace eventspace-ref eventspace-set!)

  ; fight-bank : syntax
  ;   Reads and writes fight bank through its owning component; introduces no copied state.
  (define-state-link fight-bank fight-bank-ref fight-bank-set!)

  ; fight-renderer : syntax
  ;   Reads and writes fight renderer through its owning component; introduces no copied state.
  (define-state-link fight-renderer fight-renderer-ref fight-renderer-set!)

  ; fight-speed-choice : syntax
  ;   Reads and writes fight speed choice through its owning component; introduces no copied state.
  (define-state-link fight-speed-choice fight-speed-choice-ref fight-speed-choice-set!)

  ; input : syntax
  ;   Reads and writes input through its owning component; introduces no copied state.
  (define-state-link input input-ref input-set!)

  ; pad : syntax
  ;   Reads and writes pad through its owning component; introduces no copied state.
  (define-state-link pad pad-ref pad-set!)

  ; solo-pad : syntax
  ;   Reads and writes solo pad through its owning component; introduces no copied state.
  (define-state-link solo-pad solo-pad-ref solo-pad-set!)

  ; title : syntax
  ;   Reads and writes title through its owning component; introduces no copied state.
  (define-state-link title title-ref title-set!)

  ; trace-state : syntax
  ;   Reads and writes trace state through its owning component; introduces no copied state.
  (define-state-link trace-state trace-state-ref trace-state-set!)

  ; score-assets : any/c
  ;   Initializes score assets before this component begins servicing events.
  (define score-assets #f)

  ; score-store : any/c
  ;   Initializes score store before this component begins servicing events.
  (define score-store #f)

  ; score-table : any/c
  ;   Initializes score table before this component begins servicing events.
  (define score-table #f)

  ; score-session : any/c
  ;   Initializes score session before this component begins servicing events.
  (define score-session #f)

  ; score-handoff : any/c
  ;   Initializes score handoff before this component begins servicing events.
  (define score-handoff #f)

  ; score-origin : any/c
  ;   Holds score origin for the operations in this module.
  (define score-origin 'manual)

  ; score-source : any/c
  ;   Holds score source for the operations in this module.
  (define score-source 'solo)

  ; score-serial : any/c
  ;   Defines score serial in the representation used by this module.
  (define score-serial 0)

  ; score-error : any/c
  ;   Initializes score error before this component begins servicing events.
  (define score-error #f)

  ; score-displaced? : any/c
  ;   Initializes score displaced before this component begins servicing events.
  (define score-displaced? #f)

  ; score-closing? : any/c
  ;   Initializes score closing before this component begins servicing events.
  (define score-closing? #f)

  ; receive-score-update! : any/c -> void?
  ;   Applies receive score update to the supplied mutable state.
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

  ; ensure-score-store! : -> any/c
  ;   Ensures score store in the component-owned state.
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

  ; initialize-highscore-session! : -> any/c
  ;   Applies initialize highscore session to the component-owned state.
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

  ; enter-highscores! : [symbol?] [#:origin symbol?] [#:handoff any/c] -> void?
  ;   Enters highscores in the supplied mutable state.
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

  ; submit-highscore! : any/c -> any/c
  ;   Applies submit highscore to the supplied mutable state.
  (define (submit-highscore! attempt)
    (set! score-serial (add1 score-serial))
    (set! score-table (apply-highscore-attempt score-table attempt))
    (highscore-refresh-table! score-session score-table)
    (trace-highscore! 'highscore-submit (score-attempt-score attempt))
    (highscore-store-submit! score-store score-serial attempt)
    (reset-clock!))

  ; finalize-highscore! : -> void?
  ;   Applies finalize highscore to the component-owned state.
  (define (finalize-highscore!)
    (define attempt (highscore-finalize! score-session))
    (when attempt (submit-highscore! attempt)))

  ; leave-highscores! : -> void?
  ;   Leaves highscores in the component-owned state.
  (define (leave-highscores!)
    (when (highscore-scene?)
      (finalize-highscore!)
      (trace-highscore! 'highscore-exit (and score-session (highscore-session-phase
                                                            score-session)))
      (set! score-session #f)
      (when fight-renderer (fight-renderer-close! fight-renderer)))
    (set! score-handoff #f)
    (set! score-origin 'manual))

  ; browse-direction : any/c -> (or/c boolean? symbol?)
  ;   Returns browse direction for the supplied state or lookup arguments.
  (define (browse-direction controls)
    (cond [(controls-up? controls) 'up] [(controls-down? controls) 'down] [else #f]))

  ; attract-browse-direction : -> any/c
  ;   Returns attract browse direction for the supplied state or lookup arguments.
  (define (attract-browse-direction)
    (and (player-input-focused? input)
         (or (browse-direction (player-input-controls input 'keyboard))
             (for/or ([sample (in-list (controller-samples pad))])
               (browse-direction (player-input-controls input (controller-sample-id sample)))))))

  ; highscore-single-step! : -> void?
  ;   Applies highscore single step to the component-owned state.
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

  ; score-assets-ref : -> any/c
  ;   Reads the current score assets from this component.
  (define (score-assets-ref) score-assets)

  ; score-assets-set! : any/c -> void?
  ;   Replaces this component’s score assets with the supplied value.
  (define (score-assets-set! value) (set! score-assets value))

  ; score-store-ref : -> any/c
  ;   Reads the current score store from this component.
  (define (score-store-ref) score-store)

  ; score-store-set! : any/c -> void?
  ;   Replaces this component’s score store with the supplied value.
  (define (score-store-set! value) (set! score-store value))

  ; score-session-ref : -> any/c
  ;   Reads the current score session from this component.
  (define (score-session-ref) score-session)

  ; score-session-set! : any/c -> void?
  ;   Replaces this component’s score session with the supplied value.
  (define (score-session-set! value) (set! score-session value))

  ; score-handoff-ref : -> any/c
  ;   Reads the current score handoff from this component.
  (define (score-handoff-ref) score-handoff)

  ; score-handoff-set! : any/c -> void?
  ;   Replaces this component’s score handoff with the supplied value.
  (define (score-handoff-set! value) (set! score-handoff value))

  ; score-origin-ref : -> any/c
  ;   Reads the current score origin from this component.
  (define (score-origin-ref) score-origin)

  ; score-origin-set! : any/c -> void?
  ;   Replaces this component’s score origin with the supplied value.
  (define (score-origin-set! value) (set! score-origin value))

  ; score-source-ref : -> any/c
  ;   Reads the current score source from this component.
  (define (score-source-ref) score-source)

  ; score-source-set! : any/c -> void?
  ;   Replaces this component’s score source with the supplied value.
  (define (score-source-set! value) (set! score-source value))

  ; score-serial-ref : -> any/c
  ;   Reads the current score serial from this component.
  (define (score-serial-ref) score-serial)

  ; score-serial-set! : any/c -> void?
  ;   Replaces this component’s score serial with the supplied value.
  (define (score-serial-set! value) (set! score-serial value))

  ; score-error-ref : -> any/c
  ;   Reads the current score error from this component.
  (define (score-error-ref) score-error)

  ; score-error-set! : any/c -> void?
  ;   Replaces this component’s score error with the supplied value.
  (define (score-error-set! value) (set! score-error value))

  ; score-displaced?-ref : -> any/c
  ;   Reads the current score displaced from this component.
  (define (score-displaced?-ref) score-displaced?)

  ; score-displaced?-set! : any/c -> void?
  ;   Replaces this component’s score displaced with the supplied value.
  (define (score-displaced?-set! value) (set! score-displaced? value))

  ; score-closing?-ref : -> any/c
  ;   Reads the current score closing from this component.
  (define (score-closing?-ref) score-closing?)

  ; score-closing?-set! : any/c -> void?
  ;   Replaces this component’s score closing with the supplied value.
  (define (score-closing?-set! value) (set! score-closing? value)))
