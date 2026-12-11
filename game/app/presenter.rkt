#lang racket

;;; Application / Logical Scenes and CPU/GPU Presentation

;; Composes the selected scene and presents it in the native canvas. make-game-presenter creates
;; private raster/GPU surface and image references plus cached title/fight/bomb renderers. Its drawing
;; operations read model snapshots without servicing gameplay.
;;
;; Courtyard scenes use a logical 320-by-200 canvas, while title content has its own height. Final
;; scaling uses nearest sampling with window/backing scale accounted for once. Scene dispatch adds
;; setup, score-store, disconnected-device and optional FPS overlays. GPU resources belong to the
;; active context, and frame-inspection callbacks run while their source surface is still valid.
;;
;; load-game-art! prepares common resources. request-frame! asks the chosen canvas to repaint;
;; paint-raster and render-gpu perform composition and record timing. present-scene handles scaling,
;; paused-frame derives a frozen display, and FPS setters update scene-specific overlays.
;; close-title-presentation! releases title-only resources. close-scene-renderers! and
;; close-presentation-surfaces! retire the remaining rendering resources when lifecycle requests it.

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
         (only-in "../fight/state.rkt"
                  fight-state-tick
                  fight-state-master
                  set-fight-state-master!
                  fight-display
                  fight-display-hud
                  fight-hud
                  fight-hud-phase
                  fight-hud-scores)
         "../bonus/ball/hit-reaction.rkt")
(require "../graphics/font.rkt"
         "../graphics/assets.rkt"
         "../graphics/viewport.rkt"
         "../graphics/geometry.rkt")

(provide make-game-presenter
         (struct-out game-presenter))

