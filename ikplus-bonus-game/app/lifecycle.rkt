#lang racket

;;; Application / Shutdown and Failure Gates

;; Retires the resources owned by one game window and prevents late callbacks from using them.
;; make-game-lifecycle returns cleanup and failure operations, with private closed and renderer-failed
;; flags plus a scene-open? gate.
;;
;; A normal close may first finalize initials entry and wait for the asynchronous high-score store's
;; last reply. Immediate cleanup stops the timer, closes input/audio, abandons campaign/capture work
;; and releases drawing resources. GPU images and surfaces are closed before their owning
;; presenter/context. Repeated close requests are guarded so resources are retired once.
;;
;; close-window! initiates the save-aware path; close-window-now! performs ordered cleanup and saves
;; the trace. render-error stops servicing/input/audio and records a diagnostic failure while
;; retaining close handling. Automated capture failures additionally terminate their run with an error
;; status.

(require racket/class
         (except-in skia make-font)
         "../christmas/activation.rkt"
         "../christmas/render.rkt"
         "../title/render.rkt"
         "../fight/render.rkt"
         "../highscore/store.rkt"
         "../bonus/bomb/render.rkt"
         "../audio/effects-engine.rkt")
(require "../graphics/assets.rkt")

(provide make-game-lifecycle
         (struct-out game-lifecycle))

