#lang racket

;;; Application / Logical Scenes and CPU/GPU Presentation

;; Composes the selected scene and presents it in the native canvas. The exported presenter@ unit
;; supplies presenter^ and owns raster surfaces, GPU art/surfaces and cached title/fight/bomb
;; renderers; it reads model snapshots without servicing gameplay.
;;
;; Courtyard scenes use a logical 320-by-200 canvas, while title content has its own height. Final
;; scaling uses nearest sampling with window/backing scale accounted for once. Scene dispatch adds
;; setup, score-store, disconnected-device and optional FPS overlays. GPU resources belong to the
;; active context, and frame-inspection callbacks run while their source surface is still valid.
;;
;; load-game-art! prepares common resources. request-frame! asks the chosen canvas to repaint;
;; paint-raster and render-gpu perform composition and record timing. present-scene handles scaling,
;; paused-frame derives a frozen display, and FPS setters update scene-specific overlays.
;; close-title-presentation! releases title-only resources; overall retirement belongs to
;; lifecycle.rkt.

(require racket/class
         racket/gui/base
         (except-in skia make-font)
         skia/bitmap
         skia/gpu
         "../christmas/render.rkt"
         "../christmas/state.rkt"
         "../diagnostics/event-trace.rkt"
         "../input/controller.rkt"
         "../input/players.rkt"
         "../input/profiles.rkt"
         "../title/player-setup-render.rkt"
         "../title/render.rkt"
         (only-in "../game/number.rkt" bcd->integer)
         "../fight/render.rkt"
         "../fight/session.rkt"
         "../campaign/session.rkt"
         "../highscore/render.rkt"
         "../highscore/session.rkt"
         "../bonus/bomb/session.rkt"
         "../bonus/bomb/render.rkt"
         (only-in "../fight/state.rkt" fight-state-tick fight-state-master set-fight-state-master!
                  fight-display fight-display-hud fight-hud fight-hud-phase fight-hud-scores)
         "../bonus/ball/hit-reaction.rkt")
(require racket/unit
         "../graphics/font.rkt"
         "../graphics/assets.rkt"
         "../graphics/viewport.rkt"
         "../graphics/geometry.rkt"
         "interfaces.rkt"
         "state-link.rkt")

(provide presenter@)

