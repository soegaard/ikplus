#lang racket/base

;;; Title / Opening Particle Motion

;; Recreates the title's opening point effect directly in the planar screen. Three hundred reusable
;; particle records avoid rebuilding the collection each tick, while later stages reduce the active
;; set to twenty-five and eventually retain trails.
;;
;; Particle positions and velocities use sixty-fourths of a logical pixel. Each record also keeps the
;; previous pixel's word offset and bit mask for erasure. Reset chooses an original start pattern and
;; bounded random velocities; reflected motion reverses velocity at half-open boundaries without
;; moving beyond them. Late redirection uses sign-preserving random speeds or original direction
;; tables.
;;
;; make-particles allocates records, particles-reset! initializes a launch pattern,
;; particles-redirect! changes the active paths, and particles-step! erases/draws according to the
;; stage tick. The title model owns palette wipes and the service schedule around this pixel effect.

(require "bank.rkt" "planar.rkt" "../game/random.rkt")

(provide make-particles particles-reset! particles-redirect! particles-step!
         (struct-out particle))

(struct particle (x y dx dy mask offset) #:mutable #:transparent)
;; x : exact-integer?
;;   Horizontal position in sixty-fourths of a native screen pixel.
;; y : exact-integer?
;;   Vertical position in sixty-fourths of a native screen pixel.
;; dx : exact-integer?
;;   Signed horizontal displacement per particle update, in sixty-fourths of a pixel.
;; dy : exact-integer?
;;   Signed vertical displacement per particle update, in sixty-fourths of a pixel.
;; mask : exact-integer?
;;   Sixteen-bit mask marking the particle's previously drawn pixel for erasure on its next update.
;; offset : exact-integer?
;;   Address of the previous pixel's word relative to bitplane 0; drawing adds 120 bytes to reach
;;   bitplane 3.

; make-particles : -> (vectorof particle?)
;   Allocates three hundred reusable particle records with empty previous-pixel masks.
(define (make-particles)
  (build-vector 300 (lambda (_) (particle 0 0 0 0 0 0))))

; candidate : (integer-in 0 #xffff) -> (integer-in -256 255)
;   Converts a random word's low byte and sign bit into the original signed velocity candidate.
(define (candidate word)
  (- (u8 word) (if (bitwise-bit-set? word 15) 256 0)))

; particles-reset! : (vectorof particle?) title-bank? title-random? (integer-in 0 3) -> void?
;   Places particles in the selected original start pattern and draws bounded random velocities,
;   clearing previous-pixel bookkeeping.
(define (particles-reset! particles bank rng selector)
  (define patterns (title-bank-data bank 'TitleParticleStartPatterns))
  (define pointers (title-bank-data bank 'TitleParticleStartPatternPointers))
  (define start (- (be32 pointers (* 4 selector)) #x2edc))
  (define budget 60000)
  (for ([p (in-vector particles)] [counter (in-range 299 -1 -1)])
    (define component (+ start (bitwise-and counter 6)))
    (set-particle-x! p (be16 patterns component))
    (set-particle-y! p (be16 patterns (+ component 8)))
    (let choose-velocity ()
      (when (zero? budget) (error 'particles-reset! "random draw budget exhausted"))
      (set! budget (sub1 budget))
      (define dx (candidate (random-word! rng)))
      (define dy (candidate (random-word! rng)))
      (define ax (abs dx))
      (define ay (abs dy))
      (if (and (>= (bitwise-ior ax ay) 32) (<= (s16 (* ax ay)) #x2000))
          (begin
            (set-particle-dx! p (arithmetic-shift dx -1))
            (set-particle-dy! p (arithmetic-shift dy -1)))
          (choose-velocity)))
    (set-particle-mask! p 0)
    (set-particle-offset! p 0)))

; particles-redirect! : (vectorof particle?) title-bank? title-random? -> void?
;   Redirects the first twenty-five particles using either sign-preserving random speeds or one of two
;   original direction tables.
(define (particles-redirect! particles bank rng)
  (define selector (random-byte! rng))
  (cond
    [(bitwise-bit-set? selector 7)
     (define (new-speed old)
       (define speed (bitwise-ior #x20 (bitwise-and (random-byte! rng) #x7f)))
       (if (negative? old) (- speed) speed))
     (for ([p (in-vector particles 0 25)])
       (set-particle-dx! p (new-speed (particle-dx p)))
       (set-particle-dy! p (new-speed (particle-dy p))))]
    [else
     (define directions
       (title-bank-words bank (if (bitwise-bit-set? selector 2)
                                  'TitleParticleDirectionSetB 'TitleParticleDirectionSetA)))
     (for ([p (in-vector particles 0 25)])
       (define i (arithmetic-shift (bitwise-and (random-byte! rng) #xc) -1))
       (set-particle-dx! p (s16 (vector-ref directions i)))
       (set-particle-dy! p (s16 (vector-ref directions (add1 i)))))]))

; position-step : exact-integer? exact-integer? exact-integer? exact-integer? -> (values
;     exact-integer? exact-integer?)
;   Moves within a half-open coordinate interval, or keeps the old position and reverses velocity at a
;   boundary.
(define (position-step p v low high)
  (define candidate (+ p v))
  (if (<= low candidate (sub1 high)) (values candidate v) (values p (- v))))

; particles-step! : (vectorof particle?) title-bank? bytes? exact-integer? -> void?
;   Erases previous pixels and advances reflected motion; later stages retain only twenty-five
;   particles and then leave trails.
(define (particles-step! particles bank screen stage-tick)
  (define tick (s16 stage-tick))
  (define leading-only? (>= tick 300))
  (define trail? (>= tick 390))
  (define masks (title-bank-words bank 'TitleParticleBitMasks))
  (for ([p (in-vector particles)] [i (in-naturals)])
    (define old (+ 120 (particle-offset p)))
    (define mask (particle-mask p))
    (be16-set! screen old (bitwise-and (be16 screen old) (bitwise-not mask)))
    (when (or (not leading-only?) (< i 25))
      (when trail? (be16-set! screen old (bitwise-ior (be16 screen old) mask)))
      (define-values (x dx) (position-step (particle-x p) (particle-dx p) #x1540 #x3980))
      (define-values (y dy) (position-step (particle-y p) (particle-dy p) #x0b40 #x2580))
      (define px (arithmetic-shift x -6))
      (define py (arithmetic-shift y -6))
      (define offset (+ (* py 160) (* 2 (arithmetic-shift px -4))))
      (define bit (vector-ref masks (bitwise-and px 15)))
      (set-particle-x! p x)
      (set-particle-y! p y)
      (set-particle-dx! p dx)
      (set-particle-dy! p dy)
      (set-particle-mask! p bit)
      (set-particle-offset! p offset)
      (define at (+ 120 offset))
      (be16-set! screen at (bitwise-ior (be16 screen at) bit)))))
