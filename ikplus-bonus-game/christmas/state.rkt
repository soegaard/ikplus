#lang racket/base

;;; Christmas / State
;; Seasonal enablement and deterministic animation state.

(provide make-christmas-state christmas-set-enabled! christmas-step!
         christmas-state-enabled? christmas-snapshot
         (struct-out christmas-view) (struct-out snow-pixel)
         christmas-snowfall christmas-light-phase)

(struct christmas-state ([enabled? #:mutable] [revision #:mutable]
                                              [weather-tick #:mutable] [notice-left #:mutable]))
;; enabled? : boolean?
;;   Whether enabled.
;; revision : exact-nonnegative-integer?
;;   Revision identifying the current state/publication.
;; weather-tick : exact-nonnegative-integer?
;;   Weather tick retained by the christmas state record.
;; notice-left : exact-nonnegative-integer?
;;   Notice left retained by the christmas state record.
(struct christmas-view (enabled? revision weather-tick notice) #:transparent)
;; enabled? : boolean?
;;   Whether enabled.
;; revision : exact-nonnegative-integer?
;;   Revision identifying the current state/publication.
;; weather-tick : exact-nonnegative-integer?
;;   Weather tick retained by the christmas view record.
;; notice : (or/c #f string?)
;;   Notice retained by the christmas view record.
(struct snowflake (start-x start-y drift fall phase near?) #:transparent)
;; start-x : exact-integer?
;;   Start x retained by the snowflake record.
;; start-y : exact-integer?
;;   Start y retained by the snowflake record.
;; drift : exact-integer?
;;   Drift retained by the snowflake record.
;; fall : exact-integer?
;;   Fall retained by the snowflake record.
;; phase : exact-integer?
;;   Phase retained by the snowflake record.
;; near? : boolean?
;;   Whether near.
(struct snow-pixel (x y near?) #:transparent)
;; x : exact-integer?
;;   X in the coordinate system of this record’s producer.
;; y : exact-integer?
;;   Y in the coordinate system of this record’s producer.
;; near? : boolean?
;;   Whether near.

; make-christmas-state : [boolean?] -> any/c
;   Creates christmas state for the supplied arguments.
(define (make-christmas-state [enabled? #f])
  (define state (christmas-state #f 0 0 0))
  (christmas-set-enabled! state enabled?)
  state)

; christmas-set-enabled! : any/c boolean? -> void?
;   Applies christmas set enabled to the supplied mutable state.
(define (christmas-set-enabled! state enabled?)
  (unless (eq? (christmas-state-enabled? state) enabled?)
    (set-christmas-state-enabled?! state enabled?)
    (set-christmas-state-revision! state (add1 (christmas-state-revision state)))
    (when enabled? (set-christmas-state-weather-tick! state 0))
    (set-christmas-state-notice-left! state 100)))

;; The caller owns the 50 Hz service boundary, including explicit single steps.

; christmas-step! : any/c [#:weather? boolean?] -> void?
;   The caller owns the 50 Hz service boundary, including explicit single steps.
(define (christmas-step! state #:weather? [weather? #t])
  (when (and weather? (christmas-state-enabled? state))
    (set-christmas-state-weather-tick! state (add1 (christmas-state-weather-tick state))))
  (define left (christmas-state-notice-left state))
  (when (positive? left) (set-christmas-state-notice-left! state (sub1 left))))

; christmas-snapshot : any/c -> christmas-view?
;   Returns christmas snapshot for the supplied state or lookup arguments.
(define (christmas-snapshot state)
  (define enabled? (christmas-state-enabled? state))
  (christmas-view enabled? (christmas-state-revision state) (christmas-state-weather-tick state)
                  (and (positive? (christmas-state-notice-left state))
                       (if enabled? "MERRY KICKMAS" "CHRISTMAS OFF"))))

;; One unit is 1/16 of a native pixel. Each flake follows a fixed route,
;; so missed or repeated paints have no effect on the next positions.

; flakes : list?
;   Holds flakes for the operations in this module.
(define flakes
  (parameterize ([current-pseudo-random-generator (make-pseudo-random-generator)])
    (random-seed #x584d4153)
    (for/list ([i (in-range 48)])
      (define near? (< i 10))
      (snowflake (random (* 320 16)) (random (* 200 16))
                 (- (random 5) 2) (+ (if near? 5 3) (random 3))
                 (random 16) near?))))

; sway : vector?
;   Holds sway for the operations in this module.
(define sway '#(0 1 2 3 4 4 3 2 0 -1 -2 -3 -4 -4 -3 -2))

; christmas-snowfall : any/c -> list?
;   Returns christmas snowfall for the supplied state or lookup arguments.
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

; christmas-light-phase : any/c -> integer?
;   Returns christmas light phase for the supplied state or lookup arguments.
(define (christmas-light-phase tick)
  (modulo (quotient tick 25) 4))