; presenter@ : unit?
;   Owns CPU/GPU drawing resources and presents logical scenes in the game canvas.
(define-unit presenter@
  (import configuration^ audio^ ball-render^ diagnostics^ input^ lifecycle^ pause^
          scenery-render^ scenes^ scores^ service^ theme^ timing^ trace^ window^)
  (export presenter^)

  ; attract : syntax
  ;   Shared access to the idle-demo session controlling the title, computer fight and Top 50 cycle.
  (define-state-link attract attract-ref attract-set!)

  ; bomb-current : syntax
  ;   Shared access to the bomb session currently presented, from practice or campaign progression.
  (define-state-link bomb-current bomb-current-ref bomb-current-set!)

  ; callback-rate : syntax
  ;   Shared access to the measured rendering callbacks per second over the latest reporting interval.
  (define-state-link callback-rate callback-rate-ref callback-rate-set!)

  ; campaign : syntax
  ;   Shared access to the match progression state coordinating fights and bonus turns.
  (define-state-link campaign campaign-ref campaign-set!)

  ; christmas : syntax
  ;   Shared access to the Christmas-mode activation state and decorative animation clock.
  (define-state-link christmas christmas-ref christmas-set!)

  ; christmas-art : syntax
  ;   Shared access to the optional cached snow, Santa-hat, tree-light and bauble drawing resources.
  (define-state-link christmas-art christmas-art-ref christmas-art-set!)

  ; closed? : syntax
  ;   Shared access to the flag preventing callbacks from using resources after window shutdown.
  (define-state-link closed? closed?-ref closed?-set!)

  ; controller-disconnected? : syntax
  ;   Shared access to the flag recording a controller loss that requires play to pause.
  (define-state-link controller-disconnected? controller-disconnected?-ref
    controller-disconnected?-set!)

  ; failed? : syntax
  ;   Shared access to the flag that stops normal servicing after a fatal renderer error.
  (define-state-link failed? failed?-ref failed?-set!)

  ; fight : syntax
  ;   Shared access to the active fight simulation, or #f before a fight has been prepared.
  (define-state-link fight fight-ref fight-set!)

  ; fight-error : syntax
  ;   Shared access to the error text shown when fight resources or initialization fail.
  (define-state-link fight-error fight-error-ref fight-error-set!)

  ; fight-pause-phase? : syntax
  ;   Shared access to the latched bit-4 phase used for paused HUD blinking.
  (define-state-link fight-pause-phase? fight-pause-phase?-ref fight-pause-phase?-set!)

  ; fps-control : syntax
  ;   Shared access to the diagnostics checkbox for the FPS overlay.
  (define-state-link fps-control fps-control-ref fps-control-set!)

  ; match-sources : syntax
  ;   Shared access to the vector assigning each human fighter a keyboard or controller source.
  (define-state-link match-sources match-sources-ref match-sources-set!)

  ; pad : syntax
  ;   Shared access to the controller manager responsible for polling SDL devices and tracking
  ;   connections.
  (define-state-link pad pad-ref pad-set!)

  ; paused? : syntax
  ;   Shared access to the application freeze flag checked before simulation updates.
  (define-state-link paused? paused?-ref paused?-set!)

  ; player-count : syntax
  ;   Shared access to the selected number of human fighters, from one to three.
  (define-state-link player-count player-count-ref player-count-set!)

  ; recovery-slot : syntax
  ;   Shared access to the human fighter slot waiting for a replacement input device, or #f.
  (define-state-link recovery-slot recovery-slot-ref recovery-slot-set!)

  ; scene : syntax
  ;   Shared access to the active presentation selector, such as title, fight, bonus, bomb or
  ;   highscores.
  (define-state-link scene scene-ref scene-set!)

  ; score-assets : syntax
  ;   Shared access to the decoded Top 50 font, border and presentation assets.
  (define-state-link score-assets score-assets-ref score-assets-set!)

  ; score-displaced? : syntax
  ;   Shared access to the flag indicating that a submitted entry fell outside the Top 50 during the
  ;   store update.
  (define-state-link score-displaced? score-displaced?-ref score-displaced?-set!)

  ; score-error : syntax
  ;   Shared access to the latest high-score loading, saving or presentation error.
  (define-state-link score-error score-error-ref score-error-set!)

  ; score-origin : syntax
  ;   Shared access to the reason for showing the Top 50: manual browsing, campaign completion or
  ;   attract mode.
  (define-state-link score-origin score-origin-ref score-origin-set!)

  ; score-session : syntax
  ;   Shared access to the Top 50 browsing and joystick initials-entry state.
  (define-state-link score-session score-session-ref score-session-set!)

  ; setup : syntax
  ;   Shared access to the pre-match assignment screen for joining human players.
  (define-state-link setup setup-ref setup-set!)

  ; sounds? : syntax
  ;   Shared access to the flag enabling audible sound effects.
  (define-state-link sounds? sounds?-ref sounds?-set!)

  ; title : syntax
  ;   Shared access to the title animation model, or #f when its presentation is not active.
  (define-state-link title title-ref title-set!)

  ; title-start-ms : syntax
  ;   Shared access to the monotonic deadline for starting the title animation in sync with audio.
  (define-state-link title-start-ms title-start-ms-ref title-start-ms-set!)

  ; trace-state : syntax
  ;   Shared access to the active GUI event-timing recorder.
  (define-state-link trace-state trace-state-ref trace-state-set!)

  ; view : syntax
  ;   Shared access to the game canvas receiving input events and frame requests.
  (define-state-link view view-ref view-set!)

  ; gpu? : boolean?
  ;   The flag selecting GPU presentation instead of raster presentation.
  (define gpu? (if (eq? renderer 'auto) (eq? (system-type 'os) 'macosx)
                   (eq? renderer 'gpu)))

  ; cpu-art : (or/c #f art-set?)
  ;   The courtyard, font and sprite images loaded for raster rendering.
  (define cpu-art #f)

  ; gpu-art : (or/c #f art-set?)
  ;   The courtyard, font and sprite images loaded for GPU rendering.
  (define gpu-art #f)

  ; gpu-scene : (or/c #f surface?)
  ;   The offscreen GPU surface holding the native-resolution scene.
  (define gpu-scene #f)

  ; raster-scene : (or/c #f surface?)
  ;   The native-resolution raster surface used to compose the courtyard scene.
  (define raster-scene #f)

  ; raster-title : (or/c #f surface?)
  ;   The raster surface used to compose the title presentation.
  (define raster-title #f)

  ; raster-present : (or/c #f surface?)
  ;   The window-sized raster surface used to scale the finished scene.
  (define raster-present #f)

  ; raster-present-size : (or/c #f (cons/c exact-positive-integer? exact-positive-integer?))
  ;   Width/height pair of the current scaled raster surface, or #f before allocation.
  (define raster-present-size #f)

  ; title-renderer : (or/c #f title-renderer?)
  ;   The cached logo, particle and title-panel drawing resources.
  (define title-renderer #f)

  ; fight-renderer : (or/c #f fight-renderer?)
  ;   The cached fighter drawing resources shared by fights and score presentations.
  (define fight-renderer #f)

  ; bomb-renderer : (or/c #f bomb-renderer?)
  ;   The cached bomb sprites and drawing resources.
  (define bomb-renderer #f)

  ; fight-fps-visible? : boolean?
  ;   The flag enabling the FPS overlay on fight scenes.
  (define fight-fps-visible? #f)

  ; fps-visible? : boolean?
  ;   The flag enabling the FPS overlay outside fight scenes.
  (define fps-visible? #t)

  ; title-fps-visible? : boolean?
  ;   Enables the optional FPS overlay on the title presentation.
  (define title-fps-visible? #f)

  ; current-scale : (and/c real? (>/c 0))
  ;   Most recently computed ratio of window pixels to native scene pixels.
  (define current-scale 1)

  ; request-frame! : -> void?
  ;   Requests a GPU render or raster refresh when the canvas is live, optionally tracing the request
  ;   timestamp.
  (define (request-frame!)
    (when (and view (not closed?) (not failed?))
      (when trace-state
        (define moment (current-inexact-milliseconds))
        (trace-gui-span! trace-state 'request-render moment moment))
      (if gpu? (send view request-gpu-render) (send view refresh))))

  ; close-title-presentation! : -> void?
  ;   Cancels title-start timing and releases title drawing resources and its raster surface.
  (define (close-title-presentation!)
    (set! title-start-ms #f)
    (when title-renderer (title-renderer-close! title-renderer))
    (when raster-title
      (skia-close! raster-title)
      (set! raster-title #f)))

  ; active-fps-visible? : -> boolean?
  ;   Reads the FPS toggle associated with the current title, campaign or practice scene.
  (define (active-fps-visible?)
    (cond [(title-scene?) title-fps-visible?]
          [(or campaign (fight-scene?) (bomb-scene?) (highscore-scene?)) fight-fps-visible?]
          [else fps-visible?]))

  ; set-fps-visible! : boolean? -> void?
  ;   Updates the current scene’s FPS toggle, synchronizes its checkbox and requests a repaint.
  (define (set-fps-visible! enabled?)
    (cond
      [(title-scene?) (set! title-fps-visible? enabled?)]
      [(or campaign (fight-scene?) (bomb-scene?) (highscore-scene?)) (set!
                                                                      fight-fps-visible? enabled?)]
      [else (set! fps-visible? enabled?)])
    (when fps-control (send fps-control set-value enabled?))
    (request-frame!))

  ; toggle-fps-visible! : -> void?
  ;   Toggles the FPS overlay for whichever scene is currently active.
  (define (toggle-fps-visible!)
    (set-fps-visible! (not (active-fps-visible?))))

  ; present-scene : canvas? image? real? real? real? real? -> void?
  ;   Scales a logical frame once using nearest sampling and the display backing scales.
  (define (present-scene canvas snapshot width height backing-x backing-y)
    ;; A single nearest-neighbour upscale makes one game pixel a uniform
    ;; rectangle on both CPU and GPU. GPU sizes are *physical* pixels: use
    ;; logical viewport dimensions plus the supplied Retina backing scales.
    (define-values (scale ox oy) (viewport width height))
    (set! current-scale scale)
    (canvas-clear! canvas "#111822")
    (draw-image-rect canvas snapshot
                     (* ox backing-x) (* oy backing-y)
                     (* scene-width scale backing-x)
                     (* scene-height scale backing-y)
                     #:sampling 'nearest))

  ; draw-title-scene : canvas? image? [(or/c #f gpu-context?)] -> void?
  ;   Draws the animated title, help or player setup, optional snow and music credits, and the
  ;   selected overlays.
  (define (draw-title-scene canvas font [context #f])
    (define im
      (title-renderer-image! title-renderer title context
                             #:trace (and trace-state trace-title-span!)))
    (canvas-clear! canvas "#111822")
    (draw-image-rect canvas im 0 0 scene-width scene-height #:sampling 'nearest)
    (define (text label x y) (draw-retail-text canvas font label x y))
    (define holiday (visible-christmas))
    (define snapshot (christmas-snapshot christmas))
    (when holiday
      (draw-christmas-snow! canvas holiday (christmas-view-weather-tick snapshot) context
                            #:background? (lambda (x y) (title-renderer-empty-background?
                                                         title-renderer x y))))
    (draw-title-help! canvas title
                      (lambda (label x y paint)
                        (draw-retail-text canvas font label x y #:paint paint))
                      #:show? (not setup))
    (define notice (and (not setup) (christmas-view-notice snapshot)))
    (when notice
      (define width (* 8 (string-length notice)))
      (define left (quotient (- scene-width width) 2))
      (with-skia ([paint (make-paint #:color "#111822")])
        (draw-rect canvas (- left 4) 187 (+ width 8) 12 paint))
      (text notice left 189))
    (if setup
        (draw-player-setup! canvas text setup assigned-source-name (controller-state pad))
        (draw-player-selector! text player-count (controller-action-available? pad-profile-start)
                               (controller-action-available? pad-profile-select)))
    (when holiday
      (for ([line (in-list '("MUSIC FROM XMAS LEMMINGS" "ANDY WHYTE AND TOBY VAN DER PEER"))]
            [y (in-naturals)])
        (define left (quotient (- scene-width (* 8 (string-length line))) 2))
        (text line left (+ title-height 2 (* 8 y)))))
    (when title-fps-visible?
      (draw-retail-text canvas font
                        (format "~a FPS" (inexact->exact (round callback-rate))) 4 4)))

  ; paused-frame : fight-display? -> fight-display?
  ;   Builds the current paused presentation without advancing model state.
  (define (paused-frame frame)
    (if paused?
        (struct-copy fight-display frame
          [hud (struct-copy fight-hud (fight-display-hud frame)
                 [master (if fight-pause-phase? 16 0)])])
        frame))

  ; draw-highscores-scene : canvas? art-set? (or/c #f gpu-context?) -> void?
  ;   Draws the courtyard and score presentation, including storage-status messages, seasonal hats and
  ;   optional FPS.
  (define (draw-highscores-scene canvas art context)
    (define font (art-set-font art))
    (define holiday (visible-christmas))
    (define (center text y)
      (draw-retail-text canvas font text (quotient (- 320 (* 8 (string-length text))) 2) y))
    (with-canvas-state canvas
      (canvas-clip-rect! canvas 0 0 scene-width scene-height)
      (draw-courtyard! canvas art context holiday)
      (cond [score-session
             (define score-view (highscore-presented-view score-session))
             (define frame
               (if (and paused? (eq? score-origin 'attract))
                   (struct-copy highscore-view score-view [frame (paused-frame
                                                                  (highscore-view-frame
                                                                   score-view))])
                   score-view))
             (define im (highscore-renderer-image! fight-renderer score-assets frame
                                                   paused? context
                                                   #:hats (and holiday
                                                               (christmas-renderer-hats holiday))))
             (draw-image-rect canvas im 0 0 scene-width scene-height #:sampling 'nearest)
             (cond [score-error (center "SCORES FILE ERROR" 102)]
                   [score-displaced? (center "SCORE BELOW TOP 50" 102)])]
            [else (center (if score-error "SCORES UNAVAILABLE" "LOADING SCORES") 94)])
      (when fight-fps-visible?
        (draw-retail-text canvas font
                          (format "~a FPS" (inexact->exact (round callback-rate))) 4 18))))

  ; draw-fight-scene : canvas? art-set? [(or/c #f gpu-context?)] -> void?
  ;   Draws the courtyard and current fight snapshot, or a recoverable campaign-error message.
  (define (draw-fight-scene canvas art [context #f])
    (define font (art-set-font art))
    (define holiday (visible-christmas))
    (define (center text y)
      (draw-retail-text canvas font text (quotient (- 320 (* 8 (string-length text))) 2) y))
    (with-canvas-state canvas
      (canvas-clip-rect! canvas 0 0 scene-width scene-height)
      (draw-courtyard! canvas art context holiday)
      (cond
        [fight-error
         (center "CAMPAIGN STOPPED" 86)
         (center "R RETRY   ESC TITLE" 102)]
        [else
         (define snapshot (paused-frame (fight-presented-frame fight)))
         (define hud (fight-display-hud snapshot))
         (define im (fight-renderer-image! fight-renderer snapshot paused? context
                                           #:hats (and holiday (christmas-renderer-hats holiday))))
         (draw-image-rect canvas im 0 0 scene-width scene-height #:sampling 'nearest)
         (when (eq? (fight-hud-phase hud) 'finished)
           (center (format "FINAL SCORE ~a" (bcd->integer (car (fight-hud-scores hud)))) 86)
           (center "R RESTART   ESC TITLE" 102))
         (when fight-fps-visible?
           (draw-retail-text canvas font
                             (format "~a FPS" (inexact->exact (round callback-rate))) 4 18))])))

  ; bomb-practice-score-bcd : exact-nonnegative-integer? -> (integer-in 0 #x999999)
  ;   Packs six decimal score digits into the HUD’s hexadecimal BCD representation.
  (define (bomb-practice-score-bcd points)
    (for/fold ([out 0] [remaining points] #:result out)
              ([digit (in-range 6)])
      (values (bitwise-ior out (arithmetic-shift (remainder remaining 10) (* digit 4)))
              (quotient remaining 10))))

  ; draw-bomb-scene : canvas? art-set? [(or/c #f gpu-context?)] -> void?
  ;   Draws the bomb session with campaign or practice scores and any practice result message.
  (define (draw-bomb-scene canvas art [context #f])
    (define s bomb-current)
    (define holiday (visible-christmas))
    (with-canvas-state canvas
      (canvas-clip-rect! canvas 0 0 scene-width scene-height)
      (draw-courtyard! canvas art context holiday)
      (cond
        [(or fight-error (not s))
         (draw-retail-text canvas (art-set-font art) "BOMB BONUS STOPPED" 80 86)
         (draw-retail-text canvas (art-set-font art) "R RETRY  ESC TITLE" 76 102)]
        [else
         (define hud
           (if campaign
               (fight-display-hud (fight-presented-frame fight))
               (fight-hud 'bonus (bomb-session-master s) 1 1 0
                          '(1 0 0) '(0 0 0)
                          (list (bomb-practice-score-bcd (bomb-session-points s)) 0 0)
                          '(0 0 0) '(#x888 #x888))))
         (define round-number (if campaign (campaign-round-number campaign) 1))
         (define im (bomb-renderer-image! bomb-renderer s hud round-number paused? context
                                          #:hats (and holiday (christmas-renderer-hats holiday))))
         (draw-image-rect canvas im 0 0 scene-width scene-height #:sampling 'nearest)
         (when (and (practice-bomb?) (bomb-finished? s))
           (define result (bomb-session-result s))
           (draw-retail-text canvas (art-set-font art)
                             (if (eq? (bomb-turn-summary-outcome result) 'success)
                                 "BOMB BONUS CLEAR" "BOMB BONUS OVER") 88 82)
           (draw-retail-text canvas (art-set-font art) "R RESTART  ESC TITLE" 76 98))
         (when fight-fps-visible?
           (draw-retail-text canvas (art-set-font art)
                             (format "~a FPS" (inexact->exact (round callback-rate))) 4 18))])))

  ; present-title-gpu : canvas? image? real? real? real? real? gpu-context? -> void?
  ;   Fits and centers the title in the window, applying backing-pixel scale before drawing it on the
  ;   GPU canvas.
  (define (present-title-gpu canvas font width height backing-x backing-y context)
    (define-values (scale ox oy) (viewport width height (title-content-height)))
    (set! current-scale scale)
    (with-canvas-state canvas
      (canvas-translate! canvas (* ox backing-x) (* oy backing-y))
      (canvas-scale! canvas (* scale backing-x) (* scale backing-y))
      (draw-title-scene canvas font context)))

  ; present-title-raster : (is-a?/c dc<%>) exact-positive-integer? exact-positive-integer? -> boolean?
  ;   Transfer the native-size scene to Racket's DC and scale there.
  (define (present-title-raster dc width height)
    ;; Transfer the native-size scene to Racket's DC and scale there. Copying
    ;; a window-size Skia surface costs roughly scale squared on every paint.
    (define content-height (title-content-height))
    (unless (and raster-title (= content-height (surface-height raster-title)))
      (when raster-title (skia-close! raster-title))
      (set! raster-title (make-surface scene-width content-height)))
    (draw-title-scene (surface-canvas raster-title) (art-set-font cpu-art))
    (present-logical-bitmap dc (surface->bitmap raster-title) width height content-height))

  ; present-logical-bitmap : (is-a?/c dc<%>) (is-a?/c bitmap%) real? real? exact-positive-integer? ->
  ;     boolean?
  ;   Fits a native-resolution bitmap into the window with nearest scaling, restoring the drawing
  ;   context afterward.
  (define (present-logical-bitmap dc bitmap width height content-height)
    (define-values (scale ox oy) (viewport width height content-height))
    (set! current-scale scale)
    (define transform (send dc get-transformation))
    (define smoothing (send dc get-smoothing))
    (define background (send dc get-background))
    (dynamic-wind
     void
     (lambda ()
       (send dc set-background (make-object color% 17 24 34))
       (send dc clear)
       (send dc translate ox oy)
       (send dc scale scale scale)
       (send dc set-smoothing 'unsmoothed)
       (send dc draw-bitmap bitmap 0 0))
     (lambda ()
       (send dc set-transformation transform)
       (send dc set-smoothing smoothing)
       (send dc set-background background))))

  ; draw-live-scene : canvas? art-set? [(or/c #f gpu-context?)] -> void?
  ;   Dispatches the active courtyard scene and adds multiplayer turn or disconnected-device recovery
  ;   overlays.
  (define (draw-live-scene canvas art [context #f])
    (cond
      [(highscore-scene?) (draw-highscores-scene canvas art context)]
      [(bomb-scene?)
       (with-handlers ([exn:fail? mark-fight-error!])
         (draw-bomb-scene canvas art context))]
      [(or (fight-scene?) campaign)
       (with-handlers ([exn:fail? mark-fight-error!])
         (if (or fight-error (fight-scene?))
             (draw-fight-scene canvas art context)
             (draw-scene canvas art context)))]
      [else (draw-scene canvas art context)])
    ;; Both renderers composite this after the cached game image, so a hotplug
    ;; can update the notice even when no model frame has changed.
    (when (and match-sources
               (or (and (bonus-scene?) (eq? (campaign-phase campaign) 'bonus-intro))
                   (and (bomb-scene?) (eq? (campaign-phase campaign) 'intro))))
      (draw-bonus-participant!
       canvas (lambda (label x y) (draw-retail-text canvas (art-set-font art) label x y))
       (campaign-participant campaign)))
    (cond
      [(and paused? recovery-slot)
       (draw-player-recovery!
        canvas (lambda (label x y) (draw-retail-text canvas (art-set-font art) label x y))
        (missing-match-slots) recovery-slot (not (source-slot match-sources 'keyboard)))]
      [(and paused? controller-disconnected?)
       (define font (art-set-font art))
       (draw-rect canvas 56 78 208 34 (make-paint #:color "#111822"))
       (draw-retail-text canvas font "CONTROLLER DISCONNECTED" 68 83)
       (define hint (if (controller-action-available? pad-profile-start)
                        "START OR P RESUME" "P RESUME"))
       (draw-retail-text canvas font hint (quotient (- scene-width (* 8 (string-length
                                                                         hint))) 2) 98)]))

  ; inspect-current-frame! : (or/c #f gpu-context?) -> void?
  ;   Calls the optional test probe while the render callback still owns its readable surface.
  (define (inspect-current-frame! context)
    (when inspect-frame
      ;; Keep readback out of the regular timer and render measurements.
      ;; A probe may call read-pixels while the render callback owns the surface.
      (define read-pixels
        (cond [context (and (not (title-scene?)) (lambda () (gpu-surface->rgba-bytes gpu-scene)))]
              [else (lambda ()
                      (with-skia ([im (surface-snapshot (if (title-scene?) raster-title
                                                            raster-scene))])
                        (image->rgba-bytes im)))]))
      (inspect-frame scene (christmas-snapshot christmas) sounds?
                     (and fight (fight-pause-active? fight)) read-pixels)))

  ; paint-raster : (is-a?/c canvas%) (is-a?/c dc<%>) -> void?
  ;   Renders the active scene to raster surfaces, presents it at window size and records frame timing
  ;   and optional inspection data.
  (define (paint-raster widget dc)
    (with-handlers ([exn:fail? render-error])
      (unless (or closed? failed?)
        (define-values (width height) (send widget get-client-size))
        (when (and (positive? width) (positive? height))
          (define trace-start (and trace-state (current-inexact-milliseconds)))
          (define started (current-inexact-monotonic-milliseconds))
          (cond
            [(title-scene?)
             (present-title-raster dc width height)]
            [(or (fight-scene?) (bomb-scene?) (highscore-scene?) campaign)
             (draw-live-scene (surface-canvas raster-scene) cpu-art)
             (present-logical-bitmap dc (surface->bitmap raster-scene) width height scene-height)]
            [else
             ;; Recycle the existing bonus presentation surface until resize.
             (unless (equal? raster-present-size (cons width height))
               (when raster-present (skia-close! raster-present))
               (set! raster-present (make-surface width height))
               (set! raster-present-size (cons width height)))
             (draw-live-scene (surface-canvas raster-scene) cpu-art)
             (with-skia ([snap (surface-snapshot raster-scene)])
               (present-scene (surface-canvas raster-present) snap width height 1 1))
             (send dc draw-bitmap (surface->bitmap raster-present) 0 0)])
          (record-render! started)
          (when trace-state
            (trace-gui-span! trace-state 'render-raster
                             trace-start (current-inexact-milliseconds)))
          (inspect-current-frame! #f)))))

  ; render-gpu : gpu-frame? -> void?
  ;   This callback runs with the presenter's GPU context active.
  (define (render-gpu frame)
    ;; This callback runs with the presenter's GPU context active. Nothing
    ;; ever reads GPU pixels back to the CPU during normal gameplay.
    (unless (or closed? failed?)
      (define trace-start (and trace-state (current-inexact-milliseconds)))
      (define started (current-inexact-monotonic-milliseconds))
      (define context (gpu-frame-context frame))
      (when (and gpu-art (not (eq? context (skia-resource-gpu-context (art-set-font gpu-art)))))
        (when title-renderer (title-renderer-close! title-renderer))
        (when fight-renderer (fight-renderer-close! fight-renderer))
        (when bomb-renderer (bomb-renderer-close! bomb-renderer))
        (when christmas-art (christmas-renderer-close-gpu! christmas-art))
        (when gpu-scene (skia-close! gpu-scene) (set! gpu-scene #f))
        (close-art-set! gpu-art)
        (set! gpu-art #f))
      (unless gpu-art (set! gpu-art (upload-art-set context cpu-art)))
      (define canvas (gpu-frame-canvas frame))
      (define width (gpu-frame-logical-width frame))
      (define height (gpu-frame-logical-height frame))
      (define sx (gpu-frame-scale-x frame))
      (define sy (gpu-frame-scale-y frame))
      (cond
        [(title-scene?) (present-title-gpu canvas (art-set-font gpu-art) width height sx
                                           sy context)]
        [else
         (unless gpu-scene (set! gpu-scene (make-gpu-surface context scene-width scene-height)))
         (define logical-canvas (surface-canvas gpu-scene))
         (draw-live-scene logical-canvas gpu-art context)
         (with-skia ([snap (gpu-surface-snapshot gpu-scene)])
           (present-scene canvas snap width height sx sy))])
      (record-render! started)
      (when trace-state
        (trace-gui-span! trace-state 'render-gpu
                         trace-start (current-inexact-milliseconds)))
      (inspect-current-frame! context)))

  ; load-game-art! : -> void?
  ;   Loads courtyard/font/effect art and allocates the native scene surface when raster rendering is
  ;   selected.
  (define (load-game-art!)
    (set! cpu-art (load-art-set (append '(24 34 35 58) reaction-pose-ids)))
    (set! raster-scene (and (not gpu?) (make-surface scene-width scene-height))))

  ; gpu?-ref : -> boolean?
  ;   Returns the flag selecting GPU presentation instead of raster presentation.
  (define (gpu?-ref) gpu?)

  ; gpu?-set! : boolean? -> void?
  ;   Replaces the flag selecting GPU presentation instead of raster presentation.
  (define (gpu?-set! value) (set! gpu? value))

  ; cpu-art-ref : -> (or/c #f art-set?)
  ;   Returns the courtyard, font and sprite images loaded for raster rendering.
  (define (cpu-art-ref) cpu-art)

  ; cpu-art-set! : (or/c #f art-set?) -> void?
  ;   Replaces the courtyard, font and sprite images loaded for raster rendering.
  (define (cpu-art-set! value) (set! cpu-art value))

  ; gpu-art-ref : -> (or/c #f art-set?)
  ;   Returns the courtyard, font and sprite images loaded for GPU rendering.
  (define (gpu-art-ref) gpu-art)

  ; gpu-art-set! : (or/c #f art-set?) -> void?
  ;   Replaces the courtyard, font and sprite images loaded for GPU rendering.
  (define (gpu-art-set! value) (set! gpu-art value))

  ; gpu-scene-ref : -> (or/c #f surface?)
  ;   Returns the offscreen GPU surface holding the native-resolution scene.
  (define (gpu-scene-ref) gpu-scene)

  ; gpu-scene-set! : (or/c #f surface?) -> void?
  ;   Replaces the offscreen GPU surface holding the native-resolution scene.
  (define (gpu-scene-set! value) (set! gpu-scene value))

  ; raster-scene-ref : -> (or/c #f surface?)
  ;   Returns the native-resolution raster surface used to compose the courtyard scene.
  (define (raster-scene-ref) raster-scene)

  ; raster-scene-set! : (or/c #f surface?) -> void?
  ;   Replaces the native-resolution raster surface used to compose the courtyard scene.
  (define (raster-scene-set! value) (set! raster-scene value))

  ; raster-title-ref : -> (or/c #f surface?)
  ;   Returns the raster surface used to compose the title presentation.
  (define (raster-title-ref) raster-title)

  ; raster-title-set! : (or/c #f surface?) -> void?
  ;   Replaces the raster surface used to compose the title presentation.
  (define (raster-title-set! value) (set! raster-title value))

  ; raster-present-ref : -> (or/c #f surface?)
  ;   Returns the window-sized raster surface used to scale the finished scene.
  (define (raster-present-ref) raster-present)

  ; raster-present-set! : (or/c #f surface?) -> void?
  ;   Replaces the window-sized raster surface used to scale the finished scene.
  (define (raster-present-set! value) (set! raster-present value))

  ; current-scale-ref : -> (and/c real? (>/c 0))
  ;   Returns the current logical-scene-to-window scale used by presentation diagnostics.
  (define (current-scale-ref) current-scale)

  ; current-scale-set! : (and/c real? (>/c 0)) -> void?
  ;   Records the logical-scene-to-window scale calculated during presentation.
  (define (current-scale-set! value) (set! current-scale value))

  ; title-renderer-ref : -> (or/c #f title-renderer?)
  ;   Returns the cached logo, particle and title-panel drawing resources.
  (define (title-renderer-ref) title-renderer)

  ; title-renderer-set! : (or/c #f title-renderer?) -> void?
  ;   Replaces the cached logo, particle and title-panel drawing resources.
  (define (title-renderer-set! value) (set! title-renderer value))

  ; fight-renderer-ref : -> (or/c #f fight-renderer?)
  ;   Returns the cached fighter drawing resources shared by fights and score presentations.
  (define (fight-renderer-ref) fight-renderer)

  ; fight-renderer-set! : (or/c #f fight-renderer?) -> void?
  ;   Replaces the cached fighter drawing resources shared by fights and score presentations.
  (define (fight-renderer-set! value) (set! fight-renderer value))

  ; bomb-renderer-ref : -> (or/c #f bomb-renderer?)
  ;   Returns the cached bomb sprites and drawing resources.
  (define (bomb-renderer-ref) bomb-renderer)

  ; bomb-renderer-set! : (or/c #f bomb-renderer?) -> void?
  ;   Replaces the cached bomb sprites and drawing resources.
  (define (bomb-renderer-set! value) (set! bomb-renderer value))

  ; fight-fps-visible?-ref : -> boolean?
  ;   Returns the flag enabling the FPS overlay on fight scenes.
  (define (fight-fps-visible?-ref) fight-fps-visible?)

  ; fight-fps-visible?-set! : boolean? -> void?
  ;   Replaces the flag enabling the FPS overlay on fight scenes.
  (define (fight-fps-visible?-set! value) (set! fight-fps-visible? value))

  ; fps-visible?-ref : -> boolean?
  ;   Returns the flag enabling the FPS overlay outside fight scenes.
  (define (fps-visible?-ref) fps-visible?)

  ; fps-visible?-set! : boolean? -> void?
  ;   Replaces the flag enabling the FPS overlay outside fight scenes.
  (define (fps-visible?-set! value) (set! fps-visible? value)))
