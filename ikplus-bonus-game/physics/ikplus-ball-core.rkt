#lang racket

(require "ikplus-retail-entropy.rkt")

;; IK+ (1988 Amiga) bouncing-ball physics reconstruction.
;;
;; Addresses and constants are from the *retail executable*, loaded at $0600.
;; See ANNOTATED.md.  Projectile integration, bounce response, rotation,
;; velocity ramp and spawn scheduling reproduce the identified 68000 rules.
;;
;; The default PRNG is NOT the game's original entropy source.  Nor does this
;; module emulate the game's pixel-mask collision detector, sound or scoring.
;; Use world-deflect! / world-player-hit! to supply collision events.

(provide PAL-HZ
         (struct-out ball)
         (struct-out world)
         make-ball make-world
         ball-step! ball-motion-step! ball-blitter-x ball-screen-x ball-screen-y
         world-step! world-deflect! world-player-hit!
         world-begin-step! world-step-slot! world-spawn!
         world-snapshot world-finished?
         u16 s16)

(define PAL-HZ 50)

;; The original uses two bytes for each 8.8 fixed-point quantity.  Keeping
;; arithmetic in 16-bit integer form reproduces fractional carries and signed
;; velocity wraparound, without introducing floating-point rounding errors.
(define (u16 x) (bitwise-and x #xffff))
(define (s16 x)
  (define n (u16 x))
  (if (>= n #x8000) (- n #x10000) n))
(define (high-byte x) (bitwise-and (arithmetic-shift x -8) #xff))
(define (low-byte x) (bitwise-and x #xff))
(define (mask? flags mask) (not (zero? (bitwise-and flags mask))))

;; Positions x/y are unsigned 8.8; velocities vx/vy are signed 8.8.
;; x is in *half-width* logical units. $C2EE and $C370 combine the coarse
;; byte and fractional carry into the original blitter's full-pixel X. The
;; common $1BB5C/$1BD04 address adjustment subtracts four bitplane bytes,
;; or 32 screen pixels, before drawing/testing the projectile silhouette.
;; y is in screen pixels (with +96 display offset, cf. $C2C6).
(struct ball (x y vx vy gravity floor flags sprite phase bounces)
  #:mutable #:transparent)

;; The original holds four ordinary projectile slots (indices 0..3).
;; There is an additional scratch/index-4 position in the processing loop.
(struct world (frame balls speed gravity clock spawned rng entropy stopped? hit? difficulty)
  #:mutable #:transparent)

(define (make-ball #:x [x 4]
                   #:y [y 32]
                   #:vx-raw [vx-raw #x0080]
                   #:vy-raw [vy-raw 0]
                   #:gravity [gravity #x0c]
                   #:floor [floor 85]
                   #:flags [flags #x01]
                   #:sprite [sprite 0]
                   #:phase [phase 0])
  (ball (u16 (arithmetic-shift x 8))
        (u16 (arithmetic-shift y 8))
        (s16 vx-raw) (s16 vy-raw)
        gravity floor flags sprite phase 0))

(define (make-world #:seed [seed #x1988]
                    #:initial-frame [initial-frame 0]
                    #:difficulty [difficulty #f]
                    #:spawn-distance [distance 0]
                    #:retail-entropy [entropy #f])
  (unless (or (not entropy) (retail-entropy? entropy))
    (raise-argument-error 'make-world "(or/c #f retail-entropy?)" entropy))
  (unless (or (not difficulty) (and (exact-integer? difficulty) (<= 0 difficulty 7)))
    (raise-argument-error 'make-world "#f or an integer in [0,7]" difficulty))
  (unless (and (exact-integer? distance) (<= 0 distance #xffff))
    (raise-argument-error 'make-world "unsigned 16-bit spawn distance" distance))
  (world initial-frame (make-vector 4 #f)
         #x0080  ; $8D4:$8D3, initially 0.5 internal units/tick
         #x0c    ; $8DF: vertical acceleration = 12/256 px/tick^2
         distance ; $8D6:$8D5: spawn distance accumulator
         0       ; $69C: number spawned
         (bitwise-and seed #xffffffff)
         entropy
         #f #f difficulty))

(define (ball-blitter-x b)
  (+ (* 2 (high-byte (ball-x b)))
     (if (mask? (low-byte (ball-x b)) #x80) 1 0)))

(define (ball-screen-x b)
  (- (ball-blitter-x b) 32))

(define (ball-screen-y b)
  (+ 96 (high-byte (ball-y b))))

;; $BEB2, $BF02, $BF20: negate and halve signed 8.8 velocities.
(define (halve-vertical! b)
  (set-ball-vy! b (arithmetic-shift (s16 (ball-vy b)) -1)))
(define (halve-horizontal! b)
  (set-ball-vx! b (arithmetic-shift (s16 (ball-vx b)) -1)))

;; $BD3E-$BE56: bounce with coarse-byte positional reflection.
;; The special $31 state alternately halves and doubles rebound velocity.
(define (ground-bounce! b on-floor)
  (define y0 (ball-y b))
  (define coarse (high-byte y0))
  (set-ball-y! b
               (bitwise-ior
                (arithmetic-shift
                 (bitwise-and (- (* 2 (ball-floor b)) coarse) #xff) 8)
                (low-byte y0)))
  (set-ball-vy! b (s16 (- (ball-vy b))))
  (unless (zero? (ball-vy b))
    (set-ball-bounces! b (add1 (ball-bounces b))))
  (when on-floor (on-floor (ball-vy b)))

  (let ([flags (ball-flags b)])
    (when (mask? flags #x08)
      (halve-vertical! b))
    (cond
      [(mask? flags #x20)
       (if (mask? flags #x10)
           (begin
             (halve-vertical! b)
             (set-ball-flags! b (bitwise-and flags #xef)))
           (begin
             (set-ball-vy! b (s16 (* 2 (ball-vy b))))
             (set-ball-flags! b (bitwise-ior flags #x30))))]
      [(mask? flags #x10)
       (halve-vertical! b)
       (set-ball-flags! b (bitwise-and flags #xef))]))
  (when (mask? (ball-flags b) #x04)
    (halve-horizontal! b)))

;; Returns #t while ball remains in flight; #f once past a side boundary.
;; $BCDC-$BEB0 (movement), $BC64-$BCD2 (rotation and flashing).
(define (ball-motion-step! b #:on-floor [on-floor #f])
  (set-ball-vy! b (s16 (+ (ball-vy b) (ball-gravity b))))
  (set-ball-y! b (u16 (+ (ball-y b) (ball-vy b))))
  (define y (high-byte (ball-y b)))
  (define in-play?
    (cond [(>= y (ball-floor b)) (ground-bounce! b on-floor) #t]
          ;; $BE5C: this check is reached only without a floor reflection.
          [else (< y #x68)]))
  (when in-play? (set-ball-x! b (u16 (+ (ball-x b) (ball-vx b)))))
  (define x-coarse (high-byte (ball-x b)))
  (and in-play? (>= x-coarse 3) (< x-coarse #xb7)))

(define (ball-step! b frame #:on-floor [on-floor #f])
  (define visible? (ball-motion-step! b #:on-floor on-floor))
  (let ()
    (set-ball-phase! b
                     (modulo (+ (ball-phase b)
                                (if (negative? (ball-vx b)) -1 1)) 9))
    ;; For special state $31, table $BCD4 exchanges sprites 0 & 1.
    (when (and (mask? (ball-flags b) #x20)
               (zero? (bitwise-and frame 7)))
      (cond [(= (ball-sprite b) 0) (set-ball-sprite! b 1)]
            [(= (ball-sprite b) 1) (set-ball-sprite! b 0)]))
    visible?))

;; The *retail game's* random-number source at $785C and its state at
;; $18869/$1886C/$1886F are not reproduced here.  This LCG is a deterministic
;; replacement for demonstrations; it DOES NOT imply original spawn sequences.
(define (next-random-byte! w)
  (if (world-entropy w)
      (retail-random-byte! (world-entropy w) (world-frame w))
      (let ([next (bitwise-and (+ (* (world-rng w) 1664525) 1013904223)
                               #xffffffff)])
        (set-world-rng! w next)
        (bitwise-and (arithmetic-shift next -24) #xff))))

(define spawn-heights '#(32 48 64 32 48 64 32 32)) ; $C124
(define special-thresholds '#(4 3 3 4 2 1 0 1))  ; $C12C
(define speed-thresholds '#(64 96 128 160 192 224 224 0)) ; $C134

(define (find-free-slot w)
  (for/first ([i (in-range 3 -1 -1)]
              #:when (not (vector-ref (world-balls w) i)))
    i))

;; $BF3E-$C122: accumulate distance, spawn, then ramp the next ball's speed.
(define (maybe-spawn! w)
  (cond
    [(< (high-byte (world-clock w)) #x2c)
     (set-world-clock! w (u16 (+ (world-clock w) (world-speed w))))]
    [else
     (let ([slot (find-free-slot w)])
       (when slot
         (if (>= (world-spawned w) 64)
           (set-world-stopped?! w #t)
           (let* ([entry (if (world-entropy w)
                             (retail-spawn-choice (world-entropy w)
                                                  (world-frame w))
                             (next-random-byte! w))]
                  [initial-y (vector-ref spawn-heights (bitwise-and entry 7))]
                  [right? (mask? entry #x80)]
                  [vx (if right? (- (world-speed w)) (world-speed w))]
                  [sprite (bitwise-and (next-random-byte! w) 7)]
                  ;; With no override, preserve the retail-memory and practice RNG paths.
                  [gate-index (or (world-difficulty w)
                                  (bitwise-and
                                   (if (world-entropy w)
                                       (retail-entropy-byte-8e8 (world-entropy w))
                                       (next-random-byte! w)) 7))]
                  [special? (>= slot (vector-ref special-thresholds gate-index))]
                  [special-height
                   (vector-ref spawn-heights
                               (if (world-entropy w)
                                   (retail-special-height-index
                                    (world-entropy w) (world-frame w))
                                   (bitwise-and (world-frame w) 1)))]
                  [b (make-ball #:x (if right? #xb6 4)
                                #:y (if special? special-height initial-y)
                                #:vx-raw vx
                                #:gravity (world-gravity w)
                                #:flags (if special? #x31 #x01)
                                #:sprite (if special? 1 sprite)
                                #:phase (if special? 0 sprite))])
             (vector-set! (world-balls w) slot b)
             (set-world-spawned! w (add1 (world-spawned w)))
             (set-world-clock! w 0)

             ;; Increase speed subject to the original threshold lookup.
             (let ([coarse-speed (high-byte (world-speed w))]
                   [speed-fraction (low-byte (world-speed w))])
               (when (or (< coarse-speed 1)
                         (< speed-fraction
                            (vector-ref speed-thresholds gate-index)))
                 (set-world-speed! w (u16 (+ (world-speed w) 8)))))
             (when (< (world-gravity w) #x38)
               (set-world-gravity! w (add1 (world-gravity w))))))))]))

(define (world-begin-step! w)
  ;; $FAA increments the frame counter in the VBL handler before $BA8E.
  (set-world-frame! w (add1 (world-frame w))))

(define (world-step-slot! w slot #:on-floor [on-floor #f])
  (define b (vector-ref (world-balls w) slot))
  (when (and b (not (ball-step! b (world-frame w) #:on-floor on-floor)))
    (vector-set! (world-balls w) slot #f)))

(define (world-spawn! w)
  (unless (or (world-hit? w) (world-stopped? w)) (maybe-spawn! w)))

(define (world-step! w)
  (world-begin-step! w)
  (for ([i (in-range 3 -1 -1)]) (world-step-slot! w i))
  (world-spawn! w)
  w)

;; The actual shield/fighter contact tests are performed by screen-mask code
;; at $C32C and $1BDBA, which is outside this physics-only reconstruction.
;; A caller may inject the observed contacts via the following transitions.
(define (world-deflect! w slot)
  (define b (vector-ref (world-balls w) slot))
  (when b
    (set-ball-vx! b (s16 (- (ball-vx b))))
    (set-ball-flags! b #x13))
  w)

(define (world-player-hit! w slot)
  (define b (vector-ref (world-balls w) slot))
  (when b
    (set-ball-vy! b (if (world-hit? w) (s16 (- (ball-vy b))) 0))
    (set-ball-flags! b #x13)
    (set-world-hit?! w #t))
  w)

(define (world-finished? w)
  (and (or (world-hit? w) (world-stopped? w))
       (for/and ([b (in-vector (world-balls w))]) (not b))))

(define (world-snapshot w)
  (for/list ([b (in-vector (world-balls w))] [i (in-naturals)] #:when b)
    (hash 'slot i 'x (ball-screen-x b) 'y (ball-screen-y b)
          'vx-raw (ball-vx b) 'vy-raw (ball-vy b)
          'sprite (ball-sprite b) 'phase (ball-phase b)
          'flags (ball-flags b) 'bounces (ball-bounces b))))