(struct game-presenter
        (close-scene-renderers! close-presentation-surfaces!
                                active-fps-visible?
                                bomb-renderer-ref
                                bomb-renderer-set!
                                close-title-presentation!
                                cpu-art-ref
                                current-scale-ref
                                fight-fps-visible?-ref
                                fight-renderer-ref
                                fight-renderer-set!
                                fps-visible?-ref
                                gpu?-ref
                                load-game-art!
                                paint-raster
                                paused-frame
                                render-gpu
                                request-frame!
                                set-fps-visible!
                                title-renderer-set!
                                toggle-fps-visible!)
  #:transparent)
;; close-scene-renderers! : (-> void?)
;;   Retires title/fight/bomb renderer images before the shared surfaces and GPU context close.
;; close-presentation-surfaces! : (-> void?)
;;   Closes owned GPU/CPU surfaces and shared art, clearing surface references after release.
;; active-fps-visible? : (-> boolean?)
;;   Reads the FPS toggle associated with the current title, campaign or practice scene.
;; bomb-renderer-ref : (-> (or/c #f bomb-renderer?))
;;   Returns the cached bomb sprites and drawing resources.
;; bomb-renderer-set! : (-> (or/c #f bomb-renderer?) void?)
;;   Replaces the cached bomb sprites and drawing resources.
;; close-title-presentation! : (-> void?)
;;   Cancels title-start timing and releases title drawing resources and its raster surface.
;; cpu-art-ref : (-> (or/c #f art-set?))
;;   Returns the courtyard, font and sprite images loaded for raster rendering.
;; current-scale-ref : (-> (and/c real? (>/c 0)))
;;   Returns the current logical-scene-to-window scale used by presentation diagnostics.
;; fight-fps-visible?-ref : (-> boolean?)
;;   Returns the flag enabling the FPS overlay on fight scenes.
;; fight-renderer-ref : (-> (or/c #f fight-renderer?))
;;   Returns the cached fighter drawing resources shared by fights and score presentations.
;; fight-renderer-set! : (-> (or/c #f fight-renderer?) void?)
;;   Replaces the cached fighter drawing resources shared by fights and score presentations.
;; fps-visible?-ref : (-> boolean?)
;;   Returns the flag enabling the FPS overlay outside fight scenes.
;; gpu?-ref : (-> boolean?)
;;   Returns the flag selecting GPU presentation instead of raster presentation.
;; load-game-art! : (-> void?)
;;   Loads courtyard/font/effect art and allocates the native scene surface when raster rendering is
;;   selected.
;; paint-raster : (-> (is-a?/c canvas%) (is-a?/c dc<%>) void?)
;;   Renders the active scene to raster surfaces, presents it at window size and records frame timing
;;   and optional inspection data.
;; paused-frame : (-> fight-display? fight-display?)
;;   Builds the current paused presentation without advancing model state.
;; render-gpu : (-> gpu-frame? void?)
;;   This callback runs with the presenter's GPU context active.
;; request-frame! : (-> void?)
;;   Requests a GPU render or raster refresh when the canvas is live, optionally tracing the request
;;   timestamp.
;; set-fps-visible! : (-> boolean? void?)
;;   Updates the current scene’s FPS toggle, synchronizes its checkbox and requests a repaint.
;; title-renderer-set! : (-> (or/c #f title-renderer?) void?)
;;   Replaces the cached logo, particle and title-panel drawing resources.
;; toggle-fps-visible! : (-> void?)
;;   Toggles the FPS overlay for whichever scene is currently active.

; make-game-presenter : #:inspect-frame (or/c #f (-> symbol? christmas-view? boolean? boolean? (or/c
;     #f (-> bytes?)) void?)) #:renderer (or/c 'auto 'gpu 'raster) #:assigned-source-name (-> (or/c #f
;     'keyboard exact-positive-integer?) string?) #:bomb-current-ref (-> (or/c #f bomb-session?))
;     #:bomb-scene? (-> boolean?) #:bonus-scene? (-> boolean?) #:callback-rate-ref (-> real?)
;     #:campaign-ref (-> (or/c #f campaign?)) #:christmas-art-ref (-> (or/c #f christmas-renderer?))
;     #:christmas-ref (-> christmas-state?) #:closed?-ref (-> boolean?) #:controller-action-available?
;     (-> (-> pad-profile? exact-nonnegative-integer?) boolean?) #:controller-disconnected?-ref (->
;     boolean?) #:draw-courtyard! (->* (canvas? art-set? (or/c #f gpu-context?) (or/c #f
;     christmas-renderer?)) (#:animate? boolean?) void?) #:draw-scene (->* (canvas? art-set?) ((or/c
;     #f gpu-context?)) void?) #:failed?-ref (-> boolean?) #:fight-error-ref (-> (or/c #f string?))
;     #:fight-pause-phase?-ref (-> boolean?) #:fight-ref (-> (or/c #f fight-state?)) #:fight-scene?
;     (-> boolean?) #:fps-control-ref (-> (or/c #f (is-a?/c check-box%))) #:highscore-scene? (->
;     boolean?) #:mark-fight-error! (-> exn:fail? void?) #:match-sources-ref (-> (or/c #f (vectorof
;     (or/c #f 'keyboard exact-positive-integer?)))) #:missing-match-slots (-> (listof (integer-in 0
;     2))) #:pad-ref (-> (or/c #f controller?)) #:paused?-ref (-> boolean?) #:player-count-ref (->
;     (integer-in 1 3)) #:practice-bomb? (-> boolean?) #:record-render! (-> real? void?)
;     #:recovery-slot-ref (-> (or/c #f (integer-in 0 2))) #:render-error (-> any/c void?) #:scene-ref
;     (-> (or/c 'title 'fight 'bonus 'bomb 'highscores)) #:score-assets-ref (-> (or/c #f
;     highscore-bank?)) #:score-displaced?-ref (-> boolean?) #:score-error-ref (-> (or/c #f string?))
;     #:score-origin-ref (-> (or/c 'manual 'campaign 'attract)) #:score-session-ref (-> (or/c #f
;     highscore-session?)) #:setup-ref (-> (or/c #f player-setup?)) #:sounds?-ref (-> boolean?)
;     #:title-content-height (-> exact-positive-integer?) #:title-ref (-> (or/c #f title-state?))
;     #:title-scene? (-> boolean?) #:title-start-ms-set! (-> (or/c #f real?) void?) #:trace-state-ref
;     (-> (or/c #f tracer?)) #:trace-title-span! (-> symbol? real? real? void?) #:view-ref (-> (or/c
;     #f (is-a?/c canvas%))) #:visible-christmas (-> (or/c #f christmas-renderer?)) -> game-presenter?
;   Builds scene composition and resource operations; load-game-art! acquires shared artwork.
(define (make-game-presenter #:inspect-frame inspect-frame
                             #:renderer renderer
                             #:assigned-source-name assigned-source-name
                             #:bomb-current-ref bomb-current-ref
                             #:bomb-scene? bomb-scene?
                             #:bonus-scene? bonus-scene?
                             #:callback-rate-ref callback-rate-ref
                             #:campaign-ref campaign-ref
                             #:christmas-art-ref christmas-art-ref
                             #:christmas-ref christmas-ref
                             #:closed?-ref closed?-ref
                             #:controller-action-available? controller-action-available?
                             #:controller-disconnected?-ref controller-disconnected?-ref
                             #:draw-courtyard! draw-courtyard!
                             #:draw-scene draw-scene
                             #:failed?-ref failed?-ref
                             #:fight-error-ref fight-error-ref
                             #:fight-pause-phase?-ref fight-pause-phase?-ref
                             #:fight-ref fight-ref
                             #:fight-scene? fight-scene?
                             #:fps-control-ref fps-control-ref
                             #:highscore-scene? highscore-scene?
                             #:mark-fight-error! mark-fight-error!
                             #:match-sources-ref match-sources-ref
                             #:missing-match-slots missing-match-slots
                             #:pad-ref pad-ref
                             #:paused?-ref paused?-ref
                             #:player-count-ref player-count-ref
                             #:practice-bomb? practice-bomb?
                             #:record-render! record-render!
                             #:recovery-slot-ref recovery-slot-ref
                             #:render-error render-error
                             #:scene-ref scene-ref
                             #:score-assets-ref score-assets-ref
                             #:score-displaced?-ref score-displaced?-ref
                             #:score-error-ref score-error-ref
                             #:score-origin-ref score-origin-ref
                             #:score-session-ref score-session-ref
                             #:setup-ref setup-ref
                             #:sounds?-ref sounds?-ref
                             #:title-content-height title-content-height
                             #:title-ref title-ref
                             #:title-scene? title-scene?
                             #:title-start-ms-set! title-start-ms-set!
                             #:trace-state-ref trace-state-ref
                             #:trace-title-span! trace-title-span!
                             #:view-ref view-ref
                             #:visible-christmas visible-christmas)

  ; gpu? : boolean?
  ;   The flag selecting GPU presentation instead of raster presentation.
  (define gpu?
    (if (eq? renderer 'auto)
        (eq? (system-type 'os) 'macosx)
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
    (when (and (view-ref) (not (closed?-ref)) (not (failed?-ref)))
      (when (trace-state-ref)
        (define moment (current-inexact-milliseconds))
        (trace-gui-span! (trace-state-ref) 'request-render moment moment))
      (if gpu?
          (send (view-ref) request-gpu-render)
          (send (view-ref) refresh))))

  ; close-title-presentation! : -> void?
  ;   Cancels title-start timing and releases title drawing resources and its raster surface.
  (define (close-title-presentation!)
    (title-start-ms-set! #f)
    (when title-renderer
      (title-renderer-close! title-renderer))
    (when raster-title
      (skia-close! raster-title)
      (set! raster-title #f)))

  ; active-fps-visible? : -> boolean?
  ;   Reads the FPS toggle associated with the current title, campaign or practice scene.
  (define (active-fps-visible?)
    (cond
      [(title-scene?) title-fps-visible?]
      [(or (campaign-ref) (fight-scene?) (bomb-scene?) (highscore-scene?)) fight-fps-visible?]
      [else fps-visible?]))

  ; set-fps-visible! : boolean? -> void?
  ;   Updates the current scene’s FPS toggle, synchronizes its checkbox and requests a repaint.
  (define (set-fps-visible! enabled?)
    (cond
      [(title-scene?) (set! title-fps-visible? enabled?)]
      [(or (campaign-ref) (fight-scene?) (bomb-scene?) (highscore-scene?))
       (set! fight-fps-visible? enabled?)]
      [else (set! fps-visible? enabled?)])
    (when (fps-control-ref)
      (send (fps-control-ref) set-value enabled?))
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
    (draw-image-rect! canvas
                      snapshot
                      (* ox backing-x)
                      (* oy backing-y)
                      (* scene-width scale backing-x)
                      (* scene-height scale backing-y)
                      #:sampling 'nearest))

  ; draw-title-scene : canvas? image? [(or/c #f gpu-context?)] -> void?
  ;   Draws the animated title, help or player setup, optional snow and music credits, and the
  ;   selected overlays.
  (define (draw-title-scene canvas font [context #f])
    (define im
      (title-renderer-image! title-renderer
                             (title-ref)
                             context
                             #:trace (and (trace-state-ref) trace-title-span!)))
    (canvas-clear! canvas "#111822")
    (draw-image-rect! canvas im 0 0 scene-width scene-height #:sampling 'nearest)
    (define (text label x y)
      (draw-retail-text canvas font label x y))
    (define holiday (visible-christmas))
    (define snapshot (christmas-snapshot (christmas-ref)))
    (when holiday
      (draw-christmas-snow! canvas
                            holiday
                            (christmas-view-weather-tick snapshot)
                            context
                            #:background?
                            (lambda (x y) (title-renderer-empty-background? title-renderer x y))))
    (draw-title-help! canvas
                      (title-ref)
                      (lambda (label x y paint)
                        (draw-retail-text canvas font label x y #:paint paint))
                      #:show? (not (setup-ref)))
    (define notice (and (not (setup-ref)) (christmas-view-notice snapshot)))
    (when notice
      (define width (* 8 (string-length notice)))
      (define left (quotient (- scene-width width) 2))
      (with-skia ([paint (make-paint #:color "#111822")])
                 (draw-rect! canvas (- left 4) 187 (+ width 8) 12 paint))
      (text notice left 189))
    (if (setup-ref)
        (draw-player-setup! canvas text (setup-ref) assigned-source-name (controller-state (pad-ref)))
        (draw-player-selector! text
                               (player-count-ref)
                               (controller-action-available? pad-profile-start)
                               (controller-action-available? pad-profile-select)))
    (when holiday
      (for ([line (in-list '("MUSIC FROM XMAS LEMMINGS" "ANDY WHYTE AND TOBY VAN DER PEER"))]
            [y (in-naturals)])
        (define left (quotient (- scene-width (* 8 (string-length line))) 2))
        (text line left (+ title-height 2 (* 8 y)))))
    (when title-fps-visible?
      (draw-retail-text canvas
                        font
                        (format "~a FPS" (inexact->exact (round (callback-rate-ref))))
                        4
                        4)))

  ; paused-frame : fight-display? -> fight-display?
  ;   Builds the current paused presentation without advancing model state.
  (define (paused-frame frame)
    (if (paused?-ref)
        (struct-copy fight-display
                     frame
                     [hud
                      (struct-copy fight-hud
                                   (fight-display-hud frame)
                                   [master (if (fight-pause-phase?-ref) 16 0)])])
        frame))

  ; draw-highscores-scene : canvas? art-set? (or/c #f gpu-context?) -> void?
  ;   Draws the courtyard and score presentation, including storage-status messages, seasonal hats and
  ;   optional FPS.
  (define (draw-highscores-scene canvas art context)
    (define font (art-set-font art))
    (define holiday (visible-christmas))
    (define (center text y)
      (draw-retail-text canvas font text (quotient (- 320 (* 8 (string-length text))) 2) y))
    (with-canvas-state
     canvas
     (canvas-clip-rect! canvas 0 0 scene-width scene-height)
     (draw-courtyard! canvas art context holiday)
     (cond
       [(score-session-ref)
        (define score-view (highscore-presented-view (score-session-ref)))
        (define frame
          (if (and (paused?-ref) (eq? (score-origin-ref) 'attract))
              (struct-copy highscore-view
                           score-view
                           [frame (paused-frame (highscore-view-frame score-view))])
              score-view))
        (define im
          (highscore-renderer-image! fight-renderer
                                     (score-assets-ref)
                                     frame
                                     (paused?-ref)
                                     context
                                     #:hats (and holiday (christmas-renderer-hats holiday))))
        (draw-image-rect! canvas im 0 0 scene-width scene-height #:sampling 'nearest)
        (cond
          [(score-error-ref) (center "SCORES FILE ERROR" 102)]
          [(score-displaced?-ref) (center "SCORE BELOW TOP 50" 102)])]
       [else (center (if (score-error-ref) "SCORES UNAVAILABLE" "LOADING SCORES") 94)])
     (when fight-fps-visible?
       (draw-retail-text canvas
                         font
                         (format "~a FPS" (inexact->exact (round (callback-rate-ref))))
                         4
                         18))))

  ; draw-fight-scene : canvas? art-set? [(or/c #f gpu-context?)] -> void?
  ;   Draws the courtyard and current fight snapshot, or a recoverable campaign-error message.
  (define (draw-fight-scene canvas art [context #f])
    (define font (art-set-font art))
    (define holiday (visible-christmas))
    (define (center text y)
      (draw-retail-text canvas font text (quotient (- 320 (* 8 (string-length text))) 2) y))
    (with-canvas-state
     canvas
     (canvas-clip-rect! canvas 0 0 scene-width scene-height)
     (draw-courtyard! canvas art context holiday)
     (cond
       [(fight-error-ref)
        (center "CAMPAIGN STOPPED" 86)
        (center "R RETRY   ESC TITLE" 102)]
       [else
        (define snapshot (paused-frame (fight-presented-frame (fight-ref))))
        (define hud (fight-display-hud snapshot))
        (define im
          (fight-renderer-image! fight-renderer
                                 snapshot
                                 (paused?-ref)
                                 context
                                 #:hats (and holiday (christmas-renderer-hats holiday))))
        (draw-image-rect! canvas im 0 0 scene-width scene-height #:sampling 'nearest)
        (when (eq? (fight-hud-phase hud) 'finished)
          (center (format "FINAL SCORE ~a" (bcd->integer (car (fight-hud-scores hud)))) 86)
          (center "R RESTART   ESC TITLE" 102))
        (when fight-fps-visible?
          (draw-retail-text canvas
                            font
                            (format "~a FPS" (inexact->exact (round (callback-rate-ref))))
                            4
                            18))])))

  ; bomb-practice-score-bcd : exact-nonnegative-integer? -> (integer-in 0 #x999999)
  ;   Packs six decimal score digits into the HUD’s hexadecimal BCD representation.
  (define (bomb-practice-score-bcd points)
    (for/fold ([out 0]
               [remaining points]
               #:result out)
              ([digit (in-range 6)])
      (values (bitwise-ior out (arithmetic-shift (remainder remaining 10) (* digit 4)))
              (quotient remaining 10))))

  ; draw-bomb-scene : canvas? art-set? [(or/c #f gpu-context?)] -> void?
  ;   Draws the bomb session with campaign or practice scores and any practice result message.
  (define (draw-bomb-scene canvas art [context #f])
    (define s (bomb-current-ref))
    (define holiday (visible-christmas))
    (with-canvas-state
     canvas
     (canvas-clip-rect! canvas 0 0 scene-width scene-height)
     (draw-courtyard! canvas art context holiday)
     (cond
       [(or (fight-error-ref) (not s))
        (draw-retail-text canvas (art-set-font art) "BOMB BONUS STOPPED" 80 86)
        (draw-retail-text canvas (art-set-font art) "R RETRY  ESC TITLE" 76 102)]
       [else
        (define hud
          (if (campaign-ref)
              (fight-display-hud (fight-presented-frame (fight-ref)))
              (fight-hud 'bonus
                         (bomb-session-master s)
                         1
                         1
                         0
                         '(1 0 0)
                         '(0 0 0)
                         (list (bomb-practice-score-bcd (bomb-session-points s)) 0 0)
                         '(0 0 0)
                         '(#x888 #x888))))
        (define round-number
          (if (campaign-ref)
              (campaign-round-number (campaign-ref))
              1))
        (define im
          (bomb-renderer-image! bomb-renderer
                                s
                                hud
                                round-number
                                (paused?-ref)
                                context
                                #:hats (and holiday (christmas-renderer-hats holiday))))
        (draw-image-rect! canvas im 0 0 scene-width scene-height #:sampling 'nearest)
        (when (and (practice-bomb?) (bomb-finished? s))
          (define result (bomb-session-result s))
          (draw-retail-text
           canvas
           (art-set-font art)
           (if (eq? (bomb-turn-summary-outcome result) 'success) "BOMB BONUS CLEAR" "BOMB BONUS OVER")
           88
           82)
          (draw-retail-text canvas (art-set-font art) "R RESTART  ESC TITLE" 76 98))
        (when fight-fps-visible?
          (draw-retail-text canvas
                            (art-set-font art)
                            (format "~a FPS" (inexact->exact (round (callback-rate-ref))))
                            4
                            18))])))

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
      (when raster-title
        (skia-close! raster-title))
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
    (dynamic-wind void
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
      [(or (fight-scene?) (campaign-ref))
       (with-handlers ([exn:fail? mark-fight-error!])
         (if (or (fight-error-ref) (fight-scene?))
             (draw-fight-scene canvas art context)
             (draw-scene canvas art context)))]
      [else (draw-scene canvas art context)])
    ;; Both renderers composite this after the cached game image, so a hotplug
    ;; can update the notice even when no model frame has changed.
    (when (and (match-sources-ref)
               (or (and (bonus-scene?) (eq? (campaign-phase (campaign-ref)) 'bonus-intro))
                   (and (bomb-scene?) (eq? (campaign-phase (campaign-ref)) 'intro))))
      (draw-bonus-participant! canvas
                               (lambda (label x y)
                                 (draw-retail-text canvas (art-set-font art) label x y))
                               (campaign-participant (campaign-ref))))
    (cond
      [(and (paused?-ref) (recovery-slot-ref))
       (draw-player-recovery! canvas
                              (lambda (label x y)
                                (draw-retail-text canvas (art-set-font art) label x y))
                              (missing-match-slots)
                              (recovery-slot-ref)
                              (not (source-slot (match-sources-ref) 'keyboard)))]
      [(and (paused?-ref) (controller-disconnected?-ref))
       (define font (art-set-font art))
       (draw-rect! canvas 56 78 208 34 (make-paint #:color "#111822"))
       (draw-retail-text canvas font "CONTROLLER DISCONNECTED" 68 83)
       (define hint
         (if (controller-action-available? pad-profile-start) "START OR P RESUME" "P RESUME"))
       (draw-retail-text canvas
                         font
                         hint
                         (quotient (- scene-width (* 8 (string-length hint))) 2)
                         98)]))

  ; inspect-current-frame! : (or/c #f gpu-context?) -> void?
  ;   Calls the optional test probe while the render callback still owns its readable surface.
  (define (inspect-current-frame! context)
    (when inspect-frame
      ;; Keep readback out of the regular timer and render measurements.
      ;; A probe may call read-pixels while the render callback owns the surface.
      (define read-pixels
        (cond
          [context (and (not (title-scene?)) (lambda () (gpu-surface->rgba-bytes gpu-scene)))]
          [else
           (lambda ()
             (with-skia ([im (surface-snapshot (if (title-scene?) raster-title raster-scene))])
                        (image->rgba-bytes im)))]))
      (inspect-frame (scene-ref)
                     (christmas-snapshot (christmas-ref))
                     (sounds?-ref)
                     (and (fight-ref) (fight-pause-active? (fight-ref)))
                     read-pixels)))

  ; paint-raster : (is-a?/c canvas%) (is-a?/c dc<%>) -> void?
  ;   Renders the active scene to raster surfaces, presents it at window size and records frame timing
  ;   and optional inspection data.
  (define (paint-raster widget dc)
    (with-handlers ([exn:fail? render-error])
      (unless (or (closed?-ref) (failed?-ref))
        (define-values (width height) (send widget get-client-size))
        (when (and (positive? width) (positive? height))
          (define trace-start (and (trace-state-ref) (current-inexact-milliseconds)))
          (define started (current-inexact-monotonic-milliseconds))
          (cond
            [(title-scene?) (present-title-raster dc width height)]
            [(or (fight-scene?) (bomb-scene?) (highscore-scene?) (campaign-ref))
             (draw-live-scene (surface-canvas raster-scene) cpu-art)
             (present-logical-bitmap dc (surface->bitmap raster-scene) width height scene-height)]
            [else
             ;; Recycle the existing bonus presentation surface until resize.
             (unless (equal? raster-present-size (cons width height))
               (when raster-present
                 (skia-close! raster-present))
               (set! raster-present (make-surface width height))
               (set! raster-present-size (cons width height)))
             (draw-live-scene (surface-canvas raster-scene) cpu-art)
             (with-skia ([snap (surface-snapshot raster-scene)])
                        (present-scene (surface-canvas raster-present) snap width height 1 1))
             (send dc draw-bitmap (surface->bitmap raster-present) 0 0)])
          (record-render! started)
          (when (trace-state-ref)
            (trace-gui-span! (trace-state-ref)
                             'render-raster
                             trace-start
                             (current-inexact-milliseconds)))
          (inspect-current-frame! #f)))))

  ; render-gpu : gpu-frame? -> void?
  ;   This callback runs with the presenter's GPU context active.
  (define (render-gpu frame)
    ;; This callback runs with the presenter's GPU context active. Nothing
    ;; ever reads GPU pixels back to the CPU during normal gameplay.
    (unless (or (closed?-ref) (failed?-ref))
      (define trace-start (and (trace-state-ref) (current-inexact-milliseconds)))
      (define started (current-inexact-monotonic-milliseconds))
      (define context (gpu-frame-context frame))
      (when (and gpu-art (not (eq? context (skia-resource-gpu-context (art-set-font gpu-art)))))
        (when title-renderer
          (title-renderer-close! title-renderer))
        (when fight-renderer
          (fight-renderer-close! fight-renderer))
        (when bomb-renderer
          (bomb-renderer-close! bomb-renderer))
        (when (christmas-art-ref)
          (christmas-renderer-close-gpu! (christmas-art-ref)))
        (when gpu-scene
          (skia-close! gpu-scene)
          (set! gpu-scene #f))
        (close-art-set! gpu-art)
        (set! gpu-art #f))
      (unless gpu-art
        (set! gpu-art (upload-art-set context cpu-art)))
      (define canvas (gpu-frame-canvas frame))
      (define width (gpu-frame-logical-width frame))
      (define height (gpu-frame-logical-height frame))
      (define sx (gpu-frame-scale-x frame))
      (define sy (gpu-frame-scale-y frame))
      (cond
        [(title-scene?) (present-title-gpu canvas (art-set-font gpu-art) width height sx sy context)]
        [else
         (unless gpu-scene
           (set! gpu-scene (make-gpu-surface context scene-width scene-height)))
         (define logical-canvas (surface-canvas gpu-scene))
         (draw-live-scene logical-canvas gpu-art context)
         (with-skia ([snap (gpu-surface-snapshot gpu-scene)])
                    (present-scene canvas snap width height sx sy))])
      (record-render! started)
      (when (trace-state-ref)
        (trace-gui-span! (trace-state-ref) 'render-gpu trace-start (current-inexact-milliseconds)))
      (inspect-current-frame! context)))

  ; load-game-art! : -> void?
  ;   Loads courtyard/font/effect art and allocates the native scene surface when raster rendering is
  ;   selected.
  (define (load-game-art!)
    (set! cpu-art (load-art-set (append '(24 34 35 58) reaction-pose-ids)))
    (set! raster-scene (and (not gpu?) (make-surface scene-width scene-height))))

  ; gpu?-ref : -> boolean?
  ;   Returns the flag selecting GPU presentation instead of raster presentation.
  (define (gpu?-ref)
    gpu?)

  ; cpu-art-ref : -> (or/c #f art-set?)
  ;   Returns the courtyard, font and sprite images loaded for raster rendering.
  (define (cpu-art-ref)
    cpu-art)

  ; current-scale-ref : -> (and/c real? (>/c 0))
  ;   Returns the current logical-scene-to-window scale used by presentation diagnostics.
  (define (current-scale-ref)
    current-scale)

  ; title-renderer-set! : (or/c #f title-renderer?) -> void?
  ;   Replaces the cached logo, particle and title-panel drawing resources.
  (define (title-renderer-set! value)
    (set! title-renderer value))

  ; fight-renderer-ref : -> (or/c #f fight-renderer?)
  ;   Returns the cached fighter drawing resources shared by fights and score presentations.
  (define (fight-renderer-ref)
    fight-renderer)

  ; fight-renderer-set! : (or/c #f fight-renderer?) -> void?
  ;   Replaces the cached fighter drawing resources shared by fights and score presentations.
  (define (fight-renderer-set! value)
    (set! fight-renderer value))

  ; bomb-renderer-ref : -> (or/c #f bomb-renderer?)
  ;   Returns the cached bomb sprites and drawing resources.
  (define (bomb-renderer-ref)
    bomb-renderer)

  ; bomb-renderer-set! : (or/c #f bomb-renderer?) -> void?
  ;   Replaces the cached bomb sprites and drawing resources.
  (define (bomb-renderer-set! value)
    (set! bomb-renderer value))

  ; fight-fps-visible?-ref : -> boolean?
  ;   Returns the flag enabling the FPS overlay on fight scenes.
  (define (fight-fps-visible?-ref)
    fight-fps-visible?)

  ; fps-visible?-ref : -> boolean?
  ;   Returns the flag enabling the FPS overlay outside fight scenes.
  (define (fps-visible?-ref)
    fps-visible?)

  ; close-scene-renderers! : -> void?
  ;   Retires title/fight/bomb renderer images before the shared surfaces and GPU context close.
  (define (close-scene-renderers!)
    (when title-renderer
      (title-renderer-close! title-renderer))
    (when fight-renderer
      (fight-renderer-close! fight-renderer))
    (when bomb-renderer
      (bomb-renderer-close! bomb-renderer)))

  ; close-presentation-surfaces! : -> void?
  ;   Closes owned GPU/CPU surfaces and shared art, clearing surface references after release.
  (define (close-presentation-surfaces!)
    (when gpu-scene
      (skia-close! gpu-scene)
      (set! gpu-scene #f))
    (when gpu-art
      (close-art-set! gpu-art)
      (set! gpu-art #f))
    (when raster-title
      (skia-close! raster-title)
      (set! raster-title #f))
    (when raster-present
      (skia-close! raster-present)
      (set! raster-present #f))
    (when raster-scene
      (skia-close! raster-scene)
      (set! raster-scene #f))
    (close-art-set! cpu-art))

  (game-presenter close-scene-renderers!
                  close-presentation-surfaces!
                  active-fps-visible?
                  bomb-renderer-ref
                  bomb-renderer-set!
                  close-title-presentation!
                  cpu-art-ref
                  current-scale-ref
                  fight-fps-visible?-ref
                  fight-renderer-ref
                  fight-renderer-set!
                  fps-visible?-ref
                  gpu?-ref
                  load-game-art!
                  paint-raster
                  paused-frame
                  render-gpu
                  request-frame!
                  set-fps-visible!
                  title-renderer-set!
                  toggle-fps-visible!))
