#lang racket

;;; Bonus / Ball / Render
;; Draws the ball bonus, its fighter and shield, HUD and opt-in diagnostics.
(require "shadows.rkt")

(require (except-in skia make-font)
         "../../christmas/render.rkt"
         "../../fight/render.rkt"
         "../../campaign/session.rkt"
         "world.rkt"
         "score.rkt"
         "session.rkt"
         "shield.rkt"
         "../../graphics/shadows.rkt")
(require racket/unit
         "../../graphics/font.rkt"
         "../../graphics/assets.rkt"
         "../../graphics/drawing.rkt"
         "../../graphics/geometry.rkt"
         "../../app/interfaces.rkt"
         "../../app/state-link.rkt")

(provide ball-render@)

; ball-render@ : unit?
;   Owns ball render state and callbacks for one application instance.
(define-unit ball-render@
  (import configuration^ pause^ presenter^ scenery^ scenery-render^ scenes^ theme^ timing^ window^)
  (export ball-render^)

  ; background-animations? : syntax
  ;   Reads and writes background animations through its owning component; introduces no copied
  ;   state.
  (define-state-link background-animations? background-animations?-ref background-animations?-set!)

  ; callback-rate : syntax
  ;   Reads and writes callback rate through its owning component; introduces no copied state.
  (define-state-link callback-rate callback-rate-ref callback-rate-set!)

  ; campaign : syntax
  ;   Reads and writes campaign through its owning component; introduces no copied state.
  (define-state-link campaign campaign-ref campaign-set!)

  ; fight-fps-visible? : syntax
  ;   Reads and writes fight fps visible through its owning component; introduces no copied state.
  (define-state-link fight-fps-visible? fight-fps-visible?-ref fight-fps-visible?-set!)

  ; fight-renderer : syntax
  ;   Reads and writes fight renderer through its owning component; introduces no copied state.
  (define-state-link fight-renderer fight-renderer-ref fight-renderer-set!)

  ; fps-visible? : syntax
  ;   Reads and writes fps visible through its owning component; introduces no copied state.
  (define-state-link fps-visible? fps-visible?-ref fps-visible?-set!)

  ; paused? : syntax
  ;   Reads and writes paused through its owning component; introduces no copied state.
  (define-state-link paused? paused?-ref paused?-set!)

  ; progress : syntax
  ;   Reads and writes progress through its owning component; introduces no copied state.
  (define-state-link progress progress-ref progress-set!)

  ; scene : syntax
  ;   Reads and writes scene through its owning component; introduces no copied state.
  (define-state-link scene scene-ref scene-set!)

  ; scenery? : syntax
  ;   Reads and writes scenery through its owning component; introduces no copied state.
  (define-state-link scenery? scenery?-ref scenery?-set!)

  ; selected-slot : syntax
  ;   Reads and writes selected slot through its owning component; introduces no copied state.
  (define-state-link selected-slot selected-slot-ref selected-slot-set!)

  ; selection-box? : syntax
  ;   Reads and writes selection box through its owning component; introduces no copied state.
  (define-state-link selection-box? selection-box?-ref selection-box?-set!)

  ; session : syntax
  ;   Reads and writes session through its owning component; introduces no copied state.
  (define-state-link session session-ref session-set!)

  ; simulation : syntax
  ;   Reads and writes simulation through its owning component; introduces no copied state.
  (define-state-link simulation simulation-ref simulation-set!)

  ; view : syntax
  ;   Reads and writes view through its owning component; introduces no copied state.
  (define-state-link view view-ref view-set!)

  ; draw-scene : any/c any/c [any/c] -> any/c
  ;   Every scene is rendered at the Amiga's native 320x200 resolution.
  (define (draw-scene canvas art [context #f])
    ;; Every scene is rendered at the Amiga's native 320x200 resolution.
    ;; Scaling and letterboxing belong only to present-scene below.
    (define holiday (visible-christmas))
    (define font-atlas (art-set-font art))
    (define shield-images (art-set-shields art))
    (define fighter-images (art-set-fighters art))
    (define active (world-snapshot simulation))
    (define selected (vector-ref (world-balls simulation) selected-slot))
    (define show-defender?
      (or (not campaign) (not (eq? (campaign-phase campaign) 'bonus-cleanup))))
    (define fighter (and show-defender? (bonus-fighter session)))
    (define shield (and show-defender? (bonus-shield session)))
    (define fighter-x (and fighter (fighter-placement-x fighter)))
    (define fighter-y (and fighter (fighter-placement-y fighter)))
    (canvas-clear! canvas "#111822")
    ;; Retail shadows set bitplane 0 rather than using alpha. At normal
    ;; start-up the late Copper COLOR15 is $333, the dominant shadow colour
    ;; over the colour-14 ($666) floor. The geometry, height selection and
    ;; one-bit edge filter are exact. The RGBA backdrop approximates other
    ;; indexed transitions (notably $888 -> black).
    (with-skia ([shadow (make-paint #:color "#333333")]
                [outline (make-paint #:color "#FFED91"
                                     #:style 'stroke #:stroke-width 0.8)])
      (with-canvas-state canvas
        (canvas-clip-rect! canvas 0 0 scene-width scene-height)
        (when scenery?
          (draw-courtyard! canvas art context holiday #:animate? background-animations?))
        ;; $AF7E/$B00A: paint the current pose's eight one-bit floor rows,
        ;; then apply the original outward lower-edge deformation.  $C164
        ;; separately projects each live ball onto those same ground rows.
        ;; A complete Skia frame is redrawn from scratch, so unlike the Amiga
        ;; bitplane path there is no previous-shadow restoration step here.
        (when fighter
          (draw-shadow-runs
           canvas
           (fighter-floor-shadow-runs (fighter-placement-pose fighter)
                                      (fighter-placement-mirrored? fighter)
                                      fighter-x)
           shadow))
        (for ([ball (in-vector (world-balls simulation))] #:when ball)
          (draw-shadow-runs
           canvas
           (ball-floor-shadow-runs (raw-fixed-integer (ball-x ball))
                                   (raw-fixed-integer (ball-y ball)))
           shadow))
        ;; The original $C530 table chooses the man's fighter pose; $C51B
        ;; and $683 select x origin and mirrored/normal drawing respectively.
        ;; The screen-x helper includes the original blitter's -4-byte
        ;; (-32-pixel) destination correction. Keeping full 80x100 PNGs
        ;; preserves the local transparent padding in both orientations.
        (cond [campaign
               (define im (fight-renderer-image! fight-renderer (paused-frame
                                                                 (campaign-view campaign))
                                                 paused? context
                                                 #:hats (and holiday
                                                             (christmas-renderer-hats holiday))))
               (draw-image-rect canvas im 0 0 scene-width scene-height #:sampling 'nearest)]
              [else
               (define fighter-image (hash-ref fighter-images (fighter-placement-pose fighter)))
               (if (fighter-placement-mirrored? fighter)
                   (with-canvas-state canvas
                     (canvas-translate! canvas (+ fighter-x 80) fighter-y)
                     (canvas-scale! canvas -1 1)
                     (draw-image-rect canvas fighter-image 0 0 80 100 #:sampling 'nearest))
                   (draw-image-rect canvas fighter-image fighter-x fighter-y 80 100
                                    #:sampling 'nearest))
               (when holiday
                 (draw-christmas-hat! canvas holiday (fighter-placement-pose fighter)
                                      fighter-x fighter-y (fighter-placement-mirrored?
                                                           fighter) context))])
        (unless (null? active)
          (draw-atlas canvas (if holiday (christmas-bauble-image holiday context)
                                 (art-set-atlas art))
                      (for/list ([item (in-list active)])
                        (make-atlas-transform (hash-ref item 'x) (hash-ref item 'y)))
                      (for/list ([item (in-list active)])
                        (list (* 16 (hash-ref item 'phase))
                              (* 11 (hash-ref item 'sprite)) 16 11))
                      #:sampling 'nearest))
        (when shield
          (define view (shield-placement-view shield))
          (draw-image-rect canvas (vector-ref shield-images view)
                           (shield-placement-x shield) (shield-placement-y shield)
                           (if (= view 1) 28 4) 23 #:sampling 'nearest))
        (when (and selection-box? selected)
          (draw-rect canvas (- (ball-screen-x selected) 2)
                     (- (ball-screen-y selected) 2) 20 15 outline))
        (cond [campaign
               (when fight-fps-visible?
                 (draw-retail-text canvas font-atlas
                                   (format "~a FPS" (inexact->exact (round
                                                                     callback-rate))) 4 18))]
              [else
               (draw-retail-text
                canvas font-atlas
                (cond [(and (world-hit? simulation) (bonus-finished? session)) "BONUS OVER - R"]
                      [(bonus-score-survival-awarded? progress) "SURVIVED +5000"]
                      [else "IK+"])
                8 4)
               (when fps-visible?
                 (draw-retail-text canvas font-atlas
                                   (format "FPS ~a" (inexact->exact (round callback-rate)))
                                   160 4))
               (draw-retail-text canvas font-atlas
                                 (format "SCORE ~a" (bonus-score-points progress))
                                 232 4)])))))
