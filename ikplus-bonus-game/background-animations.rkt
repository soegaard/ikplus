#lang racket/base

;; IK+ Amiga scenery, stepped independently at 50 Hz.
;; The leaf and periscope geometry comes from the retail 68000 executable.
;; Event scheduling and the standalone RNG remain documented approximations.

(provide make-background-world
         background-step!
         background-force-periscope!
         background-force-worm!
         background-force-leaf-pile!
         background-erase-crawler-trail!
         grounded-leaf-visible-parts
         background-periscope-frame
         background-periscope-position
         background-periscope-location-index
         background-periscope-wake-frame
         background-periscope-probe?
         make-periscope-showcase
         periscope-showcase-step!
         periscope-showcase-views
         (struct-out periscope-view)
         (struct-out background-world)
         (struct-out flying-leaf)
         (struct-out grounded-leaf))

(struct flying-leaf (x y age sway speed) #:mutable #:transparent)
;; `mask` records surviving pixels in the leaf's two 16-pixel source rows.
;; The retail sprite eraser restores the unmodified backdrop, so a crawler
;; that crosses a landed leaf permanently removes the pixels it covered.
(struct grounded-leaf (x y mask) #:mutable #:transparent)
(struct periscope (x y location-index script index hold frame wake wake-delay)
  #:mutable #:transparent)
(struct periscope-view (location-index x y frame wake) #:transparent)
(struct periscope-showcase (tick sprites) #:mutable #:transparent)
(struct background-world (tick seed flying grounded worm-x worm-age periscope)
  #:mutable #:transparent)

(define (make-background-world #:seed [seed #x1988])
  (background-world 0 seed '() '() #f 0 #f))

(define (rand! bg limit)
  ;; Demo-only deterministic entropy, separate from the ball game's RNG.
  ;; Use the higher bits of the LCG. The low four bits repeat so regularly
  ;; that all automatic showcases would otherwise choose the same leaf slot
  ;; and *never* choose a periscope.
  (define next (modulo (+ (* 1103515245 (background-world-seed bg)) 12345)
                       #x80000000))
  (set-background-world-seed! bg next)
  (remainder (arithmetic-shift next -16) limit))

;; $19CA4/$19CC4: 16 leaf starting positions after the initial +32 X.
;; These are coordinates passed INTO $1BAFE.  Both $1BAFE and $1BB12
;; eventually call $1BB5C, which subtracts four bitplane bytes (32px)
;; from the final destination.  The renderer handles this shared offset;
;; the simulation intentionally retains the original X for its thresholds.
(define leaf-starts
  '#((267 . 30) (282 . 25) (292 . 20) (322 . 25)
     (327 . 30) (336 . 40) (340 . 44) (342 . 47)
     (339 . 50) (335 . 45) (337 . 40) (312 . 35)
     (287 . 40) (294 . 75) (302 . 78) (310 . 83)))

;; Signed movement table $19C84, sampled once per update.
(define leaf-drift '#(0 0 -2 -1 -1 -1 -1 -1 1 1 1 1 1 2 0 0))

(define (start-leaf! bg)
  (define pos (vector-ref leaf-starts (rand! bg 16)))
  (set-background-world-flying!
   bg (list (flying-leaf (car pos) (cdr pos) 0 0 0))))

;; Eight periscope scripts from $1A080..$1A141. High-bit poses pause;
;; $FE selects the special one-scanline probe cell, and $FF ends the event.
(define periscope-scripts
  (vector
   '#(#xfe 0 1 2 3 #x84 #x84 #x84 5 6 7 8 9 #x8a #x8a #x8a
      9 8 7 6 5 4 15 14 13 12 11 12 13 13 16 13 17 18 #xfe #xff)
   '#(#xfe 0 1 2 3 #x84 #x84 #x84 5 6 #x87 #x87 #x87 8 9
      #x8a #x8a #x8a 19 20 21 #xfe #xff)
   '#(#xfe 21 20 19 #x8a #x8a #x8a 9 8 7 6 5 4 15 14 13
      12 11 10 9 8 7 6 5 #x84 #x84 3 2 1 0 #xfe #xff)
   '#(#xfe 0 1 2 3 4 15 14 13 12 11 12 13 13 16 17 18 #xfe #xff)
   '#(#xfe 0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 14
      13 13 16 17 18 #xfe #xff)
   '#(#xfe 18 17 #x8d 16 17 18 #xfe #xff)
   '#(#xfe 0 1 2 3 #x84 5 6 7 8 9 #x8a 19 20 21 #xfe #xff)
   '#(#xfe 21 20 19 10 9 8 7 6 5 4 15 14 13 12 11 10
      9 8 #x87 #x87 #x87 6 5 #x84 #x84 #x84 3 2 1 0 #xfe #xff)))

;; $1A162 initializes half-width X = (table-x >> 1) + 16. Unlike the leaf's
;; $1BAFE, the periscope uses $1BB12, which doubles its X when calculating
;; the blitter address/shift. These are the PRE-(-32px) address coordinates,
;; also needed to look up the retail silhouette masks; the visible sprite
;; is positioned 32px to the left in main.rkt.
(define periscope-positions
  '#((64 . 88) (32 . 84) (128 . 88) (160 . 90)
     (240 . 82) (256 . 90) (272 . 86) (330 . 84)))

(define (background-force-periscope! bg)
  (define position-index (rand! bg 8))
  (define pos (vector-ref periscope-positions position-index))
  (define script (vector-ref periscope-scripts (rand! bg 8)))
  (set-background-world-periscope!
   bg (periscope (car pos) (cdr pos) position-index script 0 0 #xfe 0 0)))

(define (background-periscope-frame bg)
  (define p (background-world-periscope bg))
  (and p (periscope-frame p)))

(define (background-periscope-position bg)
  (define p (background-world-periscope bg))
  (and p (cons (periscope-x p) (periscope-y p))))

(define (background-periscope-location-index bg)
  (define p (background-world-periscope bg))
  (and p (periscope-location-index p)))

(define (background-periscope-wake-frame bg)
  (define p (background-world-periscope bg))
  (and p (periscope-wake p)))

(define (background-periscope-probe? bg)
  (equal? (background-periscope-frame bg) #xfe))

(define (advance-periscope! p tick)
  ;; The same tick/hold/wake logic drives both the natural one-sprite event
  ;; and the eight-sprite diagnostic.  Return #f only at the retail #xFF end.
  (define alive?
    (if (positive? (periscope-hold p))
        (begin (set-periscope-hold! p (sub1 (periscope-hold p))) #t)
        (let ([code (vector-ref (periscope-script p) (periscope-index p))])
          (if (= code #xff)
              #f
              (begin
                (set-periscope-frame! p
                                      (if (= code #xfe) #xfe
                                          (bitwise-and code #x1f)))
                (when (>= code #x80)
                  (set-periscope-hold! p 10))
                (when (zero? (bitwise-and tick 3))
                  (set-periscope-index! p (add1 (periscope-index p))))
                #t)))))
  (when alive?
    ;; $1A268: wave/surface tiles advance every six updates.
    (set-periscope-wake-delay! p (sub1 (periscope-wake-delay p)))
    (when (negative? (periscope-wake-delay p))
      (set-periscope-wake-delay! p 5)
      (set-periscope-wake! p (modulo (add1 (periscope-wake p)) 7))))
  alive?)

(define (step-periscope! bg tick)
  (define p (background-world-periscope bg))
  (when (and p (not (advance-periscope! p tick)))
    (set-background-world-periscope! bg #f)))

(define (make-periscope-showcase)
  ;; Eight independent retail scripts, each at one of the eight *original*
  ;; destinations.  This deterministic debug mode does not use the RNG or
  ;; alter the background's normal periscope event.
  (periscope-showcase
   0
   (for/vector ([location (in-range 8)])
     (define pos (vector-ref periscope-positions location))
     (periscope (car pos) (cdr pos) location
                (vector-ref periscope-scripts location)
                0 0 #xfe 0 0))))

(define (periscope-showcase-step! state)
  (define tick (add1 (periscope-showcase-tick state)))
  (set-periscope-showcase-tick! state tick)
  (for ([location (in-range 8)])
    (define p (vector-ref (periscope-showcase-sprites state) location))
    (when (and p (not (advance-periscope! p tick)))
      (vector-set! (periscope-showcase-sprites state) location #f)))
  (void))

(define (periscope-showcase-views state)
  ;; Immutable records can be saved as frame snapshots while the eight
  ;; mutable sprite states continue stepping at the original 50 Hz.
  (for/list ([p (in-vector (periscope-showcase-sprites state))]
             #:when p)
    (periscope-view (periscope-location-index p)
                    (periscope-x p) (periscope-y p)
                    (periscope-frame p) (periscope-wake p))))

(define (take-last-16 items)
  (define extra (- (length items) 16))
  (if (positive? extra) (list-tail items extra) items))

(define (step-leaf! bg tick)
  (when (pair? (background-world-flying bg))
    (define leaf (car (background-world-flying bg)))
    (define new-x (+ (flying-leaf-x leaf)
                     (vector-ref leaf-drift (rand! bg 16))))
    (set-flying-leaf-age! leaf (add1 (flying-leaf-age leaf)))
    (set-flying-leaf-x! leaf (if (< new-x 242) (+ new-x 3) new-x))
    (when (odd? tick)
      ;; $19D92..$19DB6: threshold 108..112, newly sampled on odd ticks.
      (define r (rand! bg 8))
      (define stop-y (+ 108 (if (>= r 5) (bitwise-and r 3) r)))
      (set-flying-leaf-y! leaf (add1 (flying-leaf-y leaf)))
      (when (>= (flying-leaf-y leaf) stop-y)
        (set-background-world-flying! bg '())
        ;; $19BD8/$19C18: retain 16 landed leaves in a circular buffer.
        (set-background-world-grounded!
         bg (take-last-16
             (append (background-world-grounded bg)
                     (list (grounded-leaf (flying-leaf-x leaf)
                                          (flying-leaf-y leaf) #xffffffff)))))))))

(define (background-force-leaf-pile! bg)
  ;; Reproducible diagnosis: all 16 original tree-side spawn columns, placed
  ;; at retail landing heights. The original wind would scatter them further.
  ;; This is a forced demonstration, not an invented automatic trigger.
  (set-background-world-flying! bg '())
  (set-background-world-grounded!
   bg (for/list ([entry (in-vector leaf-starts)] [n (in-naturals)])
        (grounded-leaf (car entry) (+ 108 (remainder n 4)) #xffffffff))))

(define (background-erase-crawler-trail! bg x y)
  ;; Retail $19904 restores the five scanlines of the previous type-3 sprite
  ;; via $19B92. Its destination is not the shifted sprite's exact 16 pixels:
  ;; $1BB12 rounds the X address down to a 16-pixel boundary, subtracts 32,
  ;; and the restore copies 32 pixels from the ORIGINAL ($2C5CA) backdrop.
  ;; A landed leaf is never repainted in retail, so any overwritten pixels
  ;; stay absent (even though its address remains in the 16-slot ring).
  (define left (- (* 16 (quotient (+ x 32) 16)) 32))
  (define right (+ left 32))
  (for ([leaf (in-list (background-world-grounded bg))])
    (define first-x (- (grounded-leaf-x leaf) 32))
    (define from (max 0 (- left first-x)))
    (define to (min 16 (- right first-x)))
    (when (< from to)
      (define width (- to from))
      (define column-mask (arithmetic-shift (sub1 (arithmetic-shift 1 width)) from))
      (define bits (grounded-leaf-mask leaf))
      (for ([row (in-range 2)]
            #:when (<= y (+ (grounded-leaf-y leaf) row) (+ y 4)))
        (set! bits (bitwise-and bits
                                (bitwise-not (arithmetic-shift column-mask
                                                               (* 16 row))))))
      (set-grounded-leaf-mask! leaf bits)))
  (void))

(define (grounded-leaf-visible-parts leaf)
  ;; Each element is (destination-x destination-y source-x source-y width
  ;; height), suitable for draw-atlas, with the vanished pixels cut out.
  (define bits (grounded-leaf-mask leaf))
  (for*/list ([row (in-range 2)]
              [column (in-range 16)]
              #:when (bitwise-bit-set? bits (+ (* 16 row) column))
              #:unless (and (positive? column)
                            (bitwise-bit-set? bits (+ (* 16 row) (sub1 column)))))
    (define end
      (let next ([column (add1 column)])
        (if (and (< column 16)
                 (bitwise-bit-set? bits (+ (* 16 row) column)))
            (next (add1 column))
            column)))
    (list (+ (- (grounded-leaf-x leaf) 32) column)
          (+ (grounded-leaf-y leaf) row)
          (+ 128 column) (+ 162 row) (- end column) 1)))

(define (background-force-worm! bg)
  ;; Stage 15's larger *leaf-eater* diagnostic is intentionally unchanged.
  ;; We have NOT equated it with the newly located tiny crawling sprite.
  (set-background-world-grounded!
   bg (for/list ([n (in-range 30)])
        (grounded-leaf (+ 205 (modulo (* 37 n) 108))
                       (+ 171 (modulo n 5)) #xffffffff)))
  (set-background-world-flying! bg '())
  (set-background-world-worm-x! bg 318)
  (set-background-world-worm-age! bg 0))

(define (background-step! bg)
  (define tick (add1 (background-world-tick bg)))
  (set-background-world-tick! bg tick)
  ;; Reduced standalone showcase scheduler. Retail $1922C also chooses the
  ;; bird/fish/spider/crawler and suppresses all new events in bonus modes.
  (when (and (not (background-world-worm-x bg))
             (null? (background-world-flying bg))
             (not (background-world-periscope bg))
             (zero? (bitwise-and tick #xfd))
             (zero? (rand! bg 2)))
    (define choice (rand! bg 16))
    (cond [(< choice 13) (start-leaf! bg)]
          [(< choice 15) (background-force-periscope! bg)]))
  (step-leaf! bg tick)
  ;; Placeholder worm: it remains a separate diagnostic, never triggered by
  ;; the 16-slot retail leaf buffer.
  (when (background-world-worm-x bg)
    (define new-x (sub1 (background-world-worm-x bg)))
    (set-background-world-worm-x! bg new-x)
    (set-background-world-worm-age! bg (add1 (background-world-worm-age bg)))
    (set-background-world-grounded!
     bg (filter (lambda (leaf) (< (grounded-leaf-x leaf) new-x))
                (background-world-grounded bg)))
    (when (< new-x -20)
      (set-background-world-worm-x! bg #f)))
  (step-periscope! bg tick)
  (void))

(module+ test
  (require rackunit racket/list)
  (define b1 (make-background-world #:seed 123))
  (define b2 (make-background-world #:seed 123))
  (for ([_ (in-range 600)])
    (background-step! b1)
    (background-step! b2))
  (check-equal? b1 b2)
  (check-true (<= (length (background-world-grounded b1)) 16))
  (background-force-periscope! b1)
  (check-true (pair? (background-periscope-position b1)))
  (check-true (<= 0 (background-periscope-location-index b1) 7))
  (define saw-periscope-end? #f)
  (for ([_ (in-range 600)])
    (background-step! b1)
    (when (not (background-periscope-frame b1))
      (set! saw-periscope-end? #t)))
  (check-true saw-periscope-end?)
  (background-force-worm! b1)
  (check-equal? (length (background-world-grounded b1)) 30)
  (for ([_ (in-range 340)]) (background-step! b1))
  (check-false (background-world-worm-x b1))
  ;; All eight retail scripts run simultaneously, at distinct original
  ;; locations, and finish within the 512-tick capture window.
  (define showcase (make-periscope-showcase))
  (check-equal? (length (periscope-showcase-views showcase)) 8)
  (check-equal? (map periscope-view-location-index
                     (periscope-showcase-views showcase))
                '(0 1 2 3 4 5 6 7))
  (define seen-poses (make-vector 8 #f))
  (for ([_ (in-range 512)])
    (periscope-showcase-step! showcase)
    (for ([p (in-list (periscope-showcase-views showcase))])
      (when (not (= (periscope-view-frame p) #xfe))
        (vector-set! seen-poses (periscope-view-location-index p) #t))))
  (check-equal? (vector->list seen-poses) (make-list 8 #t))
  (check-equal? (periscope-showcase-views showcase) '())
  ;; The site-3 trail initially misses the leaf at X=235, then its next
  ;; aligned 32-pixel restore rectangle eats both rows at landing Y=108.
  (define leaf-test (make-background-world))
  (set-background-world-grounded!
   leaf-test (list (grounded-leaf 267 108 #xffffffff)
                   (grounded-leaf 267 112 #xffffffff)))
  (background-erase-crawler-trail! leaf-test 198 108)
  (check-equal? (map grounded-leaf-mask (background-world-grounded leaf-test))
                '(#xffffffff #xffffffff))
  (background-erase-crawler-trail! leaf-test 232 108)
  (check-equal? (map grounded-leaf-mask (background-world-grounded leaf-test))
                '(0 #xffff0000))
  (check-equal? (grounded-leaf-visible-parts
                 (second (background-world-grounded leaf-test)))
                '((235 113 128 163 16 1)))
  ;; The same sprite at Y=100 cannot erase landed leaves at Y=108.
  (define control (make-background-world))
  (background-force-leaf-pile! control)
  (background-erase-crawler-trail! control 296 100)
  (check-true (andmap (lambda (leaf) (= (grounded-leaf-mask leaf) #xffffffff))
                      (background-world-grounded control))))