(struct game-lifecycle
        (close-window! close-window-now! closed?-ref failed?-ref render-error scene-open?)
  #:transparent)
;; close-window! : (-> void?)
;;   Finalizes pending score submission and requests shutdown after asynchronous storage completes.
;; close-window-now! : (-> void?)
;;   Stops callbacks and closes owned native resources once, with GPU children closed first.
;; closed?-ref : (-> boolean?)
;;   Returns the closed lifecycle gate.
;; failed?-ref : (-> boolean?)
;;   Returns the failed lifecycle gate.
;; render-error : (-> any/c void?)
;;   Stops simulation and input after a renderer failure and reports the error to diagnostics.
;; scene-open? : (-> boolean?)
;;   Reports whether callbacks may still service this window during its current lifecycle.

; make-game-lifecycle : #:auto-ambient-capture? boolean? #:auto-periscope-capture? boolean?
;     #:cancel-ambient-capture! (-> void?) #:cancel-attract! (-> (or/c symbol?
;     exact-positive-integer?) void?) #:cancel-periscope-capture! (-> void?)
;     #:christmas-activation-ref (-> christmas-activation?) #:christmas-art-ref (-> (or/c #f
;     christmas-renderer?)) #:close-controller! (-> (or/c void? input-batch?))
;     #:close-presentation-surfaces! (-> void?) #:close-scene-renderers! (-> void?) #:debug-window-ref
;     (-> (or/c #f (is-a?/c frame%))) #:discard-campaign! (-> void?) #:effects-ref (->
;     effects-engine?) #:finalize-highscore! (-> void?) #:gpu?-ref (-> boolean?) #:refresh-labels! (->
;     void?) #:save-event-trace! (-> void?) #:score-closing?-ref (-> boolean?) #:score-closing?-set!
;     (-> boolean? void?) #:score-handoff-set! (-> (or/c #f campaign-match-over? attract-score?)
;     void?) #:score-serial-ref (-> exact-nonnegative-integer?) #:score-store-ref (-> (or/c #f
;     async-channel?)) #:ticker-ref (-> (or/c #f (is-a?/c timer%))) #:view-ref (-> (or/c #f (is-a?/c
;     canvas%))) #:window-ref (-> (or/c #f (is-a?/c frame%))) -> game-lifecycle?
;   Creates idempotent close operations and failure gates around the supplied resource owners.
(define (make-game-lifecycle #:auto-ambient-capture? auto-ambient-capture?
                             #:auto-periscope-capture? auto-periscope-capture?
                             #:cancel-ambient-capture! cancel-ambient-capture!
                             #:cancel-attract! cancel-attract!
                             #:cancel-periscope-capture! cancel-periscope-capture!
                             #:christmas-activation-ref christmas-activation-ref
                             #:christmas-art-ref christmas-art-ref
                             #:close-controller! close-controller!
                             #:close-presentation-surfaces! close-presentation-surfaces!
                             #:close-scene-renderers! close-scene-renderers!
                             #:debug-window-ref debug-window-ref
                             #:discard-campaign! discard-campaign!
                             #:effects-ref effects-ref
                             #:finalize-highscore! finalize-highscore!
                             #:gpu?-ref gpu?-ref
                             #:refresh-labels! refresh-labels!
                             #:save-event-trace! save-event-trace!
                             #:score-closing?-ref score-closing?-ref
                             #:score-closing?-set! score-closing?-set!
                             #:score-handoff-set! score-handoff-set!
                             #:score-serial-ref score-serial-ref
                             #:score-store-ref score-store-ref
                             #:ticker-ref ticker-ref
                             #:view-ref view-ref
                             #:window-ref window-ref)

  ; closed? : boolean?
  ;   Records whether resource shutdown has begun.
  (define closed? #f)

  ; failed? : boolean?
  ;   Records a renderer failure that stops simulation while leaving close handling available.
  (define failed? #f)

  ; scene-open? : -> boolean?
  ;   Reports whether callbacks may still service this window during its current lifecycle.
  (define (scene-open?)
    (not (or closed? failed? (score-closing?-ref))))

  ; close-window! : -> void?
  ;   Finalizes pending score submission and requests shutdown after asynchronous storage completes.
  (define (close-window!)
    (unless (or closed? (score-closing?-ref))
      (christmas-reset-prefix! (christmas-activation-ref))
      (cancel-attract! 'close)
      (score-handoff-set! #f)
      (finalize-highscore!)
      (cond
        [(score-store-ref)
         (score-closing?-set! #t)
         (highscore-store-close! (score-store-ref) (score-serial-ref))]
        [else (close-window-now!)])))

  ; close-window-now! : -> void?
  ;   Stops callbacks and closes owned native resources once, with GPU children closed first.
  (define (close-window-now!)
    (unless closed?
      (set! closed? #t)
      (when (ticker-ref)
        (send (ticker-ref) stop))
      (close-controller!)
      (effects-close! (effects-ref))
      (discard-campaign!)
      (cancel-periscope-capture!)
      (cancel-ambient-capture!)
      ;; Retire GPU context children *before* closing the GPU presenter.
      (close-scene-renderers!)
      (when (christmas-art-ref)
        (christmas-renderer-close! (christmas-art-ref)))
      (close-presentation-surfaces!)
      (when (and (gpu?-ref) (view-ref))
        (send (view-ref) close))
      (when (debug-window-ref)
        (send (debug-window-ref) show #f))
      (when (window-ref)
        (send (window-ref) show #f))
      (save-event-trace!)))

  ; render-error : any/c -> void?
  ;   Stops simulation and input after a renderer failure and reports the error to diagnostics.
  (define (render-error error)
    (unless failed?
      (set! failed? #t)
      (cancel-attract! 'renderer)
      (score-handoff-set! #f)
      (when (ticker-ref)
        (send (ticker-ref) stop))
      (close-controller!)
      (effects-close! (effects-ref))
      (eprintf "IK+ renderer: ~a\n"
               (if (exn? error)
                   (exn-message error)
                   error))
      (refresh-labels!)
      (when (or auto-periscope-capture? auto-ambient-capture?)
        (close-window!)
        (exit 1))))

  ; closed?-ref : -> boolean?
  ;   Returns the closed lifecycle gate.
  (define (closed?-ref)
    closed?)

  ; failed?-ref : -> boolean?
  ;   Returns the failed lifecycle gate.
  (define (failed?-ref)
    failed?)

  (game-lifecycle close-window! close-window-now! closed?-ref failed?-ref render-error scene-open?))
