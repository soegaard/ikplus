#lang racket

;;; App / Presenter
;; Composites logical frames and presents them through raster or GPU surfaces.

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
;   Owns presenter state and callbacks for one application instance.
(define-unit presenter@
  (import configuration^ audio^ ball-render^ diagnostics^ input^ lifecycle^ pause^
          scenery-render^ scenes^ scores^ service^ theme^ timing^ trace^ window^)
  (export presenter^)

  ; attract : syntax
  ;   Reads and writes attract through its owning component; introduces no copied state.
  (define-state-link attract attract-ref attract-set!)

  ; bomb-current : syntax
  ;   Reads and writes bomb current through its owning component; introduces no copied state.
  (define-state-link bomb-current bomb-current-ref bomb-current-set!)

  ; callback-rate : syntax
  ;   Reads and writes callback rate through its owning component; introduces no copied state.
  (define-state-link callback-rate callback-rate-ref callback-rate-set!)

  ; campaign : syntax
  ;   Reads and writes campaign through its owning component; introduces no copied state.
  (define-state-link campaign campaign-ref campaign-set!)

  ; christmas : syntax
  ;   Reads and writes christmas through its owning component; introduces no copied state.
  (define-state-link christmas christmas-ref christmas-set!)

  ; christmas-art : syntax
  ;   Reads and writes christmas art through its owning component; introduces no copied state.
  (define-state-link christmas-art christmas-art-ref christmas-art-set!)

  ; closed? : syntax
  ;   Reads and writes closed through its owning component; introduces no copied state.
  (define-state-link closed? closed?-ref closed?-set!)

  ; controller-disconnected? : syntax
  ;   Reads and writes controller disconnected through its owning component; introduces no copied
  ;   state.
  (define-state-link controller-disconnected? controller-disconnected?-ref
    controller-disconnected?-set!)

  ; failed? : syntax
  ;   Reads and writes failed through its owning component; introduces no copied state.
  (define-state-link failed? failed?-ref failed?-set!)

  ; fight : syntax
  ;   Reads and writes fight through its owning component; introduces no copied state.
  (define-state-link fight fight-ref fight-set!)

  ; fight-error : syntax
  ;   Reads and writes fight error through its owning component; introduces no copied state.
  (define-state-link fight-error fight-error-ref fight-error-set!)

  ; fight-pause-phase? : syntax
  ;   Reads and writes fight pause phase through its owning component; introduces no copied state.
  (define-state-link fight-pause-phase? fight-pause-phase?-ref fight-pause-phase?-set!)

  ; fps-control : syntax
  ;   Reads and writes fps control through its owning component; introduces no copied state.
  (define-state-link fps-control fps-control-ref fps-control-set!)

  ; match-sources : syntax
  ;   Reads and writes match sources through its owning component; introduces no copied state.
  (define-state-link match-sources match-sources-ref match-sources-set!)

  ; pad : syntax
  ;   Reads and writes pad through its owning component; introduces no copied state.
  (define-state-link pad pad-ref pad-set!)

  ; paused? : syntax
  ;   Reads and writes paused through its owning component; introduces no copied state.
  (define-state-link paused? paused?-ref paused?-set!)

  ; player-count : syntax
  ;   Reads and writes player count through its owning component; introduces no copied state.
  (define-state-link player-count player-count-ref player-count-set!)

  ; recovery-slot : syntax
  ;   Reads and writes recovery slot through its owning component; introduces no copied state.
  (define-state-link recovery-slot recovery-slot-ref recovery-slot-set!)

  ; scene : syntax
  ;   Reads and writes scene through its owning component; introduces no copied state.
  (define-state-link scene scene-ref scene-set!)

  ; score-assets : syntax
  ;   Reads and writes score assets through its owning component; introduces no copied state.
  (define-state-link score-assets score-assets-ref score-assets-set!)

  ; score-displaced? : syntax
  ;   Reads and writes score displaced through its owning component; introduces no copied state.
  (define-state-link score-displaced? score-displaced?-ref score-displaced?-set!)

  ; score-error : syntax
  ;   Reads and writes score error through its owning component; introduces no copied state.
  (define-state-link score-error score-error-ref score-error-set!)

  ; score-origin : syntax
  ;   Reads and writes score origin through its owning component; introduces no copied state.
  (define-state-link score-origin score-origin-ref score-origin-set!)

  ; score-session : syntax
  ;   Reads and writes score session through its owning component; introduces no copied state.
  (define-state-link score-session score-session-ref score-session-set!)

  ; setup : syntax
  ;   Reads and writes setup through its owning component; introduces no copied state.
  (define-state-link setup setup-ref setup-set!)

  ; sounds? : syntax
  ;   Reads and writes sounds through its owning component; introduces no copied state.
  (define-state-link sounds? sounds?-ref sounds?-set!)

  ; title : syntax
  ;   Reads and writes title through its owning component; introduces no copied state.
  (define-state-link title title-ref title-set!)

  ; title-start-ms : syntax
  ;   Reads and writes title start ms through its owning component; introduces no copied state.
  (define-state-link title-start-ms title-start-ms-ref title-start-ms-set!)

  ; trace-state : syntax
  ;   Reads and writes trace state through its owning component; introduces no copied state.
  (define-state-link trace-state trace-state-ref trace-state-set!)

  ; view : syntax
  ;   Reads and writes view through its owning component; introduces no copied state.
  (define-state-link view view-ref view-set!)

  ; gpu? : any/c
  ;   Holds gpu for the operations in this module.
  (define gpu? (if (eq? renderer 'auto) (eq? (system-type 'os) 'macosx)
                   (eq? renderer 'gpu)))

  ; cpu-art : any/c
  ;   Initializes cpu art before this component begins servicing events.
  (define cpu-art #f)

  ; gpu-art : any/c
  ;   Initializes gpu art before this component begins servicing events.
  (define gpu-art #f)

  ; gpu-scene : any/c
  ;   Initializes gpu scene before this component begins servicing events.
  (define gpu-scene #f)

  ; raster-scene : any/c
  ;   Initializes raster scene before this component begins servicing events.
  (define raster-scene #f)

  ; raster-title : any/c
  ;   Initializes raster title before this component begins servicing events.
  (define raster-title #f)

  ; raster-present : any/c
  ;   Initializes raster present before this component begins servicing events.
  (define raster-present #f)

  ; raster-present-size : any/c
  ;   Initializes raster present size before this component begins servicing events.
  (define raster-present-size #f)

  ; title-renderer : any/c
  ;   Initializes title renderer before this component begins servicing events.
  (define title-renderer #f)

  ; fight-renderer : any/c
  ;   Initializes fight renderer before this component begins servicing events.
  (define fight-renderer #f)

  ; bomb-renderer : any/c
  ;   Initializes bomb renderer before this component begins servicing events.
  (define bomb-renderer #f)

  ; fight-fps-visible? : any/c
  ;   Initializes fight fps visible before this component begins servicing events.
  (define fight-fps-visible? #f)

  ; fps-visible? : any/c
  ;   Initializes fps visible before this component begins servicing events.
  (define fps-visible? #t)

  ; title-fps-visible? : any/c
  ;   Initializes title fps visible before this component begins servicing events.
  (define title-fps-visible? #f)

  ; current-scale : any/c
  ;   Defines current scale in the representation used by this module.
  (define current-scale 1)

  ; request-frame! : -> void?
  ;   Applies request frame to the component-owned state.
  (define (request-frame!)
    (when (and view (not closed?) (not failed?))
      (when trace-state
        (define moment (current-inexact-milliseconds))
        (trace-gui-span! trace-state 'request-render moment moment))
      (if gpu? (send view request-gpu-render) (send view refresh))))

  ; close-title-presentation! : -> void?
  ;   Closes title presentation in the component-owned state.
  (define (close-title-presentation!)
    (set! title-start-ms #f)
    (when title-renderer (title-renderer-close! title-renderer))
    (when raster-title
      (skia-close! raster-title)
      (set! raster-title #f)))

  ; active-fps-visible? : -> any/c
  ;   Reads the FPS toggle associated with the current title, campaign or practice scene.
  (define (active-fps-visible?)
    (cond [(title-scene?) title-fps-visible?]
          [(or campaign (fight-scene?) (bomb-scene?) (highscore-scene?)) fight-fps-visible?]
          [else fps-visible?]))

  ; set-fps-visible! : boolean? -> any/c
  ;   Updates the current scene’s FPS toggle, synchronizes its checkbox and requests a repaint.
  (define (set-fps-visible! enabled?)
    (cond
      [(title-scene?) (set! title-fps-visible? enabled?)]
      [(or campaign (fight-scene?) (bomb-scene?) (highscore-scene?)) (set!
                                                                      fight-fps-visible? enabled?)]
      [else (set! fps-visible? enabled?)])
    (when fps-control (send fps-control set-value enabled?))
    (request-frame!))

  ; toggle-fps-visible! : -> any/c
  ;   Toggles fps visible in the component-owned state.
  (define (toggle-fps-visible!)
    (set-fps-visible! (not (active-fps-visible?))))

  ; present-scene : any/c any/c any/c any/c any/c any/c -> any/c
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

  ; draw-title-scene : any/c any/c [any/c] -> void?
  ;   Draws title scene for the supplied arguments.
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

  ; paused-frame : any/c -> any/c
  ;   Builds the current paused presentation without advancing model state.
  (define (paused-frame frame)
    (if paused?
        (struct-copy fight-display frame
          [hud (struct-copy fight-hud (fight-display-hud frame)
                 [master (if fight-pause-phase? 16 0)])])
        frame))

  ; draw-highscores-scene : any/c any/c any/c -> any/c
  ;   Draws highscores scene for the supplied arguments.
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

  ; draw-fight-scene : any/c any/c [any/c] -> any/c
  ;   Draws fight scene for the supplied arguments.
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

  ; bomb-practice-score-bcd : any/c -> any/c
  ;   Packs six decimal score digits into the HUD’s hexadecimal BCD representation.
  (define (bomb-practice-score-bcd points)
    (for/fold ([out 0] [remaining points] #:result out)
              ([digit (in-range 6)])
      (values (bitwise-ior out (arithmetic-shift (remainder remaining 10) (* digit 4)))
              (quotient remaining 10))))

  ; draw-bomb-scene : any/c any/c [any/c] -> any/c
  ;   Draws bomb scene for the supplied arguments.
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

  ; present-title-gpu : any/c any/c any/c any/c any/c any/c any/c -> any/c
  ;   Returns present title gpu for the supplied state or lookup arguments.
  (define (present-title-gpu canvas font width height backing-x backing-y context)
    (define-values (scale ox oy) (viewport width height (title-content-height)))
    (set! current-scale scale)
    (with-canvas-state canvas
      (canvas-translate! canvas (* ox backing-x) (* oy backing-y))
      (canvas-scale! canvas (* scale backing-x) (* scale backing-y))
      (draw-title-scene canvas font context)))

  ; present-title-raster : any/c any/c any/c -> any/c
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

  ; present-logical-bitmap : any/c any/c any/c any/c any/c -> any/c
  ;   Returns present logical bitmap for the supplied state or lookup arguments.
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

  ; draw-live-scene : any/c any/c [any/c] -> any/c
  ;   Draws live scene for the supplied arguments.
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

  ; inspect-current-frame! : any/c -> void?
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

  ; paint-raster : any/c any/c -> void?
  ;   Paints raster for the supplied arguments.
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

  ; render-gpu : any/c -> void?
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
  ;   Loads game art in the component-owned state.
  (define (load-game-art!)
    (set! cpu-art (load-art-set (append '(24 34 35 58) reaction-pose-ids)))
    (set! raster-scene (and (not gpu?) (make-surface scene-width scene-height))))

  ; gpu?-ref : -> any/c
  ;   Reads the current gpu from this component.
  (define (gpu?-ref) gpu?)

  ; gpu?-set! : any/c -> void?
  ;   Replaces this component’s gpu with the supplied value.
  (define (gpu?-set! value) (set! gpu? value))

  ; cpu-art-ref : -> any/c
  ;   Reads the current cpu art from this component.
  (define (cpu-art-ref) cpu-art)

  ; cpu-art-set! : any/c -> void?
  ;   Replaces this component’s cpu art with the supplied value.
  (define (cpu-art-set! value) (set! cpu-art value))

  ; gpu-art-ref : -> any/c
  ;   Reads the current gpu art from this component.
  (define (gpu-art-ref) gpu-art)

  ; gpu-art-set! : any/c -> void?
  ;   Replaces this component’s gpu art with the supplied value.
  (define (gpu-art-set! value) (set! gpu-art value))

  ; gpu-scene-ref : -> any/c
  ;   Reads the current gpu scene from this component.
  (define (gpu-scene-ref) gpu-scene)

  ; gpu-scene-set! : any/c -> void?
  ;   Replaces this component’s gpu scene with the supplied value.
  (define (gpu-scene-set! value) (set! gpu-scene value))

  ; raster-scene-ref : -> any/c
  ;   Reads the current raster scene from this component.
  (define (raster-scene-ref) raster-scene)

  ; raster-scene-set! : any/c -> void?
  ;   Replaces this component’s raster scene with the supplied value.
  (define (raster-scene-set! value) (set! raster-scene value))

  ; raster-title-ref : -> any/c
  ;   Reads the current raster title from this component.
  (define (raster-title-ref) raster-title)

  ; raster-title-set! : any/c -> void?
  ;   Replaces this component’s raster title with the supplied value.
  (define (raster-title-set! value) (set! raster-title value))

  ; raster-present-ref : -> any/c
  ;   Reads the current raster present from this component.
  (define (raster-present-ref) raster-present)

  ; raster-present-set! : any/c -> void?
  ;   Replaces this component’s raster present with the supplied value.
  (define (raster-present-set! value) (set! raster-present value))

  ; current-scale-ref : -> any/c
  ;   Reads the current current scale from this component.
  (define (current-scale-ref) current-scale)

  ; current-scale-set! : any/c -> void?
  ;   Replaces this component’s current scale with the supplied value.
  (define (current-scale-set! value) (set! current-scale value))

  ; title-renderer-ref : -> any/c
  ;   Reads the current title renderer from this component.
  (define (title-renderer-ref) title-renderer)

  ; title-renderer-set! : any/c -> void?
  ;   Replaces this component’s title renderer with the supplied value.
  (define (title-renderer-set! value) (set! title-renderer value))

  ; fight-renderer-ref : -> any/c
  ;   Reads the current fight renderer from this component.
  (define (fight-renderer-ref) fight-renderer)

  ; fight-renderer-set! : any/c -> void?
  ;   Replaces this component’s fight renderer with the supplied value.
  (define (fight-renderer-set! value) (set! fight-renderer value))

  ; bomb-renderer-ref : -> any/c
  ;   Reads the current bomb renderer from this component.
  (define (bomb-renderer-ref) bomb-renderer)

  ; bomb-renderer-set! : any/c -> void?
  ;   Replaces this component’s bomb renderer with the supplied value.
  (define (bomb-renderer-set! value) (set! bomb-renderer value))

  ; fight-fps-visible?-ref : -> any/c
  ;   Reads the current fight fps visible from this component.
  (define (fight-fps-visible?-ref) fight-fps-visible?)

  ; fight-fps-visible?-set! : any/c -> void?
  ;   Replaces this component’s fight fps visible with the supplied value.
  (define (fight-fps-visible?-set! value) (set! fight-fps-visible? value))

  ; fps-visible?-ref : -> any/c
  ;   Reads the current fps visible from this component.
  (define (fps-visible?-ref) fps-visible?)

  ; fps-visible?-set! : any/c -> void?
  ;   Replaces this component’s fps visible with the supplied value.
  (define (fps-visible?-set! value) (set! fps-visible? value)))
