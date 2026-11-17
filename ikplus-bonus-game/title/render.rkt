#lang racket/base

(require skia skia/gpu
         "model.rkt" "planar.rkt")

(provide make-title-renderer title-renderer-image! title-renderer-close!
         title-renderer-empty-background?)

(struct title-renderer (pixels [revision #:mutable] [context #:mutable] [image #:mutable])
  #:transparent)

(define (make-title-renderer)
  (title-renderer (make-bytes (* raster-width raster-height 4)) #f #f #f))

(define (title-renderer-close! cache)
  (when (title-renderer-image cache)
    (skia-close! (title-renderer-image cache))
    (set-title-renderer-image! cache #f))
  (set-title-renderer-context! cache #f)
  (set-title-renderer-revision! cache #f))

(define (title-renderer-image! cache state [context #f] #:trace [trace #f])
  (define revision (title-frame-revision state))
  (unless (and (eq? context (title-renderer-context cache))
               (equal? revision (title-renderer-revision cache)))
    (define pixels (title-renderer-pixels cache))
    (define (measure name thunk)
      (cond
        [trace
         (define start (current-inexact-milliseconds))
         (begin0 (thunk) (trace name start (current-inexact-milliseconds)))]
        [else (thunk)]))
    (measure 'title-decode (lambda () (title-write-rgba! state pixels)))
    (define (image-from-frame)
      (rgba-bytes->image raster-width raster-height pixels))
    (define next
      (cond
        [context
         (with-skia ([im (measure 'title-image-copy image-from-frame)])
           (measure 'title-upload (lambda () (gpu-upload-image context im #:budgeted? #f))))]
        [else (measure 'title-image-copy image-from-frame)]))
    (title-renderer-close! cache)
    (set-title-renderer-image! cache next)
    (set-title-renderer-context! cache context)
    (set-title-renderer-revision! cache revision))
  (title-renderer-image cache))

;; Check the decoded CPU frame at the few points snow can touch. A margin
;; around the two-pixel stamp keeps flakes out of glyph holes and edges.
(define (title-renderer-empty-background? cache x y)
  (and (title-renderer-image cache)
       (<= 2 x (- raster-width 4)) (<= 2 y (- raster-height 4))
       (let ([pixels (title-renderer-pixels cache)])
         (for*/and ([row (in-range (- y 2) (+ y 4))]
                    [col (in-range (- x 2) (+ x 4))])
           (define i (* 4 (+ (* row raster-width) col)))
           (and (zero? (bytes-ref pixels i))
                (zero? (bytes-ref pixels (+ i 1)))
                (zero? (bytes-ref pixels (+ i 2))))))))
