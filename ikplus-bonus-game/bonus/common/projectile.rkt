#lang racket

;;; Bonus / Shared Fixed-Point Projectile Motion

;; Implements the original bouncing-object arithmetic reused by balls, the dropped shield and bomb
;; fragments. The ball structure is the common motion record even when the object is not drawn as a
;; ball.
;;
;; X/Y positions are unsigned wrapped 8.8 words and velocities are signed 8.8 values per 50 Hz tick.
;; Horizontal units are half-width: screen X doubles the coarse value, keeps its fractional carry and
;; subtracts 32 pixels; screen Y adds 96 to the coarse byte. Motion applies gravity, vertical
;; reflection and horizontal movement in the original order. Floor reflection preserves the
;; fractional Y byte, with flag-dependent signed halving and other rebound behavior.
;;
;; make-ball constructs motion state. ball-motion-step! advances geometry and reports floor
;; contact/retirement; ball-step! also advances ball rotation and flashing. Coordinate helpers expose
;; drawing positions. u16/s16 and byte helpers make the wrapping rules explicit, including signed
;; interpretation of unmasked inputs.

(provide (struct-out ball) make-ball ball-blitter-x ball-screen-x ball-screen-y
         ball-motion-step! ball-step! u16 s16 high-byte low-byte mask?)

;; The original uses two bytes for each 8.8 fixed-point quantity.  Keeping
;; arithmetic in 16-bit integer form reproduces fractional carries and signed
;; velocity wraparound, without introducing floating-point rounding errors.

; u16 : exact-integer? -> (integer-in 0 65535)
;   Wraps an integer to the unsigned word used by projectile positions.
(define (u16 x) (bitwise-and x #xffff))

; s16 : exact-integer? -> (integer-in -32768 32767)
;   Masks to a word, then interprets its sign bit; unlike game/number s16, accepts unmasked inputs.
(define (s16 x)
  (define n (u16 x))
  (if (>= n #x8000) (- n #x10000) n))

; high-byte : exact-integer? -> byte?
;   Extracts bits 8 through 15 of a wrapped position or velocity.
(define (high-byte x) (bitwise-and (arithmetic-shift x -8) #xff))

; low-byte : exact-integer? -> byte?
;   Extracts the fractional low byte of an 8.8 quantity.
(define (low-byte x) (bitwise-and x #xff))

; mask? : exact-integer? exact-integer? -> boolean?
;   Reports whether flags share any set bit with the mask.
(define (mask? flags mask) (not (zero? (bitwise-and flags mask))))

;; Positions x/y are unsigned 8.8; velocities vx/vy are signed 8.8.
;; x is in *half-width* logical units. $C2EE and $C370 combine the coarse
;; byte and fractional carry into the original blitter's full-pixel X. The
;; common $1BB5C/$1BD04 address adjustment subtracts four bitplane bytes,
;; or 32 screen pixels, before drawing/testing the projectile silhouette.
;; y is in screen pixels (with +96 display offset, cf. $C2C6).
(struct ball (x y vx vy gravity floor flags sprite phase bounces)
  #:mutable #:transparent)
;; x : exact-integer?
;;   Unsigned wrapped 8.8 position in half-width units; drawing subtracts 32 screen pixels.
;; y : exact-integer?
;;   Unsigned wrapped 8.8 position; drawing adds 96 screen pixels.
;; vx : exact-integer?
;;   Signed 8.8 horizontal velocity per 50 Hz service tick.
;; vy : exact-integer?
;;   Signed 8.8 vertical velocity per 50 Hz service tick.
;; gravity : exact-integer?
;;   Raw 8.8 vertical acceleration added each tick.
;; floor : exact-integer?
;;   Coarse Y byte of the bounce plane, before the 96-pixel display offset.
;; flags : exact-integer?
;;   Original bit flags; collision and deflection retain their bit meanings.
;; sprite : exact-integer?
;;   Ball artwork variant index, normally 0 through 7.
;; phase : exact-integer?
;;   Animation phase index.
;; bounces : exact-integer?
;;   Count of floor reflections with nonzero reflected vertical velocity.

; make-ball : [#:x exact-integer?] [#:y exact-integer?] [#:vx-raw exact-integer?] [#:vy-raw
;     exact-integer?] [#:gravity exact-integer?] [#:floor exact-integer?] [#:flags exact-integer?]
;     [#:sprite exact-integer?] [#:phase exact-integer?] -> ball?
;   Builds a projectile from whole-unit positions and raw velocities, with zero completed bounces.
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

; ball-blitter-x : ball? -> exact-nonnegative-integer?
;   Converts half-width 8.8 X to full blitter pixels, retaining its half-unit carry.
(define (ball-blitter-x b)
  (+ (* 2 (high-byte (ball-x b)))
     (if (mask? (low-byte (ball-x b)) #x80) 1 0)))

; ball-screen-x : ball? -> exact-integer?
;   Subtracts the original four-byte bitplane offset, or 32 screen pixels, from blitter X.
(define (ball-screen-x b)
  (- (ball-blitter-x b) 32))

; ball-screen-y : ball? -> exact-nonnegative-integer?
;   Adds the 96-pixel display offset to the coarse unsigned Y byte.
(define (ball-screen-y b)
  (+ 96 (high-byte (ball-y b))))

;; $BEB2, $BF02, $BF20: negate and halve signed 8.8 velocities.

; halve-vertical! : ball? -> void?
;   Arithmetically shifts signed vertical velocity right once, retaining the original rounding.
(define (halve-vertical! b)
  (set-ball-vy! b (arithmetic-shift (s16 (ball-vy b)) -1)))

; halve-horizontal! : ball? -> void?
;   Arithmetically shifts signed horizontal velocity right once after a damped floor bounce.
(define (halve-horizontal! b)
  (set-ball-vx! b (arithmetic-shift (s16 (ball-vx b)) -1)))

;; $BD3E-$BE56: bounce with coarse-byte positional reflection.
;; The special $31 state alternately halves and doubles rebound velocity.

; ground-bounce! : ball? (or/c #f (-> exact-integer? any/c)) -> void?
;   Reflects coarse Y and signed velocity, calls on-floor with the reflected velocity, then applies
;   flag damping.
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

; ball-motion-step! : ball? [#:on-floor (or/c #f (-> exact-integer? any/c))] -> boolean?
;   Applies gravity, Y reflection and X motion in original order; returns false when the projectile
;   leaves play.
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

; ball-step! : ball? exact-integer? [#:on-floor (or/c #f (-> exact-integer? any/c))] -> boolean?
;   Advances shared motion and ball rotation/flashing for the supplied PAL tick, returning whether
;   it remains visible.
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
