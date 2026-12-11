#lang racket

;;; Application / Ordered Resource Startup

;; Starts an application whose components and callbacks have all been constructed, rolling back
;; resources if any acquisition step fails. make-game-startup returns a start-game! operation;
;; construction alone does not open windows or start callbacks.
;;
;; start-game! loads art, initializes the selected scene, creates game/diagnostic windows, opens input
;; and constructs the timer in that order. It prepares attract/high-score dependencies where needed,
;; hides diagnostics initially, applies fullscreen and focus, resets the simulation clock and starts
;; the GUI timer. Title audio startup uses a monotonic deadline until the worker supplies a
;; synchronization reference or the fallback timeout expires.
;;
;; Configured scenery previews and capture modes start after the window exists. Audio starts only when
;; appropriate for the active mode. On failure, close-window-now! retires all acquired resources
;; before the original exception is raised again.

(require racket/class
         "../attract/session.rkt"
         "../audio/effects-engine.rkt"
         "../scenery/ambient.rkt")
(require "../game/timing.rkt")

(provide make-game-startup
         (struct-out game-startup))

(struct game-startup (start-game!) #:transparent)
;; start-game! : (-> (is-a?/c frame%))
;;   Loads art, opens windows and input, then starts the timer after every component is linked.

; make-game-startup : #:audio-gain (real-in 0 1) #:auto-ambient-capture? boolean? #:auto-bird-capture?
;     boolean? #:auto-leaf-capture? boolean? #:auto-pacman-capture? boolean? #:auto-periscope-capture?
;     boolean? #:direct-demo? boolean? #:initial-ambient (or/c #f 'fish 'spider 'crawler 'leaf-eater
;     'bird 'pacman) #:music-gain (real-in 0 1) #:start-fullscreen? boolean? #:ambient-state-ref (->
;     ambient-world?) #:attract-ref (-> attract-session?) #:capture-active? (-> (or/c #f (vectorof
;     (or/c #f captured-periscope-frame? captured-ambient-frame?)) (is-a?/c timer%)))
;     #:close-window-now! (-> void?) #:closed?-ref (-> boolean?) #:debug-window-ref (-> (or/c #f
;     (is-a?/c frame%))) #:effects-ref (-> effects-engine?) #:ensure-score-store! (-> (or/c #f
;     async-channel?)) #:enter-demo! (-> void?) #:enter-title! (->* () (#:automatic? boolean? #:setup
;     (or/c #f player-setup?) #:reason (or/c symbol? exact-positive-integer?) #:fresh? boolean?)
;     void?) #:failed?-ref (-> boolean?) #:fight-scene? (-> boolean?) #:highscore-scene? (-> boolean?)
;     #:initialize-scenes! (-> (or/c boolean? void?)) #:load-game-art! (-> void?) #:make-game-timer!
;     (-> void?) #:music?-ref (-> boolean?) #:open-diagnostics-window! (-> void?) #:open-game-input!
;     (-> void?) #:open-game-window! (-> void?) #:prepare-attract-assets! (-> boolean?)
;     #:preview-ambient! (->* () (boolean? boolean? boolean?) void?) #:preview-periscope! (-> void?)
;     #:preview-retail-leaf-eater! (-> void?) #:record-attract! (->* (symbol?) (any/c) void?)
;     #:refresh-labels! (-> void?) #:reset-clock! (-> void?) #:setup-ref (-> (or/c #f player-setup?))
;     #:sounds?-ref (-> boolean?) #:ticker-ref (-> (or/c #f (is-a?/c timer%))) #:title-scene? (->
;     boolean?) #:title-start-ms-set! (-> (or/c #f real?) void?) #:view-ref (-> (or/c #f (is-a?/c
;     canvas%))) #:window-ref (-> (or/c #f (is-a?/c frame%))) -> game-startup?
;   Builds the startup operation with resource acquisition and rollback callbacks for one launch.
(define (make-game-startup #:audio-gain audio-gain
                           #:auto-ambient-capture? auto-ambient-capture?
                           #:auto-bird-capture? auto-bird-capture?
                           #:auto-leaf-capture? auto-leaf-capture?
                           #:auto-pacman-capture? auto-pacman-capture?
                           #:auto-periscope-capture? auto-periscope-capture?
                           #:direct-demo? direct-demo?
                           #:initial-ambient initial-ambient
                           #:music-gain music-gain
                           #:start-fullscreen? start-fullscreen?
                           #:ambient-state-ref ambient-state-ref
                           #:attract-ref attract-ref
                           #:capture-active? capture-active?
                           #:close-window-now! close-window-now!
                           #:closed?-ref closed?-ref
                           #:debug-window-ref debug-window-ref
                           #:effects-ref effects-ref
                           #:ensure-score-store! ensure-score-store!
                           #:enter-demo! enter-demo!
                           #:enter-title! enter-title!
                           #:failed?-ref failed?-ref
                           #:fight-scene? fight-scene?
                           #:highscore-scene? highscore-scene?
                           #:initialize-scenes! initialize-scenes!
                           #:load-game-art! load-game-art!
                           #:make-game-timer! make-game-timer!
                           #:music?-ref music?-ref
                           #:open-diagnostics-window! open-diagnostics-window!
                           #:open-game-input! open-game-input!
                           #:open-game-window! open-game-window!
                           #:prepare-attract-assets! prepare-attract-assets!
                           #:preview-ambient! preview-ambient!
                           #:preview-periscope! preview-periscope!
                           #:preview-retail-leaf-eater! preview-retail-leaf-eater!
                           #:record-attract! record-attract!
                           #:refresh-labels! refresh-labels!
                           #:reset-clock! reset-clock!
                           #:setup-ref setup-ref
                           #:sounds?-ref sounds?-ref
                           #:ticker-ref ticker-ref
                           #:title-scene? title-scene?
                           #:title-start-ms-set! title-start-ms-set!
                           #:view-ref view-ref
                           #:window-ref window-ref)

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
      (send (debug-window-ref) show #f)
      (cond
        [direct-demo?
         (cond
           [(prepare-attract-assets!)
            (attract-activate! (attract-ref) #:demo? #t)
            (enter-demo!)]
           [else (enter-title!)])]
        [(and (title-scene?) (not (setup-ref)))
         (when (prepare-attract-assets!)
           (attract-activate! (attract-ref))
           (record-attract! 'attract-scene))]
        [(or (title-scene?) (fight-scene?) (highscore-scene?)) (ensure-score-store!)])
      (refresh-labels!)
      (when start-fullscreen?
        (send (window-ref) fullscreen #t))
      (send (window-ref) show #t)
      (send (view-ref) focus)
      (when (and (title-scene?)
                 (sounds?-ref)
                 (music?-ref)
                 (positive? audio-gain)
                 (positive? music-gain))
        (title-start-ms-set! (+ (current-inexact-monotonic-milliseconds) title-audio-timeout-ms)))
      (reset-clock!)
      (send (ticker-ref) start 16)
      (when initial-ambient
        ;; Useful for repeatable visual checks without opening Diagnostics.
        (case initial-ambient
          [(fish) (ambient-force-fish! (ambient-state-ref) 4 0)]
          [(spider) (ambient-force-spider! (ambient-state-ref) 1)]
          [(crawler) (ambient-force-crawler! (ambient-state-ref) 3)]
          [(leaf-eater) (preview-retail-leaf-eater!)]
          [(bird) (ambient-force-bird! (ambient-state-ref) 3 2)]
          [(pacman) (ambient-force-pacman! (ambient-state-ref) 2)]))
      (when auto-periscope-capture?
        (preview-periscope!))
      (when auto-ambient-capture?
        (preview-ambient! auto-bird-capture? auto-pacman-capture? auto-leaf-capture?))
      (when (and (sounds?-ref) (not (capture-active?)) (not (closed?-ref)) (not (failed?-ref)))
        (effects-start! (effects-ref)))
      (window-ref)))
  (game-startup start-game!))
