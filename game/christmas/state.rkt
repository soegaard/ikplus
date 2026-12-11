#lang racket/base

;;; Christmas / Independent Decorative Clock

;; Tracks seasonal activation, its temporary notice and deterministic snow/light animation without
;; consuming gameplay entropy. The application advances this clock at accepted service boundaries, so
;; pause and manual stepping remain consistent with other presentation.
;;
;; christmas-state contains enablement, a cache revision, weather tick and notice countdown.
;; christmas-snapshot returns an immutable christmas-view. Forty-eight flakes follow fixed privately
;; seeded trajectories in sixteenths of a pixel, with a small sway table and wrapping into the
;; 320-by-200 courtyard; ten near flakes use larger stamps. Four light phases change every
;; twenty-five weather ticks.
;;
;; make-christmas-state and christmas-set-enabled! initialize/toggle the mode, restarting weather on
;; enable. christmas-step! advances time and notice lifetime. christmas-snowfall computes visible
;; snow-pixel values and christmas-light-phase chooses the bulb frame without mutating game models.

(provide make-christmas-state christmas-set-enabled! christmas-step!
         christmas-state-enabled? christmas-snapshot
         (struct-out christmas-view) (struct-out snow-pixel)
         christmas-snowfall christmas-light-phase)

(struct christmas-state ([enabled? #:mutable] [revision #:mutable]
                                              [weather-tick #:mutable] [notice-left #:mutable]))
;; enabled? : boolean?
;;   #t when seasonal artwork and music are requested.
;; revision : exact-nonnegative-integer?
;;   Counter incremented on each activation change so presentation caches can detect a new theme.
;; weather-tick : exact-nonnegative-integer?
;;   Decorative animation counter reset when Christmas mode is enabled.
;; notice-left : exact-nonnegative-integer?
;;   Remaining updates for the on/off announcement, reset to 100 on a mode change.
(struct christmas-view (enabled? revision weather-tick notice) #:transparent)
;; enabled? : boolean?
;;   Snapshot of whether seasonal artwork and music are requested.
;; revision : exact-nonnegative-integer?
;;   Activation-change counter copied into the presentation snapshot.
;; weather-tick : exact-nonnegative-integer?
;;   Decorative animation time copied into the presentation snapshot.
;; notice : (or/c #f string?)
;;   Temporary MERRY KICKMAS or CHRISTMAS OFF message, or #f after its countdown expires.
(struct snowflake (start-x start-y drift fall phase near?) #:transparent)
;; start-x : exact-integer?
;;   Initial horizontal position in sixteenths of a screen pixel.
;; start-y : exact-integer?
;;   Initial vertical position in sixteenths of a screen pixel.
;; drift : exact-integer?
;;   Signed horizontal motion per weather tick, in sixteenths of a pixel.
;; fall : exact-integer?
;;   Downward motion per weather tick, in sixteenths of a pixel.
;; phase : exact-integer?
;;   Initial index into the sixteen-step horizontal sway table.
;; near? : boolean?
;;   #t for the ten larger foreground flakes, which use a faster fall range.
(struct snow-pixel (x y near?) #:transparent)
;; x : exact-integer?
;;   Wrapped horizontal screen coordinate in the 320-pixel courtyard.
;; y : exact-integer?
;;   Wrapped vertical screen coordinate in the 200-pixel courtyard.
;; near? : boolean?
;;   Selects the larger foreground stamp instead of the one-pixel distant stamp.

; make-christmas-state : [boolean?] -> christmas-state?
;   Creates a fresh decorative clock and applies the requested initial activation state.
(define (make-christmas-state [enabled? #f])
  (define state (christmas-state #f 0 0 0))
  (christmas-set-enabled! state enabled?)
  state)

; christmas-set-enabled! : christmas-state? boolean? -> void?
;   Changes the mode, increments its revision and starts a notice; enabling also restarts the weather
;   clock.
(define (christmas-set-enabled! state enabled?)
  (unless (eq? (christmas-state-enabled? state) enabled?)
    (set-christmas-state-enabled?! state enabled?)
    (set-christmas-state-revision! state (add1 (christmas-state-revision state)))
    (when enabled? (set-christmas-state-weather-tick! state 0))
    (set-christmas-state-notice-left! state 100)))

;; The caller owns the 50 Hz service boundary, including explicit single steps.

; christmas-step! : christmas-state? [#:weather? boolean?] -> void?
;   The caller owns the 50 Hz service boundary, including explicit single steps.
(define (christmas-step! state #:weather? [weather? #t])
  (when (and weather? (christmas-state-enabled? state))
    (set-christmas-state-weather-tick! state (add1 (christmas-state-weather-tick state))))
  (define left (christmas-state-notice-left state))
  (when (positive? left) (set-christmas-state-notice-left! state (sub1 left))))

; christmas-snapshot : christmas-state? -> christmas-view?
;   Copies theme state into an immutable view and chooses the still-active announcement text.
(define (christmas-snapshot state)
  (define enabled? (christmas-state-enabled? state))
  (christmas-view enabled? (christmas-state-revision state) (christmas-state-weather-tick state)
                  (and (positive? (christmas-state-notice-left state))
                       (if enabled? "MERRY KICKMAS" "CHRISTMAS OFF"))))

;; One unit is 1/16 of a native pixel. Each flake follows a fixed route,
;; so missed or repeated paints have no effect on the next positions.

; flakes : (listof snowflake?)
;   Forty-eight reproducible snow trajectories generated from a private seed without consuming
;   gameplay randomness.
(define flakes
  (parameterize ([current-pseudo-random-generator (make-pseudo-random-generator)])
    (random-seed #x584d4153)
    (for/list ([i (in-range 48)])
      (define near? (< i 10))
      (snowflake (random (* 320 16)) (random (* 200 16))
                 (- (random 5) 2) (+ (if near? 5 3) (random 3))
                 (random 16) near?))))

; sway : (vectorof exact-integer?)
;   Sixteen-step horizontal oscillation table; each unit contributes half a screen pixel.
(define sway '#(0 1 2 3 4 4 3 2 0 -1 -2 -3 -4 -4 -3 -2))

; christmas-snowfall : exact-nonnegative-integer? -> (listof snow-pixel?)
;   Computes wrapped pixel positions from fixed trajectories and the weather tick without mutating
;   gameplay state.
(define (christmas-snowfall tick)
  (for/list ([flake (in-list flakes)])
    (define phase (modulo (+ (snowflake-phase flake) (quotient tick 8)) (vector-length sway)))
    (define x (+ (snowflake-start-x flake)
                 (* tick (snowflake-drift flake))
                 (* 8 (vector-ref sway phase))))
    (define y (+ (snowflake-start-y flake) (* tick (snowflake-fall flake))))
    (snow-pixel (modulo (arithmetic-shift x -4) 320)
                (modulo (arithmetic-shift y -4) 200)
                (snowflake-near? flake))))

; christmas-light-phase : exact-nonnegative-integer? -> (integer-in 0 3)
;   Selects one of four bulb phases, changing every twenty-five weather ticks.
(define (christmas-light-phase tick)
  (modulo (quotient tick 25) 4))
