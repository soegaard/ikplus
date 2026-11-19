#lang racket

;;; Bonus / Ball / Masks
;; Load candidate ball opacity masks and perform mask-related geometry checks.

;; Research-only pixel-mask collision adapter for retail IK+ ball graphics.
;; $C32C calls $1BDBA to intersect each ball's four-plane opaque silhouette
;; with TWO separate 1-bit scene masks, yielding D0 and D1 contact results.
;;
;; IMPORTANT: masks extracted from the unpacked retail image are provisional:
;; bitmap memory may be further modified as the game initializes.  Validate
;; silhouettes against an emulator memory snapshot before pixel-perfect use.

(require json racket/runtime-path "world.rkt")

(provide load-candidate-ball-masks
         mask-intersects?
         ball-collision-hits
         world-apply-mask-collisions!)

; packaged-masks : path?
;   Extracted original ball-bitplane mask rows, indexed by design and animation phase.
(define-runtime-path packaged-masks "../../assets/bonus/ball/retail-ball-masks.json")

; load-candidate-ball-masks : [any/c] -> vector?
;   Decodes hexadecimal mask rows from JSON into nested design, animation-phase and row vectors.
(define (load-candidate-ball-masks [path packaged-masks])
  (define doc (call-with-input-file path read-json))
  (list->vector
   (for/list ([design (in-list (hash-ref doc 'masks))])
     (list->vector
      (for/list ([phase (in-list design)])
        (list->vector
         (for/list ([row (in-list phase)])
           (string->number row 16))))))))

;; scene-occupied? : screen-x screen-y -> any/c
;; Four 16-bit source bitplanes are ORed, as at $1BE9C-$1BEB2.
;; Horizontal MSB is the leftmost source pixel.

; mask-intersects? : any/c any/c any/c boolean? -> any/c
;   scene-occupied? : screen-x screen-y -> any/c Four 16-bit source bitplanes are ORed, as at
;   $1BE9C-$1BEB2.
(define (mask-intersects? mask16rows x0 y0 scene-occupied?)
  (for/or ([row (in-vector mask16rows)] [dy (in-naturals)])
    (for/or ([dx (in-range 16)])
      (and (not (zero? (bitwise-and row (arithmetic-shift #x8000 (- dx)))))
           (<= 0 (+ x0 dx) 319)
           (<= 0 (+ y0 dy) 199)
           (scene-occupied? (+ x0 dx) (+ y0 dy))))))

;; Separate D0 (fighter) / D1 (shield) contact booleans, in that order.
;; $C3B0-$C3BC skips tests outside horizontal [119,270), provided $6A5=0.
;; Pixel-mask scenes can be taken from emulator RAM buffers ($96CC,$96D0)
;; or constructed by a Skia/Racket scene compositor.

; ball-collision-hits : any/c any/c boolean? boolean? [#:apply-range-gate? boolean?] -> (or/c
;     (values any/c any/c) (values boolean? boolean?))
;   Separate D0 (fighter) / D1 (shield) contact booleans, in that order.
(define (ball-collision-hits b masks fighter-occupied? shield-occupied?
                             #:apply-range-gate? [gate? #t])
  ;; $C3B0's horizontal gate tests the unadjusted blitter register, NOT
  ;; the -32 pixel destination used for sprite and mask contact.
  (define x (ball-screen-x b))
  (define gate-x (ball-blitter-x b))
  (define y (ball-screen-y b))
  (define design (ball-sprite b))
  (define phase (ball-phase b))
  (if (and gate? (or (< gate-x #x77) (>= gate-x #x10e)))
      (values #f #f)
      (let ([bitmap (vector-ref (vector-ref masks design) phase)])
        (values (mask-intersects? bitmap x y fighter-occupied?)
                (mask-intersects? bitmap x y shield-occupied?)))))

;; Call before world-step!; $BA8E performs collision dispatch before motion.
;; Shield contact takes priority over fighter contact at $BAEA-$BB50.

; world-apply-mask-collisions! : any/c any/c boolean? boolean? -> any/c
;   Call before world-step!; $BA8E performs collision dispatch before motion.
(define (world-apply-mask-collisions! w masks fighter-occupied? shield-occupied?)
  (for ([slot (in-range 3 -1 -1)])
    (define b (vector-ref (world-balls w) slot))
    ;; $BADE-$BAE6: state bit 1 skips both contact branches; a deflected
    ;; projectile ($13) must not bounce back every tick inside the shield.
    (when (and b (not (world-hit? w))
               (zero? (bitwise-and (ball-flags b) #x02)))
      (let-values ([(fighter? shield?)
                    (ball-collision-hits b masks fighter-occupied?
                                         shield-occupied?)])
        (cond [shield? (world-deflect! w slot)]
              [fighter? (world-player-hit! w slot)]))))
  w)
