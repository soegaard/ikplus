#lang racket

;;; Graphics / Shared Image Resources

;; Loads the packaged raster art used across courtyard scenes and manages corresponding GPU uploads.
;; An art-set groups ball, background, leaf/periscope, water, shield, fighter, font, ambient and foam
;; images under one lifecycle owner.
;;
;; Shield images are a left/front/right vector and fighter images are keyed by original pose ID; the
;; remaining fields are shared atlases or complete backgrounds. CPU images act as upload sources,
;; while uploaded images belong to the supplied active GPU context. Partial failure must release
;; images already acquired so a missing late asset does not leak earlier native resources.
;;
;; load-art-set creates the CPU collection, upload-art-set creates a GPU collection and
;; close-art-set! releases every image, accepting #f before successful initialization. Callers retire
;; GPU collections before their context.

(require racket/runtime-path (except-in skia make-font) skia/gpu)
(provide (struct-out art-set) close-art-set! upload-art-set load-art-set)

; atlas-path : path?
;   Original ball and special-head animation atlas.
(define-runtime-path atlas-path "../assets/balls_and_head_atlas.png")

; background-path : path?
;   Original courtyard background PNG.
(define-runtime-path background-path "../assets/game_background.png")

; background-effects-path : path?
;   Atlas containing leaves and periscope artwork.
(define-runtime-path background-effects-path "../assets/background_effects.png")

; ambient-effects-path : path?
;   Masked original fish, bird, spider, crawler and Pac-Man sprite atlas.
(define-runtime-path ambient-effects-path "../assets/retail_ambient_atlas.png")

; foam-palette-path : path?
;   Scanline-dependent palette image used to color shoreline foam.
(define-runtime-path foam-palette-path "../assets/retail_foam_palette.png")

; water-effects-path : path?
;   Atlas for sun-reflection and shoreline wave variants.
(define-runtime-path water-effects-path "../assets/retail_water_atlas.png")

; font-atlas-path : path?
;   Packaged 128-by-32 atlas of original eight-pixel HUD glyphs.
(define-runtime-path font-atlas-path "../assets/font/font_atlas_128x32.png")

; shield-left-path : path?
;   Left edge-on shield PNG used by held and dropped shield rendering.
(define-runtime-path shield-left-path "../assets/shields/side_left.png")

; shield-front-path : path?
;   Front-facing shield PNG with the small IK+ emblem.
(define-runtime-path shield-front-path "../assets/shields/front_small_logo.png")

; shield-right-path : path?
;   Right edge-on shield PNG used by held and dropped shield rendering.
(define-runtime-path shield-right-path "../assets/shields/side_right.png")

; fighter-directory : path?
;   Packaged body-pose PNGs used by ball-bonus rendering.
(define-runtime-path fighter-directory "../assets/fighters")

(struct art-set (atlas background effects water shields fighters font ambient foam))
;; atlas : image?
;;   CPU or GPU projectile atlas.
;; background : image?
;;   Full courtyard image.
;; effects : image?
;;   Leaf/periscope atlas.
;; water : image?
;;   Sun/shoreline wave atlas.
;; shields : (vectorof image?)
;;   Shield images in left/front/right order.
;; fighters : (hash/c exact-integer? image?)
;;   Hash from retail pose number to image.
;; font : image?
;;   Retail 8x8 glyph atlas.
;; ambient : image?
;;   Fish/bird/crawler atlas.
;; foam : image?
;;   Copper-indexed foam palette.

; close-art-set! : (or/c #f art-set?) -> void?
;   Closes every image in a loaded art set; accepts #f before a successful load.
(define (close-art-set! art)
  (when art
    (skia-close! (art-set-atlas art))
    (skia-close! (art-set-background art))
    (skia-close! (art-set-effects art))
    (skia-close! (art-set-water art))
    (skia-close! (art-set-font art))
    (skia-close! (art-set-ambient art))
    (skia-close! (art-set-foam art))
    (for ([im (in-vector (art-set-shields art))]) (skia-close! im))
    (for ([im (in-hash-values (art-set-fighters art))]) (skia-close! im))))

; upload-art-set : gpu-context? art-set? -> art-set?
;   Uploads shared images in the active GPU context and rolls back partial uploads on failure.
(define (upload-art-set context art)
  ;; Called once, on the GPU canvas's first frame, within its active context.
  ;; All GPU textures are retained until window shutdown; CPU originals remain
  ;; available to the explicitly selected raster renderer.
  (define uploaded '())
  (define (upload im)
    (define gpu-image (gpu-upload-image context im))
    (set! uploaded (cons gpu-image uploaded))
    gpu-image)
  (with-handlers ([exn:fail?
                   (lambda (e)
                     ;; If one upload fails, its predecessors must not keep
                     ;; the presenter context alive and block safe closure.
                     (for ([im (in-list uploaded)]) (skia-close! im))
                     (raise e))])
    (art-set (upload (art-set-atlas art))
             (upload (art-set-background art))
             (upload (art-set-effects art))
             (upload (art-set-water art))
             (for/vector ([im (in-vector (art-set-shields art))])
               (upload im))
             (for/hash ([(frame im) (in-hash (art-set-fighters art))])
               (values frame (upload im)))
             (upload (art-set-font art))
             (upload (art-set-ambient art))
             (upload (art-set-foam art)))))

; load-art-set : (listof byte?) -> art-set?
;   Loads shared CPU images; closes already loaded images if a later image cannot be loaded.
(define (load-art-set poses)
  (define loaded '())
  (define (load-image path)
    (define image (image-from-file path))
    (set! loaded (cons image loaded))
    image)
  (with-handlers ([exn:fail? (lambda (failure)
                               (for ([image (in-list loaded)]) (skia-close! image))
                               (raise failure))])
    (art-set (load-image atlas-path)
             (load-image background-path)
             (load-image background-effects-path)
             (load-image water-effects-path)
             (vector (load-image shield-left-path)
                     (load-image shield-front-path)
                     (load-image shield-right-path))
             (for/hash ([pose (in-list poses)])
               (values pose
                       (load-image
                        (build-path fighter-directory
                                    (format "fighter_~a.png"
                                            (~r pose #:min-width 3 #:pad-string "0"))))))
             (load-image font-atlas-path)
             (load-image ambient-effects-path)
             (load-image foam-palette-path))))
