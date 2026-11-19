#lang racket

;;; Ball Bonus / Shield Tables and Collision Geometry

;; Checks the reconstructed shield transition tables and screen placement against the original pose
;; and blitter conventions. Exhaustive direction/state cases verify valid transitions, neutral
;; holding and preservation of the selected side under vertical-only input.
;;
;; Collision fixtures construct separate 320-by-200 fighter and shield bitplanes and place balls over
;; known overlapping pixels. They verify shield priority, one-time deflection, body-only failure,
;; continued draining, correct mirroring and the optional player-hit gate. Edge cases distinguish the
;; unadjusted blitter eligibility coordinate from the visible screen X.
;;
;; Run with raco test using the packaged collision masks; no native renderer is needed.

(require rackunit
         "../shield.rkt"
         "../world.rkt"
         "../collision.rkt")

(check-equal? (vector-length input-codes) 16)
(check-equal? (vector-length transitions) 63)
(check-equal? (vector-length views) 7)
(check-equal? (vector-length fighter-poses) 7)
(check-equal? (vector-length fighter-coarse-xs) 7)
(check-equal? (shield-state (make-shield)) 3)

;; The complete original $C530 fighter pose list and $C51B x table were
;; recovered after Stage 2. The $683 bit selects a mirrored drawing pointer.
;; The $3BFC destination offset is four bytes left of line 96 (32 pixels).
(for ([state (in-range 7)]
      [pose '(24 35 34 58 24 35 34)]
      [x '(112 112 112 112 144 144 144)]
      [mirrored? '(#t #t #t #t #f #f #f)])
  (define sh (shield state))
  (check-equal? (shield-fighter-frame sh) pose)
  (check-equal? (shield-fighter-screen-x sh) x)
  (check-equal? (shield-fighter-screen-y sh) 96)
  (check-equal? (shield-fighter-mirrored? sh) mirrored?))

;; The retail blitter gets 16px source columns at x=192, 224, and 208.
;; PNG extraction removed 0, 4, and 12 transparent pixels respectively.
;; The generic retail blitter also subtracts four destination bytes, so
;; the visible shield x positions are 32 pixels left of the source tables.
;; These tests guard against drifting the right-facing shield into the arm.
(for ([state (in-range 7)]
      [x '(144 144 144 148 188 188 188)]
      [y '(128 149 170 149 128 149 170)])
  (define sh (shield state))
  (check-equal? (shield-screen-x sh) x)
  (check-equal? (shield-screen-y sh) y))

;; At the original initial state, all eight joystick directions map to
;; the corresponding left/up/down, neutral, and right/up/down shield poses.
(for ([left?  '(#t #t #t #f #f #f #f #f #f)]
      [right? '(#f #f #f #f #f #f #t #t #t)]
      [up?    '(#t #f #f #t #f #f #t #f #f)]
      [down?  '(#f #f #t #f #f #t #f #f #t)]
      [expected '(0 1 2 0 3 2 4 5 6)])
  (define s (make-shield))
  (shield-step! s (joystick-nibble left? right? up? down?))
  (check-equal? (shield-state s) expected))

;; Pure up/down preserve which side was previously selected.

; s : shield?
;   Defender moved to the right side before testing that vertical input preserves the selected side.
(define s (make-shield))
(shield-step! s (joystick-nibble #f #t #f #f))
(check-equal? (shield-state s) 5)
(shield-step! s (joystick-nibble #f #f #t #f))
(check-equal? (shield-state s) 4)
(shield-step! s (joystick-nibble #f #f #f #t))
(check-equal? (shield-state s) 5)
(check-equal? (shield-screen-x s) 188)
(check-equal? (shield-screen-y s) 149)
(check-equal? (shield-view-index s) 2)

;; Neutral input holds the current state; all possible inputs stay in range.
(for ([state (in-range 7)])
  (define t (shield state))
  (shield-step! t 15)
  (check-equal? (shield-state t) state)
  (for ([nibble (in-range 16)])
    (define test (shield state))
    (shield-step! test nibble)
    (check-true (<= 0 (shield-state test) 6))))

;; Stage 28 composes separate native 320x200 one-bit fighter/shield buffers
;; from visible sprite coverage, then evaluates the retail $1BDBA word
;; intersections. The *live* original RAM coverage remains unverified.

; masks : masks?
;   Visible ball, shield and fighter coverage used by the collision regressions.
(define masks (load-visible-collision-masks))

; shield-world : world?
;   World containing an overlap with both shield and body, used to verify shield priority and one-time
;   deflection.
(define shield-world (make-world))

; shield-ball : ball?
;   Right-moving projectile positioned over the initial front shield and fighter coverage.
(define shield-ball (make-ball #:x 90 #:y 53 #:vx-raw #x0100
                               #:sprite 0 #:phase 0))
(check-equal? (ball-blitter-x shield-ball) 180)
(check-equal? (ball-screen-x shield-ball) 148)

; fighter-field : (values (integer-in 0 #xffffffff) (integer-in 0 #xffffffff))
;   Body and shield intersection bitfields for the same overlap; both must be nonzero before shield
;   priority is applied.
(define-values (fighter-field shield-field)
  (retail-collision-bits shield-ball (make-shield) masks))
(check-not-equal? shield-field 0)
(check-not-equal? fighter-field 0) ; D1 must take priority over D0.
(vector-set! (world-balls shield-world) 0 shield-ball)
(check-equal? (apply-retail-buffer-collisions! shield-world (make-shield) masks)
              '((shield 0)))
(check-equal? (ball-vx shield-ball) -256)
(check-equal? (ball-flags shield-ball) #x13)
(check-equal? (apply-retail-buffer-collisions! shield-world (make-shield) masks)
              '()) ; A previously deflected projectile cannot hit twice.

;; A ball striking fighter coverage but not shield coverage ends the round.
;; The horizontal input is the *blitter* coordinate (screen X + 32).

; target-world : world?
;   World with a body-only contact used to verify hit detection and continued ball draining.
(define target-world (make-world))
(vector-set! (world-balls target-world) 0
             (make-ball #:x 98 #:y 39 #:sprite 0 #:phase 0))

; body-field : (values (integer-in 0 #xffffffff) (integer-in 0 #xffffffff))
;   Body and shield intersection bitfields for a body-only overlap; the shield field must be zero.
(define-values (body-field no-shield-field)
  (retail-collision-bits (vector-ref (world-balls target-world) 0)
                         (make-shield) masks))
(check-not-equal? body-field 0)
(check-equal? no-shield-field 0)
(check-equal? (apply-retail-buffer-collisions! target-world (make-shield) masks)
              '((player 0)))
(check-true (world-hit? target-world))
;; A hit stops spawning while the existing balls continue moving.
(check-false (world-finished? target-world))

; hit-frame : exact-nonnegative-integer?
;   Simulation frame at the hit, saved to verify that motion still advances afterward.
(define hit-frame (world-frame target-world))
(world-step! target-world)
(check-equal? (world-frame target-world) (add1 hit-frame))

;; Only a correctly mirrored left/front fighter image occupies this region.
;; The bitplane-origin correction applies to both orientations.

; mirror-world : world?
;   World with a contact that exists only when the fighter mask is mirrored correctly.
(define mirror-world (make-world))
(vector-set! (world-balls mirror-world) 0
             (make-ball #:x 103 #:y 44 #:sprite 0 #:phase 0))
(check-equal? (apply-retail-buffer-collisions! mirror-world (make-shield) masks)
              '((player 0)))

; safe-world : world?
;   World with a body overlap used to check that disabling player-hit detection leaves the round
;   unhit.
(define safe-world (make-world))
(vector-set! (world-balls safe-world) 0
             (make-ball #:x 98 #:y 39 #:sprite 0 #:phase 0))
(check-equal? (apply-retail-buffer-collisions! safe-world (make-shield) masks
                                               #:player-hit? #f)
              '())
(check-false (world-hit? safe-world))

;; The eligibility test uses the *unadjusted* blitter coordinate even
;; though the actual pixels begin 32 pixels to the left.
(for ([coarse-x '(59 135)])
  (define outside (make-ball #:x coarse-x #:y 53 #:sprite 0 #:phase 0))
  (define-values (f s) (retail-collision-bits outside (make-shield) masks))
  (check-equal? (list f s) '(0 0)))

(displayln "IK+ retail shield-table tests passed")
