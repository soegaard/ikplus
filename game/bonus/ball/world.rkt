#lang racket

;;; Ball Bonus / Four-Slot Projectile World

;; Owns ball spawning and difficulty progression above the shared projectile motion in
;; bonus/common/projectile.rkt. A world has four reusable slots, serviced from 3 down to 0 at 50 Hz,
;; followed by the spawn pass.
;;
;; Positions and velocities retain the original 8.8 representation. The world's speed and gravity
;; describe the next birth, while existing balls retain their own values. A wrapped distance
;; accumulator schedules births, choosing the highest free slot and ramping later speed/gravity
;; through difficulty gates. Spawning stops after 64 balls or a body hit; already active balls
;; continue draining. Entropy can come from a supplied Amiga snapshot or the independent seeded
;; generator.
;;
;; make-world creates a turn. world-step! runs a complete tick; world-begin-step!, world-step-slot!
;; and world-spawn! expose its ordered parts to the session. world-deflect! and world-player-hit!
;; apply classified contacts. world-finished? requires empty slots, and world-snapshot copies
;; screen-coordinate diagnostics without advancing motion.

(require "../common/projectile.rkt")

(require "retail-entropy.rkt")

;; IK+ (1988 Amiga) bouncing-ball physics reconstruction.
;;
;; Addresses and constants are from the *retail executable*, loaded at $0600.
;; See docs/reference/ANNOTATED.md.  Projectile integration, bounce response, rotation,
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

; pal-hz : exact-positive-integer?
;   Gives the original PAL service frequency in ticks per second.
(define pal-hz 50)

; PAL-HZ : exact-positive-integer?
;   Preserves the original public spelling of the 50 Hz service frequency.
(define PAL-HZ pal-hz)

