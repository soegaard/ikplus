#lang racket

;;; App / Lifecycle
;; Retires input, timers, audio and rendering resources in dependency order on shutdown.

(require racket/class
         (except-in skia make-font)
         "../christmas/activation.rkt"
         "../christmas/render.rkt"
         "../title/render.rkt"
         "../fight/render.rkt"
         "../highscore/store.rkt"
         "../bonus/bomb/render.rkt"
         "../audio/effects-engine.rkt")
(require racket/unit
         "../graphics/assets.rkt"
         "interfaces.rkt"
         "state-link.rkt")

(provide lifecycle@)

; lifecycle@ : unit?
;   Owns lifecycle state and callbacks for one application instance.
(define-unit lifecycle@
  (import configuration^ ambient^ audio^ diagnostics^ input^ periscope^ presenter^ scenes^
          scores^ service^ theme^ trace^ window^)
  (export lifecycle^)

  ; bomb-renderer : syntax
  ;   Reads and writes bomb renderer through its owning component; introduces no copied state.
  (define-state-link bomb-renderer bomb-renderer-ref bomb-renderer-set!)

  ; christmas-activation : syntax
  ;   Reads and writes christmas activation through its owning component; introduces no copied
  ;   state.
  (define-state-link christmas-activation christmas-activation-ref christmas-activation-set!)

  ; christmas-art : syntax
  ;   Reads and writes christmas art through its owning component; introduces no copied state.
  (define-state-link christmas-art christmas-art-ref christmas-art-set!)

  ; cpu-art : syntax
  ;   Reads and writes cpu art through its owning component; introduces no copied state.
  (define-state-link cpu-art cpu-art-ref cpu-art-set!)

  ; debug-window : syntax
  ;   Reads and writes debug window through its owning component; introduces no copied state.
  (define-state-link debug-window debug-window-ref debug-window-set!)

  ; effects : syntax
  ;   Reads and writes effects through its owning component; introduces no copied state.
  (define-state-link effects effects-ref effects-set!)

  ; fight-renderer : syntax
  ;   Reads and writes fight renderer through its owning component; introduces no copied state.
  (define-state-link fight-renderer fight-renderer-ref fight-renderer-set!)

  ; gpu-art : syntax
  ;   Reads and writes gpu art through its owning component; introduces no copied state.
  (define-state-link gpu-art gpu-art-ref gpu-art-set!)

  ; gpu-scene : syntax
  ;   Reads and writes gpu scene through its owning component; introduces no copied state.
  (define-state-link gpu-scene gpu-scene-ref gpu-scene-set!)

  ; gpu? : syntax
  ;   Reads and writes gpu through its owning component; introduces no copied state.
  (define-state-link gpu? gpu?-ref gpu?-set!)

  ; raster-present : syntax
  ;   Reads and writes raster present through its owning component; introduces no copied state.
  (define-state-link raster-present raster-present-ref raster-present-set!)

  ; raster-scene : syntax
  ;   Reads and writes raster scene through its owning component; introduces no copied state.
  (define-state-link raster-scene raster-scene-ref raster-scene-set!)

  ; raster-title : syntax
  ;   Reads and writes raster title through its owning component; introduces no copied state.
  (define-state-link raster-title raster-title-ref raster-title-set!)

  ; score-closing? : syntax
  ;   Reads and writes score closing through its owning component; introduces no copied state.
  (define-state-link score-closing? score-closing?-ref score-closing?-set!)

  ; score-handoff : syntax
  ;   Reads and writes score handoff through its owning component; introduces no copied state.
  (define-state-link score-handoff score-handoff-ref score-handoff-set!)

  ; score-serial : syntax
  ;   Reads and writes score serial through its owning component; introduces no copied state.
  (define-state-link score-serial score-serial-ref score-serial-set!)

  ; score-store : syntax
  ;   Reads and writes score store through its owning component; introduces no copied state.
  (define-state-link score-store score-store-ref score-store-set!)

  ; ticker : syntax
  ;   Reads and writes ticker through its owning component; introduces no copied state.
  (define-state-link ticker ticker-ref ticker-set!)

  ; title-renderer : syntax
  ;   Reads and writes title renderer through its owning component; introduces no copied state.
  (define-state-link title-renderer title-renderer-ref title-renderer-set!)

  ; view : syntax
  ;   Reads and writes view through its owning component; introduces no copied state.
  (define-state-link view view-ref view-set!)

  ; window : syntax
  ;   Reads and writes window through its owning component; introduces no copied state.
  (define-state-link window window-ref window-set!)

  ; closed? : boolean?
  ;   Records whether resource shutdown has begun.
  (define closed? #f)

  ; failed? : boolean?
  ;   Records a renderer failure that stops simulation while leaving close handling available.
  (define failed? #f)

  ; scene-open? : -> boolean?
  ;   Reports whether callbacks may still service this window during its current lifecycle.
  (define (scene-open?) (not (or closed? failed? score-closing?)))

  ; close-window! : -> void?
  ;   Finalizes pending score submission and requests shutdown after asynchronous storage completes.
  (define (close-window!)
    (unless (or closed? score-closing?)
      (christmas-reset-prefix! christmas-activation)
      (cancel-attract! 'close)
      (set! score-handoff #f)
      (finalize-highscore!)
      (cond [score-store
             (set! score-closing? #t)
             (highscore-store-close! score-store score-serial)]
            [else (close-window-now!)])))

  ; close-window-now! : -> void?
  ;   Stops callbacks and closes owned native resources once, with GPU children closed first.
  (define (close-window-now!)
    (unless closed?
      (set! closed? #t)
      (when ticker (send ticker stop))
      (close-controller!)
      (effects-close! effects)
      (discard-campaign!)
      (cancel-periscope-capture!)
      (cancel-ambient-capture!)
      ;; Retire GPU context children *before* closing the GPU presenter.
      (when title-renderer (title-renderer-close! title-renderer))
      (when fight-renderer (fight-renderer-close! fight-renderer))
      (when bomb-renderer (bomb-renderer-close! bomb-renderer))
      (when christmas-art (christmas-renderer-close! christmas-art))
      (when gpu-scene (skia-close! gpu-scene) (set! gpu-scene #f))
      (when gpu-art (close-art-set! gpu-art) (set! gpu-art #f))
      (when raster-title (skia-close! raster-title) (set! raster-title #f))
      (when raster-present (skia-close! raster-present) (set! raster-present #f))
      (when raster-scene (skia-close! raster-scene) (set! raster-scene #f))
      (close-art-set! cpu-art)
      (when (and gpu? view) (send view close))
      (when debug-window (send debug-window show #f))
      (when window (send window show #f))
      (save-event-trace!)))

  ; render-error : any/c -> void?
  ;   Stops simulation and input after a renderer failure and reports the error to diagnostics.
  (define (render-error error)
    (unless failed?
      (set! failed? #t)
      (cancel-attract! 'renderer)
      (set! score-handoff #f)
      (when ticker (send ticker stop))
      (close-controller!)
      (effects-close! effects)
      (eprintf "IK+ renderer: ~a\n"
               (if (exn? error) (exn-message error) error))
      (refresh-labels!)
      (when (or auto-periscope-capture? auto-ambient-capture?)
        (close-window!)
        (exit 1))))

  ; closed?-ref : -> boolean?
  ;   Returns the closed lifecycle gate.
  (define (closed?-ref) closed?)

  ; closed?-set! : boolean? -> void?
  ;   Replaces the closed lifecycle gate.
  (define (closed?-set! value) (set! closed? value))

  ; failed?-ref : -> boolean?
  ;   Returns the failed lifecycle gate.
  (define (failed?-ref) failed?)

  ; failed?-set! : boolean? -> void?
  ;   Replaces the failed lifecycle gate.
  (define (failed?-set! value) (set! failed? value)))
