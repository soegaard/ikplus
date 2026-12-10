#lang racket

;;; Ball Bonus / Scene Painter

;; Draws the ball bonus at the Amiga's logical 320-by-200 resolution before the application scales the
;; result. It combines scenery, fighter/shield placement, moving balls, floor shadows, HUD and
;; optional Christmas decorations and diagnostics.
;;
;; make-ball-painter accepts explicit queries and drawing callbacks from app/launch.rkt. It reads the
;; installed bonus-session, physics world and score model, plus cached artwork and rendering
;; resources. Published placements supply pixel coordinates and mirroring; projectile coordinates are
;; converted from their fixed-point representation. Diagnostic outlines and FPS information are opt-in
;; presentation layers.
;;
;; The returned ball-painter record provides draw-scene to the application presenter. Drawing consumes
;; current model values without servicing physics or input, allowing repeated CPU/GPU repaint requests
;; to show the same state consistently.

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
(require "../../graphics/font.rkt"
         "../../graphics/assets.rkt"
         "../../graphics/drawing.rkt"
         "../../graphics/geometry.rkt")

(provide make-ball-painter
         (struct-out ball-painter))

(struct ball-painter (draw-scene) #:transparent)
;; draw-scene : (->* (canvas? art-set?) ((or/c #f gpu-context?)) void?)
;;   Every scene is rendered at the Amiga's native 320x200 resolution.

; make-ball-painter : #:background-animations?-ref (-> boolean?) #:callback-rate-ref (-> real?)
;     #:campaign-ref (-> (or/c #f campaign?)) #:draw-courtyard! (->* (canvas? art-set? (or/c #f
;     gpu-context?) (or/c #f christmas-renderer?)) (#:animate? boolean?) void?)
;     #:fight-fps-visible?-ref (-> boolean?) #:fight-renderer-ref (-> (or/c #f fight-renderer?))
;     #:fps-visible?-ref (-> boolean?) #:paused-frame (-> fight-display? fight-display?) #:paused?-ref
;     (-> boolean?) #:progress-ref (-> (or/c #f bonus-score?)) #:scenery?-ref (-> boolean?)
;     #:selected-slot-ref (-> (integer-in 0 3)) #:selection-box?-ref (-> boolean?) #:session-ref (->
;     (or/c #f bonus-session?)) #:simulation-ref (-> (or/c #f world?)) #:visible-christmas (-> (or/c
;     #f christmas-renderer?)) -> ball-painter?
;   Builds the ball scene painter around current session, scenery and presentation queries.
(define (make-ball-painter #:background-animations?-ref background-animations?-ref
                           #:callback-rate-ref callback-rate-ref
                           #:campaign-ref campaign-ref
                           #:draw-courtyard! draw-courtyard!
                           #:fight-fps-visible?-ref fight-fps-visible?-ref
                           #:fight-renderer-ref fight-renderer-ref
                           #:fps-visible?-ref fps-visible?-ref
                           #:paused-frame paused-frame
                           #:paused?-ref paused?-ref
                           #:progress-ref progress-ref
                           #:scenery?-ref scenery?-ref
                           #:selected-slot-ref selected-slot-ref
                           #:selection-box?-ref selection-box?-ref
                           #:session-ref session-ref
                           #:simulation-ref simulation-ref
                           #:visible-christmas visible-christmas)

  ; draw-scene : canvas? art-set? [(or/c #f gpu-context?)] -> void?
  ;   Every scene is rendered at the Amiga's native 320x200 resolution.
  (define (draw-scene canvas art [context #f])
    ;; Every scene is rendered at the Amiga's native 320x200 resolution.
    ;; Scaling and letterboxing belong only to present-scene below.
    (define holiday (visible-christmas))
    (define font-atlas (art-set-font art))
    (define shield-images (art-set-shields art))
    (define fighter-images (art-set-fighters art))
    (define active (world-snapshot (simulation-ref)))
    (define selected (vector-ref (world-balls (simulation-ref)) (selected-slot-ref)))
    (define show-defender?
      (or (not (campaign-ref)) (not (eq? (campaign-phase (campaign-ref)) 'bonus-cleanup))))
    (define fighter (and show-defender? (bonus-fighter (session-ref))))
    (define shield (and show-defender? (bonus-shield (session-ref))))
    (define fighter-x (and fighter (fighter-placement-x fighter)))
    (define fighter-y (and fighter (fighter-placement-y fighter)))
    (canvas-clear! canvas "#111822")
    ;; Retail shadows set bitplane 0 rather than using alpha. At normal
    ;; start-up the late Copper COLOR15 is $333, the dominant shadow colour
    ;; over the colour-14 ($666) floor. The geometry, height selection and
    ;; one-bit edge filter are exact. The RGBA backdrop approximates other
    ;; indexed transitions (notably $888 -> black).
    (with-skia
     ([shadow (make-paint #:color "#333333")]
      [outline (make-paint #:color "#FFED91" #:style 'stroke #:stroke-width 0.8)])
     (with-canvas-state
      canvas
      (canvas-clip-rect! canvas 0 0 scene-width scene-height)
      (when (scenery?-ref)
        (draw-courtyard! canvas art context holiday #:animate? (background-animations?-ref)))
      ;; $AF7E/$B00A: paint the current pose's eight one-bit floor rows,
      ;; then apply the original outward lower-edge deformation.  $C164
      ;; separately projects each live ball onto those same ground rows.
      ;; A complete Skia frame is redrawn from scratch, so unlike the Amiga
      ;; bitplane path there is no previous-shadow restoration step here.
      (when fighter
        (draw-shadow-runs canvas
                          (fighter-floor-shadow-runs (fighter-placement-pose fighter)
                                                     (fighter-placement-mirrored? fighter)
                                                     fighter-x)
                          shadow))
      (for ([ball (in-vector (world-balls (simulation-ref)))]
            #:when ball)
        (draw-shadow-runs canvas
                          (ball-floor-shadow-runs (raw-fixed-integer (ball-x ball))
                                                  (raw-fixed-integer (ball-y ball)))
                          shadow))
      ;; The original $C530 table chooses the man's fighter pose; $C51B
      ;; and $683 select x origin and mirrored/normal drawing respectively.
      ;; The screen-x helper includes the original blitter's -4-byte
      ;; (-32-pixel) destination correction. Keeping full 80x100 PNGs
      ;; preserves the local transparent padding in both orientations.
      (cond
        [(campaign-ref)
         (define im
           (fight-renderer-image! (fight-renderer-ref)
                                  (paused-frame (campaign-view (campaign-ref)))
                                  (paused?-ref)
                                  context
                                  #:hats (and holiday (christmas-renderer-hats holiday))))
         (draw-image-rect! canvas im 0 0 scene-width scene-height #:sampling 'nearest)]
        [else
         (define fighter-image (hash-ref fighter-images (fighter-placement-pose fighter)))
         (if (fighter-placement-mirrored? fighter)
             (with-canvas-state canvas
                                (canvas-translate! canvas (+ fighter-x 80) fighter-y)
                                (canvas-scale! canvas -1 1)
                                (draw-image-rect! canvas fighter-image 0 0 80 100
                                                  #:sampling 'nearest))
             (draw-image-rect! canvas fighter-image fighter-x fighter-y 80 100 #:sampling 'nearest))
         (when holiday
           (draw-christmas-hat! canvas
                                holiday
                                (fighter-placement-pose fighter)
                                fighter-x
                                fighter-y
                                (fighter-placement-mirrored? fighter)
                                context))])
      (unless (null? active)
        (draw-atlas! canvas
                     (if holiday
                         (christmas-bauble-image holiday context)
                         (art-set-atlas art))
                     (for/list ([item (in-list active)])
                       (make-atlas-transform (hash-ref item 'x) (hash-ref item 'y)))
                     (for/list ([item (in-list active)])
                       (list (* 16 (hash-ref item 'phase)) (* 11 (hash-ref item 'sprite)) 16 11))
                     #:sampling 'nearest))
      (when shield
        (define view (shield-placement-view shield))
        (draw-image-rect! canvas
                          (vector-ref shield-images view)
                          (shield-placement-x shield)
                          (shield-placement-y shield)
                          (if (= view 1) 28 4)
                          23
                          #:sampling 'nearest))
      (when (and (selection-box?-ref) selected)
        (draw-rect! canvas
                    (- (ball-screen-x selected) 2)
                    (- (ball-screen-y selected) 2)
                    20
                    15
                    outline))
      (cond
        [(campaign-ref)
         (when (fight-fps-visible?-ref)
           (draw-retail-text canvas
                             font-atlas
                             (format "~a FPS" (inexact->exact (round (callback-rate-ref))))
                             4
                             18))]
        [else
         (draw-retail-text
          canvas
          font-atlas
          (cond
            [(and (world-hit? (simulation-ref)) (bonus-finished? (session-ref))) "BONUS OVER - R"]
            [(bonus-score-survival-awarded? (progress-ref)) "SURVIVED +5000"]
            [else "IK+"])
          8
          4)
         (when (fps-visible?-ref)
           (draw-retail-text canvas
                             font-atlas
                             (format "FPS ~a" (inexact->exact (round (callback-rate-ref))))
                             160
                             4))
         (draw-retail-text canvas
                           font-atlas
                           (format "SCORE ~a" (bonus-score-points (progress-ref)))
                           232
                           4)]))))
  (ball-painter draw-scene))
