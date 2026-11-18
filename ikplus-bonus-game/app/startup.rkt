#lang racket

;;; App / Startup
;; Opens resources in order, starts the timer and rolls back a failed startup.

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
;   Owns startup state and callbacks for one application instance.
(define-unit startup@
  (import configuration^ ambient^ audio^ captures^ clock^ diagnostics^ input^ lifecycle^
          periscope^ presenter^ scenery^ scenes^ scores^ service^ trace^ window^)
  (export startup^)

  ; ambient-state : syntax
  ;   Reads and writes ambient state through its owning component; introduces no copied state.
  (define-state-link ambient-state ambient-state-ref ambient-state-set!)

  ; attract : syntax
  ;   Reads and writes attract through its owning component; introduces no copied state.
  (define-state-link attract attract-ref attract-set!)

  ; closed? : syntax
  ;   Reads and writes closed through its owning component; introduces no copied state.
  (define-state-link closed? closed?-ref closed?-set!)

  ; debug-window : syntax
  ;   Reads and writes debug window through its owning component; introduces no copied state.
  (define-state-link debug-window debug-window-ref debug-window-set!)

  ; effects : syntax
  ;   Reads and writes effects through its owning component; introduces no copied state.
  (define-state-link effects effects-ref effects-set!)

  ; failed? : syntax
  ;   Reads and writes failed through its owning component; introduces no copied state.
  (define-state-link failed? failed?-ref failed?-set!)

  ; music? : syntax
  ;   Reads and writes music through its owning component; introduces no copied state.
  (define-state-link music? music?-ref music?-set!)

  ; setup : syntax
  ;   Reads and writes setup through its owning component; introduces no copied state.
  (define-state-link setup setup-ref setup-set!)

  ; sounds? : syntax
  ;   Reads and writes sounds through its owning component; introduces no copied state.
  (define-state-link sounds? sounds?-ref sounds?-set!)

  ; ticker : syntax
  ;   Reads and writes ticker through its owning component; introduces no copied state.
  (define-state-link ticker ticker-ref ticker-set!)

  ; title-start-ms : syntax
  ;   Reads and writes title start ms through its owning component; introduces no copied state.
  (define-state-link title-start-ms title-start-ms-ref title-start-ms-set!)

  ; view : syntax
  ;   Reads and writes view through its owning component; introduces no copied state.
  (define-state-link view view-ref view-set!)

  ; window : syntax
  ;   Reads and writes window through its owning component; introduces no copied state.
  (define-state-link window window-ref window-set!)

  ; start-game! : -> any/c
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
