#lang racket

;;; Graphics / Assets
;; Loads, uploads and closes shared image banks, including partial-load cleanup.
(require racket/runtime-path (except-in skia make-font) skia/gpu)
(provide (struct-out art-set) close-art-set! upload-art-set load-art-set)

; atlas-path : path?
;   Anchors the atlas path to this module, independent of the process working directory.
(define-runtime-path atlas-path "../assets/balls_and_head_atlas.png")

; background-path : path?
;   Anchors the background path to this module, independent of the process working directory.
(define-runtime-path background-path "../assets/game_background.png")

; background-effects-path : path?
;   Anchors the background effects path to this module, independent of the process working
;   directory.
(define-runtime-path background-effects-path "../assets/background_effects.png")

; ambient-effects-path : path?
;   Anchors the ambient effects path to this module, independent of the process working directory.
(define-runtime-path ambient-effects-path "../assets/retail_ambient_atlas.png")

; foam-palette-path : path?
;   Anchors the foam palette path to this module, independent of the process working directory.
(define-runtime-path foam-palette-path "../assets/retail_foam_palette.png")

; water-effects-path : path?
;   Anchors the water effects path to this module, independent of the process working directory.
(define-runtime-path water-effects-path "../assets/retail_water_atlas.png")

; font-atlas-path : path?
;   Anchors the font atlas path to this module, independent of the process working directory.
(define-runtime-path font-atlas-path "../assets/font/font_atlas_128x32.png")

; shield-left-path : path?
;   Anchors the shield left path to this module, independent of the process working directory.
(define-runtime-path shield-left-path "../assets/shields/side_left.png")

; shield-front-path : path?
;   Anchors the shield front path to this module, independent of the process working directory.
(define-runtime-path shield-front-path "../assets/shields/front_small_logo.png")

; shield-right-path : path?
;   Anchors the shield right path to this module, independent of the process working directory.
(define-runtime-path shield-right-path "../assets/shields/side_right.png")

; fighter-directory : path?
;   Anchors the fighter directory to this module, independent of the process working directory.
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

; close-art-set! : any/c -> void?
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

; upload-art-set : any/c any/c -> art-set?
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

; load-art-set : any/c -> art-set?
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
