#lang racket/base

;;; Input / Recorded NES30 and Keyboard Fixtures

;; Provides shared input observations for tests that must compare physical-controller semantics with
;; keyboard semantics. nes30 is the recorded USB identity represented as a mapped controller-device,
;; with its normal game profile and supported direction/action mask.
;;
;; nes30-sample constructs immutable observations with configurable buttons, generation and device
;; identity, allowing reconnection and stale-sample scenarios. make-input-feed returns a feeder that
;; turns a logical button mask into either controller samples or equivalent keyboard
;; presses/releases.
;;
;; Consumers use these exported fixtures to replay the same intended controls through different input
;; paths without requiring a connected NES30 or synthesizing operating-system events.

(require "../controller.rkt" "../profiles.rkt" "../state.rkt")
(provide nes30 make-input-feed nes30-sample)

; nes30 : controller-device?
;   Recorded NES30 USB identity represented as an enumerated, mapped SDL device.
(define nes30
  (controller-device 1 "NES30 Joystick" "03001eb0c82d000012ab000001000000"
                     #x2dc8 #xab12 1 #t))

; profile : pad-profile?
;   IK+ button mapping selected for the recorded NES30 USB identity.
(define profile (profile-for-device (controller-device-name nes30)
                                    (controller-device-vendor nes30)
                                    (controller-device-product nes30)))

; available : exact-nonnegative-integer?
;   Supported fixture controls: four directions, two face buttons, Start and Back.
(define available (pad-mask 'up 'down 'left 'right 'south 'east 'start 'back))

; nes30-sample : exact-nonnegative-integer? [exact-nonnegative-integer?] [#:device controller-device?]
;     [#:generation exact-nonnegative-integer?] -> controller-sample?
;   Builds a deterministic NES30 sample with configurable buttons, connection generation and device
;   identity.
(define (nes30-sample seq [buttons 0] #:device [dev nes30] #:generation [generation 1])
  (controller-sample generation dev seq (* 16.0 seq) profile buttons available #f))

; make-input-feed : game-input? (or/c 'controller 'keyboard) -> (-> exact-nonnegative-integer? (or/c
;     void? pad-observation?))
;   Returns a feeder that translates the same button mask into either controller samples or equivalent
;   keyboard events.
(define (make-input-feed input source)
  (define seq 1)
  (game-input-focus! input #t)
  (when (eq? source 'controller) (game-input-observe! input (nes30-sample seq)))
  (lambda (buttons)
    (case source
      [(controller)
       (set! seq (add1 seq))
       (game-input-observe! input (nes30-sample seq buttons))]
      [(keyboard)
       (for ([k (in-list '(up down left right #\space))]
             [b (in-list (list pad-up pad-down pad-left pad-right (pad-profile-fire profile)))])
         (if (pad-pressed? buttons b)
             (game-input-press-key! input k)
             (game-input-release-key! input k)))])))
