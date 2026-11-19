#lang racket

;;; Application / Ordered Resource Startup

;; Starts a fully linked application and rolls back resources if any acquisition step fails. The
;; exported startup@ unit implements startup^; constructing the unit alone does not start callbacks.
;;
;; start-game! loads art, initializes the selected scene, creates game/diagnostic windows, opens
;; input and constructs the timer in that order. It prepares attract/high-score dependencies where
;; needed, hides diagnostics initially, applies fullscreen and focus, resets the simulation clock and
;; starts the GUI timer. Title audio startup uses a monotonic deadline until the worker supplies a
;; synchronization reference or the fallback timeout expires.
;;
;; Configured scenery previews and capture modes start after the window exists. Audio starts only
;; when appropriate for the active mode. On failure, close-window-now! retires all acquired resources
;; before the original exception is raised again.

(require racket/class
         "../attract/session.rkt"
         "../audio/effects-engine.rkt"
         "../scenery/ambient.rkt")
(require racket/unit
         "../game/timing.rkt"
         "interfaces.rkt"
         "state-link.rkt")

(provide startup@)

; startup@ : unit?
;   Loads initial resources and opens the selected scene before starting the game timer.
(define-unit startup@
  (import configuration^ ambient^ audio^ captures^ clock^ diagnostics^ input^ lifecycle^
          periscope^ presenter^ scenery^ scenes^ scores^ service^ trace^ window^)
  (export startup^)

  ; ambient-state : syntax
  ;   Shared access to the active bird, fish, spider, crawler or Pac-Man animation.
  (define-state-link ambient-state ambient-state-ref ambient-state-set!)

  ; attract : syntax
  ;   Shared access to the idle-demo session controlling the title, computer fight and Top 50 cycle.
  (define-state-link attract attract-ref attract-set!)

  ; closed? : syntax
  ;   Shared access to the flag preventing callbacks from using resources after window shutdown.
  (define-state-link closed? closed?-ref closed?-set!)

  ; debug-window : syntax
  ;   Shared access to the optional diagnostics window, separate from the game window.
  (define-state-link debug-window debug-window-ref debug-window-set!)

  ; effects : syntax
  ;   Shared access to the audio engine that sends music and sound-effect commands to its worker.
  (define-state-link effects effects-ref effects-set!)

  ; failed? : syntax
  ;   Shared access to the flag that stops normal servicing after a fatal renderer error.
  (define-state-link failed? failed?-ref failed?-set!)

  ; music? : syntax
  ;   Shared access to the flag enabling music playback independently of effect volume.
  (define-state-link music? music?-ref music?-set!)

  ; setup : syntax
  ;   Shared access to the pre-match assignment screen for joining human players.
  (define-state-link setup setup-ref setup-set!)

  ; sounds? : syntax
  ;   Shared access to the flag enabling audible sound effects.
  (define-state-link sounds? sounds?-ref sounds?-set!)

  ; ticker : syntax
  ;   Shared access to the GUI timer driving input polling, simulation and frame requests.
  (define-state-link ticker ticker-ref ticker-set!)

  ; title-start-ms : syntax
  ;   Shared access to the monotonic deadline for starting the title animation in sync with audio.
  (define-state-link title-start-ms title-start-ms-ref title-start-ms-set!)

  ; view : syntax
  ;   Shared access to the game canvas receiving input events and frame requests.
  (define-state-link view view-ref view-set!)

  ; window : syntax
  ;   Shared access to the top-level game frame.
  (define-state-link window window-ref window-set!)

  ; start-game! : -> (is-a?/c frame%)
  ;   Loads art, opens windows and input, then starts the timer after every component is linked.
  (define (start-game!)
    (with-handlers ([exn:fail? (lambda (failure)
                                 (close-window-now!)
                                 (raise failure))])
      (load-game-art!)
      (initialize-scenes!)
      (open-game-window!)
      (open-diagnostics-window!)
      (open-game-input!)
      (make-game-timer!)
      (send debug-window show #f)
      (cond [direct-demo?
             (cond [(prepare-attract-assets!)
                    (attract-activate! attract #:demo? #t)
                    (enter-demo!)]
                   [else (enter-title!)])]
            [(and (title-scene?) (not setup))
             (when (prepare-attract-assets!)
               (attract-activate! attract)
               (record-attract! 'attract-scene))]
            [(or (title-scene?) (fight-scene?) (highscore-scene?)) (ensure-score-store!)])
      (refresh-labels!)
      (when start-fullscreen? (send window fullscreen #t))
      (send window show #t)
      (send view focus)
      (when (and (title-scene?) sounds? music? (positive? audio-gain) (positive? music-gain))
        (set! title-start-ms (+ (current-inexact-monotonic-milliseconds) title-audio-timeout-ms)))
      (reset-clock!)
      (send ticker start 16)
      (when initial-ambient
        ;; Useful for repeatable visual checks without opening Diagnostics.
        (case initial-ambient
          [(fish) (ambient-force-fish! ambient-state 4 0)]
          [(spider) (ambient-force-spider! ambient-state 1)]
          [(crawler) (ambient-force-crawler! ambient-state 3)]
          [(leaf-eater) (preview-retail-leaf-eater!)]
          [(bird) (ambient-force-bird! ambient-state 3 2)]
          [(pacman) (ambient-force-pacman! ambient-state 2)]))
      (when auto-periscope-capture? (preview-periscope!))
      (when auto-ambient-capture?
        (preview-ambient! auto-bird-capture? auto-pacman-capture?
                          auto-leaf-capture?))
      (when (and sounds? (not (capture-active?)) (not closed?) (not failed?))
        (effects-start! effects))
      window)))