;; The original holds four ordinary projectile slots (indices 0..3).
;; There is an additional scratch/index-4 position in the processing loop.
(struct world (frame balls speed gravity clock spawned rng entropy stopped? hit? difficulty)
  #:mutable #:transparent)
;; frame : exact-integer?
;;   Count of 50 Hz services; incremented before slots run.
;; balls : (vectorof (or/c #f ball?))
;;   Four mutable slots containing ball records or #f; serviced from 3 down to 0.
;; speed : exact-integer?
;;   Unsigned 8.8 speed assigned to the next spawned ball.
;; gravity : exact-integer?
;;   Raw vertical acceleration assigned to the next spawned ball.
;; clock : exact-integer?
;;   Unsigned 16-bit distance accumulator used to schedule the next spawn.
;; spawned : exact-integer?
;;   Number of projectiles emitted, capped at 64 before draining.
;; rng : exact-integer?
;;   Unsigned 32-bit state of the demonstration LCG.
;; entropy : (or/c #f retail-entropy?)
;;   A retail-entropy record, or #f to select the independent demonstration LCG.
;; stopped? : boolean?
;;   Whether the spawn limit has been reached; existing balls still drain.
;; hit? : boolean?
;;   Whether a player collision has stopped spawning.
;; difficulty : (or/c #f (integer-in 0 7))
;;   Optional 0..7 difficulty gate override; #f keeps the entropy-derived gate.

; make-world : [#:seed exact-integer?] [#:initial-frame exact-nonnegative-integer?] [#:difficulty
;     (or/c #f (integer-in 0 7))] [#:spawn-distance (integer-in 0 #xffff)] [#:retail-entropy (or/c #f
;     retail-entropy?)] -> world?
;   Creates empty slots and original initial speed/gravity, with optional replay entropy.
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

;; The *retail game's* random-number source at $785C and its state at
;; $18869/$1886C/$1886F are not reproduced here.  This LCG is a deterministic
;; replacement for demonstrations; it DOES NOT imply original spawn sequences.

; next-random-byte! : world? -> byte?
;   Consumes supplied retail entropy when present, otherwise advances the independent demonstration
;   LCG.
(define (next-random-byte! w)
  (if (world-entropy w)
      (retail-random-byte! (world-entropy w) (world-frame w))
      (let ([next (bitwise-and (+ (* (world-rng w) 1664525) 1013904223)
                               #xffffffff)])
        (set-world-rng! w next)
        (bitwise-and (arithmetic-shift next -24) #xff))))

; spawn-heights : (vectorof byte?)
;   Selects the initial coarse Y from the low three entropy bits at $C124.
(define spawn-heights '#(32 48 64 32 48 64 32 32)) ; $C124

; special-thresholds : (vectorof byte?)
;   Selects the first special ball slot for each difficulty gate at $C12C.
(define special-thresholds '#(4 3 3 4 2 1 0 1))  ; $C12C

; speed-thresholds : (vectorof byte?)
;   Caps the next spawn speed fraction for each difficulty gate at $C134.
(define speed-thresholds '#(64 96 128 160 192 224 224 0)) ; $C134

; find-free-slot : world? -> (or/c #f (integer-in 0 3))
;   Finds the highest numbered empty slot, preserving original processing priority.
(define (find-free-slot w)
  (for/first ([i (in-range 3 -1 -1)]
              #:when (not (vector-ref (world-balls w) i)))
    i))

;; $BF3E-$C122: accumulate distance, spawn, then ramp the next ball's speed.

; maybe-spawn! : world? -> void?
;   Accumulates travelled distance, then spawns into an available slot and ramps future speed and
;   gravity.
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

; world-begin-step! : world? -> void?
;   Increments the PAL frame counter before slot service, matching the VBL handler at $FAA.
(define (world-begin-step! w)
  ;; $FAA increments the frame counter in the VBL handler before $BA8E.
  (set-world-frame! w (add1 (world-frame w))))

; world-step-slot! : world? (integer-in 0 3) [#:on-floor (or/c #f (-> exact-integer? any/c))] -> void?
;   Steps one occupied slot, forwards its floor callback and clears it when motion leaves play.
(define (world-step-slot! w slot #:on-floor [on-floor #f])
  (define b (vector-ref (world-balls w) slot))
  (when (and b (not (ball-step! b (world-frame w) #:on-floor on-floor)))
    (vector-set! (world-balls w) slot #f)))

; world-spawn! : world? -> void?
;   Services the spawn distance only while neither a player hit nor the spawn limit has stopped it.
(define (world-spawn! w)
  (unless (or (world-hit? w) (world-stopped? w)) (maybe-spawn! w)))

; world-step! : world? -> world?
;   Advances one PAL tick, slots 3 down to 0, then spawning; returns the same mutable world.
(define (world-step! w)
  (world-begin-step! w)
  (for ([i (in-range 3 -1 -1)]) (world-step-slot! w i))
  (world-spawn! w)
  w)

;; The actual shield/fighter contact tests are performed by screen-mask code
;; at $C32C and $1BDBA, which is outside this physics-only reconstruction.
;; A caller may inject the observed contacts via the following transitions.

; world-deflect! : world? (integer-in 0 3) -> world?
;   Applies an injected shield contact by reversing horizontal velocity and setting flags to $13.
(define (world-deflect! w slot)
  (define b (vector-ref (world-balls w) slot))
  (when b
    (set-ball-vx! b (s16 (- (ball-vx b))))
    (set-ball-flags! b #x13))
  w)

; world-player-hit! : world? (integer-in 0 3) -> world?
;   Applies an injected body hit, stops spawning and sets hit-ball velocities and flags.
(define (world-player-hit! w slot)
  (define b (vector-ref (world-balls w) slot))
  (when b
    (set-ball-vy! b (if (world-hit? w) (s16 (- (ball-vy b))) 0))
    (set-ball-flags! b #x13)
    (set-world-hit?! w #t))
  w)

; world-finished? : world? -> boolean?
;   Reports completion only after spawning has stopped and every projectile slot has drained.
(define (world-finished? w)
  (and (or (world-hit? w) (world-stopped? w))
       (for/and ([b (in-vector (world-balls w))]) (not b))))

; world-snapshot : world? -> (listof (hash/c symbol? exact-integer?))
;   Copies occupied slots into screen-coordinate diagnostics without advancing the simulation.
(define (world-snapshot w)
  (for/list ([b (in-vector (world-balls w))] [i (in-naturals)] #:when b)
    (hash 'slot i 'x (ball-screen-x b) 'y (ball-screen-y b)
          'vx-raw (ball-vx b) 'vy-raw (ball-vy b)
          'sprite (ball-sprite b) 'phase (ball-phase b)
          'flags (ball-flags b) 'bounces (ball-bounces b))))
