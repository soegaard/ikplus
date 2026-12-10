#lang racket/base

;;; Scenery / Leaves and Periscope Scripts

;; Implements falling/landed leaves and the scripted periscope appearances. Production scheduling is
;; external in scenery/session.rkt; the independent background-step! driver and force/showcase
;; operations exist for captures and diagnostic previews.
;;
;; Leaf X is a wrapped word including the 32-pixel blitter offset. Signed drift and odd-master-tick
;; descent come from original tables. Grounded leaves retain two rows of surviving pixels because
;; crawler erasure permanently restores the backdrop under crossed areas; only the newest sixteen
;; ordinary marks remain. Periscopes interpret eight byte scripts with pose/hold commands, $FE probes
;; and $FF termination, plus an independent wake timer.
;;
;; make-background-world creates state. background-start-leaf!/periscope! and background-step-active!
;; serve production events. Placement/frame accessors and grounded-leaf-visible-parts supply drawing
;; data; background-erase-crawler-trail! applies erasure. Periscope showcase functions capture all
;; eight scripts, while the larger worm remains a separate diagnostic effect.

(provide make-background-world
         background-step!
         background-step-active! background-start-leaf! background-start-periscope!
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
;; x : exact-integer?
;;   Wrapped 16-bit horizontal position; subtract 32 to obtain the screen pixel coordinate.
;; y : exact-integer?
;;   Wrapped 16-bit screen row, incremented on odd master ticks while falling.
;; age : exact-integer?
;;   Number of updates since spawning; currently counted but not used to control motion.
;; sway : exact-integer?
;;   Unused field; initialized to 0 and never read or updated by the simulation.
;; speed : exact-integer?
;;   Unused field; drift and descent are computed directly by step-leaf! instead.
;; `mask` records surviving pixels in the leaf's two 16-pixel source rows.
;; The retail sprite eraser restores the unmodified backdrop, so a crawler
;; that crosses a landed leaf permanently removes the pixels it covered.
(struct grounded-leaf (x y mask) #:mutable #:transparent)
;; x : exact-integer?
;;   Horizontal position at landing, including the 32-pixel blitter offset.
;; y : exact-integer?
;;   Screen row of the landed leaf's upper pixel row.
;; mask : exact-integer?
;;   Surviving pixels in two 16-pixel rows; bit 16 * row + column is one when still visible.
(struct periscope (x y location-index script index hold frame wake wake-delay)
  #:mutable #:transparent)
;; x : exact-integer?
;;   Horizontal destination including the 32-pixel blitter offset.
;; y : exact-integer?
;;   Screen row of the periscope's destination.
;; location-index : exact-integer?
;;   Index of the original destination, from 0 through 7, used by capture labels and masks.
;; script : (vectorof exact-nonnegative-integer?)
;;   Pose commands: low five bits select art, high-bit commands pause, $FE probes and $FF ends.
;; index : exact-integer?
;;   Current command index; advances on master ticks divisible by four when not holding.
;; hold : exact-integer?
;;   Remaining updates to pause before reading another script command.
;; frame : exact-integer?
;;   Current pose number, or $FE for the one-scanline probe image.
;; wake : exact-integer?
;;   Current wake-animation frame, cycling from 0 through 6.
;; wake-delay : exact-integer?
;;   Updates remaining before advancing the wake frame; reloads to 5 after becoming negative.
(struct periscope-view (location-index x y frame wake) #:transparent)
;; location-index : exact-integer?
;;   Destination index copied from the live periscope for capture labels and placement masks.
;; x : exact-integer?
;;   Captured horizontal destination including the 32-pixel blitter offset.
;; y : exact-integer?
;;   Captured screen row of the periscope destination.
;; frame : exact-integer?
;;   Captured pose number, with $FE identifying the probe image.
;; wake : exact-integer?
;;   Captured wake-animation frame, from 0 through 6.
(struct periscope-showcase (tick sprites) #:mutable #:transparent)
;; tick : exact-nonnegative-integer?
;;   Number of 50 Hz diagnostic updates since the eight scripts were created.
;; sprites : (vectorof (or/c #f periscope?))
;;   Eight periscope slots, one per destination; completed scripts are replaced by #f.
(struct background-world (tick seed flying grounded worm-x worm-age periscope)
  #:mutable #:transparent)
;; tick : exact-integer?
;;   Last scenery tick supplied by the scheduler, or the standalone diagnostic update count.
;; seed : exact-integer?
;;   State of the standalone diagnostic random generator; production supplies its own draws.
;; flying : (listof flying-leaf?)
;;   The active falling leaf as a one-element list, or an empty list when none is falling.
;; grounded : (listof grounded-leaf?)
;;   Up to sixteen landed leaves, oldest first; the forced worm preview may create thirty.
;; worm-x : (or/c #f exact-integer?)
;;   Screen position of the larger diagnostic leaf-eater; #f when the preview is inactive.
;; worm-age : exact-integer?
;;   Updates since the diagnostic leaf-eater started, used to choose its animation frame.
;; periscope : (or/c #f periscope?)
;;   Active periscope script and placement, or #f between appearances.

; make-background-world : [#:seed exact-integer?] -> background-world?
;   Creates an empty scenery model with the given diagnostic random seed.
(define (make-background-world #:seed [seed #x1988])
  (background-world 0 seed '() '() #f 0 #f))

; rand! : background-world? exact-positive-integer? -> exact-nonnegative-integer?
;   Demo-only deterministic entropy, separate from the ball game's RNG.
(define (rand! bg limit)
  ;; Demo-only deterministic entropy, separate from the ball game's RNG.
  ;; Use the higher bits of the LCG. The low four bits repeat so regularly
  ;; that all automatic showcases would otherwise choose the same leaf slot
  ;; and *never* choose a periscope.
  (define next (modulo (+ (* 1103515245 (background-world-seed bg)) 12345)
                       #x80000000))
  (set-background-world-seed! bg next)
  (remainder (arithmetic-shift next -16) limit))

;;; Retail Leaf and Periscope Tables
;; The fixed vectors below are embedded from assets/scenery/manifest.json.
;; That file remains an offline extraction reference, including original hashes.
;; Addresses are Amiga runtime addresses; source words are big-endian 16-bit values.
;; All X/Y coordinates in these tables use full pixels, unlike the creature half-width X.

; leaf-start-x : (vectorof exact-nonnegative-integer?)
;   Sixteen word X coordinates at $19CA4, before initialization adds 32 pixels.
(define leaf-start-x '#(235 250 260 290 295 304 308 310 307 303 305 280 255 262 270 278))

; leaf-start-y : (vectorof exact-nonnegative-integer?)
;   Sixteen word screen rows at $19CC4, paired by site with leaf-start-x.
(define leaf-start-y '#(30 25 20 25 30 40 44 47 50 45 40 35 40 75 78 83))

;; $19CA4/$19CC4: 16 leaf starting positions after the initial +32 X.
;; These are coordinates passed INTO $1BAFE.  Both $1BAFE and $1BB12
;; eventually call $1BB5C, which subtracts four bitplane bytes (32px)
;; from the final destination.  The renderer handles this shared offset;
;; the simulation intentionally retains the original X for its thresholds.

; leaf-starts : (vectorof (cons/c exact-nonnegative-integer? exact-nonnegative-integer?))
;   Sixteen retail spawn positions, with 32 added to X for the blitter coordinate system.
(define leaf-starts
  (for/vector ([x (in-vector leaf-start-x)] [y (in-vector leaf-start-y)])
    (cons (+ x 32) y)))

;; Original $FFFE/$FFFF words are decoded as -2/-1. The random source selects an
;; index 0..15 once per falling-leaf update; duplicate entries preserve the weighting.

; leaf-drift : (vectorof (integer-in -2 2))
;   Sixteen signed word deltas at $19C84, in horizontal pixels per falling-leaf update.
(define leaf-drift '#(0 0 -2 -1 -1 -1 -1 -1 1 1 1 1 1 2 0 0))

; start-leaf! : background-world? -> void?
;   Chooses one of the sixteen spawn sites using the diagnostic random generator.
(define (start-leaf! bg)
  (background-start-leaf! bg (rand! bg 16)))

; background-start-leaf! : background-world? (integer-in 0 15) -> void?
;   Replaces the falling leaf with a fresh leaf at the selected retail spawn site.
(define (background-start-leaf! bg site)
  (define pos (vector-ref leaf-starts site))
  (set-background-world-flying!
   bg (list (flying-leaf (car pos) (cdr pos) 0 0 0))))

;; Eight periscope scripts from $1A080..$1A141. High-bit poses pause;
;; $FE selects the special one-scanline probe cell, and $FF ends the event.

; periscope-scripts : (vectorof (vectorof byte?))
;   Eight retail pose-command sequences, including hold, probe and end markers.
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

; periscope-start-x : (vectorof exact-nonnegative-integer?)
;   Eight word X coordinates at $1A162, before initialization adds 32 pixels.
(define periscope-start-x '#(32 0 96 128 208 224 240 298))

; periscope-start-y : (vectorof exact-nonnegative-integer?)
;   Eight word screen rows at $1A172, paired by site with periscope-start-x.
(define periscope-start-y '#(88 84 88 90 82 90 86 84))

;; Initialization reads $1A162 and sets half-width X = (table-x >> 1) + 16. Unlike the leaf's
;; $1BAFE, the periscope uses $1BB12, which doubles its X when calculating
;; the blitter address/shift. These are the PRE-(-32px) address coordinates,
;; also needed to look up the retail silhouette masks; the visible sprite
;; is positioned 32px to the left by scenery/render.rkt.

; periscope-positions : (vectorof (cons/c exact-nonnegative-integer? exact-nonnegative-integer?))
;   Eight retail destinations, with X expressed in blitter coordinates.
(define periscope-positions
  (for/vector ([x (in-vector periscope-start-x)] [y (in-vector periscope-start-y)])
    (cons (+ x 32) y)))

; background-force-periscope! : background-world? -> void?
;   Starts a diagnostic appearance with independently chosen script and destination indices.
(define (background-force-periscope! bg)
  (define position-index (rand! bg 8))
  (background-start-periscope! bg (rand! bg 8) position-index))

; background-start-periscope! : background-world? (integer-in 0 7) (integer-in 0 7) -> void?
;   Installs a periscope at the selected destination with its script cursor and timers reset.
(define (background-start-periscope! bg script-index position-index)
  (define pos (vector-ref periscope-positions position-index))
  (define script (vector-ref periscope-scripts script-index))
  (set-background-world-periscope!
   bg (periscope (car pos) (cdr pos) position-index script 0 0 #xfe 0 0)))

; background-periscope-frame : background-world? -> (or/c #f byte?)
;   Returns the active periscope pose or $FE probe marker; #f means no periscope is active.
(define (background-periscope-frame bg)
  (define p (background-world-periscope bg))
  (and p (periscope-frame p)))

; background-periscope-position : background-world? -> (or/c #f (cons/c exact-integer?
;     exact-integer?))
;   Returns the active periscope's blitter-coordinate pair, or #f when absent.
(define (background-periscope-position bg)
  (define p (background-world-periscope bg))
  (and p (cons (periscope-x p) (periscope-y p))))

; background-periscope-location-index : background-world? -> (or/c #f (integer-in 0 7))
;   Returns the active destination index, or #f between periscope appearances.
(define (background-periscope-location-index bg)
  (define p (background-world-periscope bg))
  (and p (periscope-location-index p)))

; background-periscope-wake-frame : background-world? -> (or/c #f (integer-in 0 6))
;   Returns the active wake-animation frame, or #f when no periscope is present.
(define (background-periscope-wake-frame bg)
  (define p (background-world-periscope bg))
  (and p (periscope-wake p)))

; background-periscope-probe? : background-world? -> boolean?
;   Reports whether the active periscope is displaying the $FE probe image.
(define (background-periscope-probe? bg)
  (equal? (background-periscope-frame bg) #xfe))

; advance-periscope! : periscope? exact-nonnegative-integer? -> boolean?
;   The same tick/hold/wake logic drives both the natural one-sprite event and the eight-sprite
;   diagnostic.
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

; step-periscope! : background-world? exact-nonnegative-integer? -> void?
;   Advances the active script and removes the periscope when its end marker is reached.
(define (step-periscope! bg tick)
  (define p (background-world-periscope bg))
  (when (and p (not (advance-periscope! p tick)))
    (set-background-world-periscope! bg #f)))

; make-periscope-showcase : -> periscope-showcase?
;   Eight independent retail scripts, each at one of the eight *original* destinations.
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

; periscope-showcase-step! : periscope-showcase? -> void?
;   Advances all eight diagnostic scripts once and clears completed slots.
(define (periscope-showcase-step! state)
  (define tick (add1 (periscope-showcase-tick state)))
  (set-periscope-showcase-tick! state tick)
  (for ([location (in-range 8)])
    (define p (vector-ref (periscope-showcase-sprites state) location))
    (when (and p (not (advance-periscope! p tick)))
      (vector-set! (periscope-showcase-sprites state) location #f)))
  (void))

; periscope-showcase-views : periscope-showcase? -> (listof periscope-view?)
;   Immutable records can be saved as frame snapshots while the eight mutable sprite states continue
;   stepping at the original 50 Hz.
(define (periscope-showcase-views state)
  ;; Immutable records can be saved as frame snapshots while the eight
  ;; mutable sprite states continue stepping at the original 50 Hz.
  (for/list ([p (in-vector (periscope-showcase-sprites state))]
             #:when p)
    (periscope-view (periscope-location-index p)
                    (periscope-x p) (periscope-y p)
                    (periscope-frame p) (periscope-wake p))))

; take-last-16 : (listof any/c) -> (listof any/c)
;   Keeps the newest sixteen list entries, preserving their chronological order.
(define (take-last-16 items)
  (define extra (- (length items) 16))
  (if (positive? extra) (list-tail items extra) items))

; commit-grounded-leaf! : background-world? grounded-leaf? -> void?
;   Adds a landed leaf and reproduces pixel erasure when reusing the oldest of sixteen slots.
(define (commit-grounded-leaf! bg leaf)
  (define history (background-world-grounded bg))
  ;; Retail paints the new two-row mark before restoring the old three-row
  ;; rectangle in the reused ring slot. Its overlap can erase the new mark.
  (when (>= (length history) 16)
    (define old (car history))
    (define old-left (- (* 16 (quotient (grounded-leaf-x old) 16)) 32))
    (define fresh-left (- (grounded-leaf-x leaf) 32))
    (define bits (grounded-leaf-mask leaf))
    (for* ([row (in-range 2)] [column (in-range 16)]
                              #:when (and (<= old-left (+ fresh-left column) (+ old-left 31))
                                          (<= (grounded-leaf-y old) (+ (grounded-leaf-y leaf) row)
                                              (+ (grounded-leaf-y old) 2))))
      (set! bits (bitwise-and bits (bitwise-not (arithmetic-shift 1 (+ (* 16 row) column))))))
    (set-grounded-leaf-mask! leaf bits))
  (set-background-world-grounded! bg (take-last-16 (append history (list leaf)))))

; step-leaf! : background-world? exact-nonnegative-integer? [(or/c #f (-> exact-integer?))] -> void?
;   Applies sampled horizontal drift and odd-tick descent, then records the leaf when it lands.
(define (step-leaf! bg tick [sample #f])
  (when (pair? (background-world-flying bg))
    (define leaf (car (background-world-flying bg)))
    (define (draw limit) (if sample (modulo (sample) limit) (rand! bg limit)))
    (define new-x (bitwise-and #xffff
                               (+ (flying-leaf-x leaf)
                                  (vector-ref leaf-drift (draw 16)))))
    (define signed-x (if (>= new-x #x8000) (- new-x #x10000) new-x))
    (set-flying-leaf-age! leaf (add1 (flying-leaf-age leaf)))
    (set-flying-leaf-x! leaf
                        (bitwise-and #xffff (if (< signed-x 242) (+ new-x 3) new-x)))
    (when (odd? tick)
      ;; $19D92..$19DB6: threshold 108..112, newly sampled on odd ticks.
      (define r (draw 8))
      (define stop-y (+ 108 (if (>= r 5) (bitwise-and r 3) r)))
      (define new-y (bitwise-and #xffff (add1 (flying-leaf-y leaf))))
      (set-flying-leaf-y! leaf new-y)
      (when (>= (if (>= new-y #x8000) (- new-y #x10000) new-y) stop-y)
        (set-background-world-flying! bg '())
        ;; $19BD8/$19C18: retain 16 landed leaves in a circular buffer.
        (commit-grounded-leaf!
         bg (grounded-leaf (flying-leaf-x leaf) (flying-leaf-y leaf) #xffffffff))))))

; background-force-leaf-pile! : background-world? -> void?
;   Reproducible diagnosis: all 16 original tree-side spawn columns, placed at retail landing
;   heights.
(define (background-force-leaf-pile! bg)
  ;; Reproducible diagnosis: all 16 original tree-side spawn columns, placed
  ;; at retail landing heights. The original wind would scatter them further.
  ;; This is a forced demonstration, not an invented automatic trigger.
  (set-background-world-flying! bg '())
  (set-background-world-grounded!
   bg (for/list ([entry (in-vector leaf-starts)] [n (in-naturals)])
        (grounded-leaf (car entry) (+ 108 (remainder n 4)) #xffffffff))))

; background-erase-crawler-trail! : background-world? exact-integer? exact-integer? -> void?
;   Retail $19904 restores the five scanlines of the previous type-3 sprite via $19B92.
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

; grounded-leaf-visible-parts : grounded-leaf? -> (listof (list/c exact-integer? exact-integer?
;     exact-nonnegative-integer? exact-nonnegative-integer? exact-positive-integer?
;     exact-positive-integer?))
;   Each element is (destination-x destination-y source-x source-y width height), suitable for
;   draw-atlas!, with the vanished pixels cut out.
(define (grounded-leaf-visible-parts leaf)
  ;; Each element is (destination-x destination-y source-x source-y width
  ;; height), suitable for draw-atlas!, with the vanished pixels cut out.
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

; background-force-worm! : background-world? -> void?
;   Stage 15's larger *leaf-eater* diagnostic is intentionally unchanged.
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

; background-step! : background-world? -> void?
;   Runs the standalone capture scheduler, including random spawns and the diagnostic leaf-eater.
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

; background-step-active! : background-world? exact-nonnegative-integer? byte? (-> byte?) -> void?
;   Advances existing leaf and periscope animations using the production scheduler's clock and draws.
(define (background-step-active! bg scenery-tick master sample)
  (set-background-world-tick! bg scenery-tick)
  (step-leaf! bg master sample)
  (step-periscope! bg master)
  (void))

(module+ test
  (require rackunit racket/list)

  ; b1 : background-world?
  ;   First seeded model used to compare two identical 600-tick diagnostic runs.
  (define b1 (make-background-world #:seed 123))

  ; b2 : background-world?
  ;   Independently created model with the same seed, expected to reproduce b1 exactly.
  (define b2 (make-background-world #:seed 123))
  (for ([_ (in-range 600)])
    (background-step! b1)
    (background-step! b2))
  (check-equal? b1 b2)
  (check-true (<= (length (background-world-grounded b1)) 16))
  (background-force-periscope! b1)
  (check-true (pair? (background-periscope-position b1)))
  (check-true (<= 0 (background-periscope-location-index b1) 7))

  ; saw-periscope-end? : boolean?
  ;   Records whether the forced periscope finishes within the bounded test run.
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

  ; showcase : periscope-showcase?
  ;   Eight-script diagnostic model used to verify destinations, visible poses and eventual
  ;   completion.
  (define showcase (make-periscope-showcase))
  (check-equal? (length (periscope-showcase-views showcase)) 8)
  (check-equal? (map periscope-view-location-index
                     (periscope-showcase-views showcase))
                '(0 1 2 3 4 5 6 7))

  ; seen-poses : (vectorof boolean?)
  ;   Per-destination flags recording whether a non-probe periscope pose was observed.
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

  ; leaf-test : background-world?
  ;   Two landed leaves used to check complete and partial erasure by a crawler trail.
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

  ; control : background-world?
  ;   Forced leaf pile used to verify that a nonoverlapping crawler leaves all pixels intact.
  (define control (make-background-world))
  (background-force-leaf-pile! control)
  (background-erase-crawler-trail! control 296 100)
  (check-true (andmap (lambda (leaf) (= (grounded-leaf-mask leaf) #xffffffff))
                      (background-world-grounded control)))
  ;; The source compares the wrapped X word as signed before its +3 nudge.

  ; raw : background-world?
  ;   Falling-leaf fixture whose X has bit 15 set, exercising signed comparison after word wrapping.
  (define raw (make-background-world))
  (set-background-world-flying! raw (list (flying-leaf #x8000 50 0 0 0)))
  (background-step-active! raw 1 2 (lambda () 0))
  (check-equal? (flying-leaf-x (car (background-world-flying raw))) #x8003)
  ;; Reusing a slot that covers the freshly landed leaf removes its pixels.

  ; overlap : background-world?
  ;   Full sixteen-leaf history arranged so reusing the oldest slot erases the newly landed leaf.
  (define overlap (make-background-world))
  (set-background-world-grounded!
   overlap (cons (grounded-leaf 267 108 #xffffffff)
                 (for/list ([n (in-range 15)])
                   (grounded-leaf (+ 300 n) 130 #xffffffff))))
  (set-background-world-flying! overlap (list (flying-leaf 267 107 0 0 0)))
  (background-step-active! overlap 1 1 (lambda () 0))
  (check-equal? (length (background-world-grounded overlap)) 16)
  (check-equal? (grounded-leaf-mask (last (background-world-grounded overlap))) 0))
