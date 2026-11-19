#lang racket

;;; Application / Shutdown and Failure Gates

;; Retires the resources owned by one game window and prevents late callbacks from using them. The
;; exported lifecycle@ unit supplies lifecycle^, including distinct closed and renderer-failed flags
;; plus the scene-open? gate.
;;
;; A normal close may first finalize initials entry and wait for the asynchronous high-score store's
;; last reply. Immediate cleanup stops the timer, closes input/audio, abandons campaign/capture work
;; and releases drawing resources. GPU images and surfaces are closed before their owning
;; presenter/context. Repeated close requests are guarded so resources are retired once.
;;
;; close-window! initiates the save-aware path; close-window-now! performs ordered cleanup and saves
;; the trace. render-error stops servicing/input/audio and records a diagnostic failure while
;; retaining close handling. Automated capture failures additionally terminate their run with an
;; error status.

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
;   Coordinates deferred score saving, window shutdown and native resource cleanup.
(define-unit lifecycle@
  (import configuration^ ambient^ audio^ diagnostics^ input^ periscope^ presenter^ scenes^
          scores^ service^ theme^ trace^ window^)
  (export lifecycle^)

  ; bomb-renderer : syntax
  ;   Shared access to the cached bomb sprites and drawing resources.
  (define-state-link bomb-renderer bomb-renderer-ref bomb-renderer-set!)

  ; christmas-activation : syntax
  ;   Shared access to the keyboard sequence matcher for the XMAS easter egg.
  (define-state-link christmas-activation christmas-activation-ref christmas-activation-set!)

  ; christmas-art : syntax
  ;   Shared access to the optional cached snow, Santa-hat, tree-light and bauble drawing resources.
  (define-state-link christmas-art christmas-art-ref christmas-art-set!)

  ; cpu-art : syntax
  ;   Shared access to the courtyard, font and sprite images loaded for raster rendering.
  (define-state-link cpu-art cpu-art-ref cpu-art-set!)

  ; debug-window : syntax
  ;   Shared access to the optional diagnostics window, separate from the game window.
  (define-state-link debug-window debug-window-ref debug-window-set!)

  ; effects : syntax
  ;   Shared access to the audio engine that sends music and sound-effect commands to its worker.
  (define-state-link effects effects-ref effects-set!)

  ; fight-renderer : syntax
  ;   Shared access to the cached fighter drawing resources shared by fights and score presentations.
  (define-state-link fight-renderer fight-renderer-ref fight-renderer-set!)

  ; gpu-art : syntax
  ;   Shared access to the courtyard, font and sprite images loaded for GPU rendering.
  (define-state-link gpu-art gpu-art-ref gpu-art-set!)

  ; gpu-scene : syntax
  ;   Shared access to the offscreen GPU surface holding the native-resolution scene.
  (define-state-link gpu-scene gpu-scene-ref gpu-scene-set!)

  ; gpu? : syntax
  ;   Shared access to the flag selecting GPU presentation instead of raster presentation.
  (define-state-link gpu? gpu?-ref gpu?-set!)

  ; raster-present : syntax
  ;   Shared access to the window-sized raster surface used to scale the finished scene.
  (define-state-link raster-present raster-present-ref raster-present-set!)

  ; raster-scene : syntax
  ;   Shared access to the native-resolution raster surface used to compose the courtyard scene.
  (define-state-link raster-scene raster-scene-ref raster-scene-set!)

  ; raster-title : syntax
  ;   Shared access to the raster surface used to compose the title presentation.
  (define-state-link raster-title raster-title-ref raster-title-set!)

  ; score-closing? : syntax
  ;   Shared access to the flag holding window shutdown until the high-score store has finished
  ;   saving.
  (define-state-link score-closing? score-closing?-ref score-closing?-set!)

  ; score-handoff : syntax
  ;   Shared access to the campaign or attract-demo result waiting for the high-score screen to
  ;   initialize.
  (define-state-link score-handoff score-handoff-ref score-handoff-set!)

  ; score-serial : syntax
  ;   Shared access to the latest high-score store request serial used to reject stale replies.
  (define-state-link score-serial score-serial-ref score-serial-set!)

  ; score-store : syntax
  ;   Shared access to the asynchronous service that loads and persists the Top 50 table.
  (define-state-link score-store score-store-ref score-store-set!)

  ; ticker : syntax
  ;   Shared access to the GUI timer driving input polling, simulation and frame requests.
  (define-state-link ticker ticker-ref ticker-set!)

  ; title-renderer : syntax
  ;   Shared access to the cached logo, particle and title-panel drawing resources.
  (define-state-link title-renderer title-renderer-ref title-renderer-set!)

  ; view : syntax
  ;   Shared access to the game canvas receiving input events and frame requests.
  (define-state-link view view-ref view-set!)

  ; window : syntax
  ;   Shared access to the top-level game frame.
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
