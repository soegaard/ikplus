#lang racket/base

(require skia skia/gpu
         "bank.rkt" "contact.rkt" "session.rkt"
         "../fight/composite.rkt" "../fight/state.rkt"
         "../fight/bank.rkt" "../physics/ikplus-ball-core.rkt"
         "../physics/ikplus-shadows.rkt")

(provide make-bomb-renderer bomb-renderer-image! bomb-renderer-close!)

(struct bomb-renderer (indices rgba [palette #:mutable] [belts #:mutable]
                               [key #:mutable] [context #:mutable] [image #:mutable])
  #:transparent)

(define (make-bomb-renderer)
  (bomb-renderer (make-bytes (* 320 200)) (make-bytes (* 320 200 4))
                 #f #f #f #f #f))

(define (bomb-renderer-close! r)
  (when (bomb-renderer-image r)
    (skia-close! (bomb-renderer-image r))
    (set-bomb-renderer-image! r #f))
  (set-bomb-renderer-key! r #f)
  (set-bomb-renderer-context! r #f))

(define (make-display s hud round)
  (define slot (bomb-session-participant s))
  (define body
    (fight-body slot (bomb-session-published-x s) (bomb-session-published-facing s)
                (bomb-session-published-pose s) 0 0 0 0 0 0 0 #f 0))
  (define blasts
    (for/list ([blast (in-list (bomb-session-blasts s))])
      (fight-body 2 (bomb-blast-x blast) 0 (bomb-blast-pose blast)
                  0 0 0 0 0 0 0 #f 0)))
  (define phase (bomb-session-phase s))
  (define message (case phase [(intro) #x20] [(success) #x15] [else #f]))
  (fight-display
   ;; $C852 draws the fighter before $C86E paints the two parent blasts.
   (fight-picture (bomb-session-revision s) (cons body blasts)
                  message (if (eq? phase 'success) #x50 0)
                  '(0 1 2) (and message (speaker-view 16 #x46 '()))
                  #f round 0)
   (struct-copy fight-hud hud
                [phase 'bonus] [master (bomb-session-master s)]
                [round round] [time 0] [points '(0 0 0)]
                [humans (for/list ([i (in-range 3)]) (if (= i slot) 1 0))]
                [markers '(0 0 0)])))

(define (put! dest x y index)
  (when (and (<= 0 x 319) (<= 0 y 199))
    (bytes-set! dest (+ x (* y 320)) index)))

(define (blit-monochrome! dest pixels x y height)
  (for* ([dy (in-range height)] [dx (in-range 16)]
         #:when (positive? (bytes-ref pixels (+ (* dy 16) dx))))
    (put! dest (+ x dx) (+ y dy) 0)))

(define (blit-fuse! dest pixels x y)
  (for* ([dy (in-range 13)] [dx (in-range 16)])
    (define value (bytes-ref pixels (+ (* dy 16) dx)))
    (when (positive? value) (put! dest (+ x dx) (+ y dy) value))))

(define (paint-objects! dest s)
  (define bank (bomb-session-bank s))
  (for ([slot (in-vector (bomb-session-slots s))])
    (define drawing (bomb-slot-drawing slot))
    (when drawing
      (define x (bomb-drawing-x drawing))
      (define y (bomb-drawing-y drawing))
      (case (bomb-slot-state slot)
        [(1 2 3 4)
         (define b (bomb-slot-motion slot))
         (for ([run (in-list (bomb-floor-shadow-runs
                              (arithmetic-shift (ball-x b) -8)
                              (arithmetic-shift (ball-y b) -8)))])
           (define sx (car run))
           (define sy (cadr run))
           (for ([dx (in-range (caddr run))])
             (define pos (+ sx dx (* 320 sy)))
             (bytes-set! dest pos (bitwise-ior 1 (bytes-ref dest pos)))))
         (blit-monochrome! dest (bomb-body bank) x y 10)
         (blit-fuse! dest (bomb-fuse bank (bomb-slot-fuse slot)) x (- y 8))]
        [(6)
         (blit-monochrome! dest
                           (bomb-fragment bank (bomb-drawing-kind drawing)
                                          (bomb-drawing-phase drawing))
                           x y 9)]))))

(define (bomb-renderer-image! r s hud round paused? [context #f])
  (define key (list (bomb-session-revision s) hud round paused?))
  (unless (and (eq? context (bomb-renderer-context r))
               (equal? key (bomb-renderer-key r)))
    (define bank (bomb-session-fight-bank s))
    (define belts (fight-hud-belts hud))
    (unless (equal? belts (bomb-renderer-belts r))
      (define palette (bytes-copy (make-fight-palette bank belts)))
      ;; Bomb mode changes lower COLOR01 at $C5CC. The separate
      ;; Copper write at $E64 clears it again for the floor.
      (for ([y (in-range 115 192)])
        (define offset (+ (* y 64) 4))
        (bytes-set! palette offset 238)
        (bytes-set! palette (+ offset 1) 0)
        (bytes-set! palette (+ offset 2) 0))
      (set-bomb-renderer-palette! r palette)
      (set-bomb-renderer-belts! r belts))
    (define pixels (bomb-renderer-indices r))
    (compose-fight-indices! bank (make-display s hud round) pixels
                            #:paused? paused? #:bonus-shadows? #t)
    (paint-objects! pixels s)
    (fight-indices->rgba! pixels (bomb-renderer-palette r) (bomb-renderer-rgba r))
    (define next
      (if context
          (with-skia ([im (rgba-bytes->image 320 200 (bomb-renderer-rgba r)
                                            #:premultiplied? #t)])
            (gpu-upload-image context im #:budgeted? #f))
          (rgba-bytes->image 320 200 (bomb-renderer-rgba r) #:premultiplied? #t)))
    (bomb-renderer-close! r)
    (set-bomb-renderer-key! r key)
    (set-bomb-renderer-context! r context)
    (set-bomb-renderer-image! r next))
  (bomb-renderer-image r))
