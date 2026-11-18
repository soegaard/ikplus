#lang racket

;;; Bonus / Ball / Tests / Ball Tests
;; Ball trajectories, spawns, wrapping and reference entropy behavior.
(require rackunit "../world.rkt" "../retail-entropy.rkt"
         "../masks.rkt")

;; The blitter's X is twice the coarse value plus the fractional high bit;
;; the actual sprite lies 32 screen pixels to its left ($1BB5C/$1BD04).

; p : any/c
;   Provides the p fixture used by the checks below.
(define p (make-ball #:x 4 #:vx-raw #x0100 #:gravity 0))
(check-equal? (ball-blitter-x p) 8)
(check-equal? (ball-screen-x p) -24)
(check-true (ball-step! p 1))
(check-equal? (ball-blitter-x p) 10)
(check-equal? (ball-screen-x p) -22)
(check-equal? (ball-phase p) 1)
(check-true (ball-step! p 2))
(check-equal? (ball-blitter-x p) 12)
(check-equal? (ball-screen-x p) -20)

;; 1.125 coarse units/tick -> 2.25 screen pixels/tick, exactly; the
;; on-screen one-pixel quantization makes individual frame steps alternate.

; q : any/c
;   Provides the q fixture used by the checks below.
(define q (make-ball #:x 4 #:vx-raw #x0120 #:gravity 0))
(for ([i (in-range 8)]) (ball-step! q (add1 i)))
(check-equal? (- (ball-screen-x q) -24) 18)
(check-equal? (ball-phase q) 8)

;; Reflection uses a coarse-byte y mirror; the fractional byte is preserved.

; bounce : any/c
;   Provides the bounce fixture used by the checks below.
(define bounce (make-ball #:y 84 #:vy-raw #x0100 #:gravity 0))
(ball-step! bounce 1)
(check-equal? (arithmetic-shift (ball-y bounce) -8) 85)
(check-equal? (ball-vy bounce) (- #x0100))
(check-equal? (ball-bounces bounce) 1)

;; Special ($31) ball: first rebound has half speed; second has double speed.

; special : any/c
;   Provides the special fixture used by the checks below.
(define special (make-ball #:y 84 #:vy-raw #x0100
                           #:gravity 0 #:flags #x31 #:sprite 1))
(ball-step! special 1)
(check-equal? (ball-vy special) (- #x0080))
(check-equal? (ball-flags special) #x21)
(set-ball-y! special (arithmetic-shift 84 8))
(set-ball-vy! special #x0100)
(ball-step! special 2)
(check-equal? (ball-vy special) (- #x0200))
(check-equal? (ball-flags special) #x31)
(for ([n (in-range 3 9)]) (ball-step! special n))
(check-equal? (ball-sprite special) 0) ; special flashes every 8 VBL ticks

;; Left-moving objects rotate the opposite way.

; left : any/c
;   Provides the left fixture used by the checks below.
(define left (make-ball #:x 50 #:vx-raw (- #x0100) #:gravity 0
                        #:phase 0))
(ball-step! left 1)
(check-equal? (ball-phase left) 8)

;; A shield deflection reverses horizontal velocity and changes ball state.

; w : any/c
;   Provides the w fixture used by the checks below.
(define w (make-world #:seed 1234))
(vector-set! (world-balls w) 0 (make-ball #:vx-raw #x0140))
(world-deflect! w 0)
(check-equal? (ball-vx (vector-ref (world-balls w) 0)) (- #x0140))
(check-equal? (ball-flags (vector-ref (world-balls w) 0)) #x13)

;; Same replacement PRNG seed produces a reproducible progression.

; wa : any/c
;   Provides the wa fixture used by the checks below.
(define wa (make-world #:seed 42))

; wb : any/c
;   Provides the wb fixture used by the checks below.
(define wb (make-world #:seed 42))
(for ([i (in-range 300)]) (world-step! wa) (world-step! wb))
(check-equal? (world-spawned wa) (world-spawned wb))
(check-equal? (world-snapshot wa) (world-snapshot wb))
(check-true (> (world-spawned wa) 0))

;; Opaque-bit test: bit 15 is the left pixel; the test checks scene occupancy.

; small-mask : vector?
;   Provides the small mask fixture used by the checks below.
(define small-mask (vector #x8000 #x4000))
(check-true (mask-intersects? small-mask 140 100
                              (lambda (x y) (and (= x 141) (= y 101)))))
(check-false (mask-intersects? small-mask 140 100
                               (lambda (x y) (and (= x 142) (= y 101)))))

; all-masks : any/c
;   Provides the all masks fixture used by the checks below.
(define all-masks (load-candidate-ball-masks))
(check-equal? (vector-length all-masks) 8)
(check-equal? (vector-length (vector-ref all-masks 0)) 9)
(check-equal? (vector-length (vector-ref (vector-ref all-masks 0) 0)) 12)

;; Actual $785C machine-code algorithm.  The fixtures below are produced by
;; independently replaying the retail image byte table, with original state
;; words zero and master ticks 1..16.  Set IKPLUS_IMAGE to test the original
;; image; no copyrighted image is bundled with this archive.

; image-path : any/c
;   Provides the image path fixture used by the checks below.
(define image-path (getenv "IKPLUS_IMAGE"))
(when image-path
  (let ([e (make-retail-entropy (file->bytes image-path))])
    (check-equal?
     (for/list ([frame (in-range 1 17)]) (retail-random-byte! e frame))
     '(183 190 135 0 230 200 128 112 88 198 56 64 241 36 81 192))
    (check-equal? (retail-entropy-counter e) 16)
    (check-equal? (retail-entropy-word-a e) (* 16 #x1b1))
    (check-equal? (retail-spawn-choice e #x12) #x21)
    (set-retail-entropy-byte-18869! e #xa5)
    (set-retail-entropy-byte-1886c! e #x11)
    (check-equal? (retail-spawn-choice e #x12)
                  (bitwise-and (+ (bitwise-xor #x21 #xa5) #x11) #xff))))

(displayln "IK+ fixed-point physics tests passed")
