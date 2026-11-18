#lang racket/base

;;; Input / Tests / Fixtures
;; Fake devices and reusable input event fixtures.

(require "../controller.rkt" "../profiles.rkt" "../state.rkt")
(provide nes30 make-input-feed nes30-sample)

; nes30 : controller-device?
;   Provides the nes30 fixture used by the checks below.
(define nes30
  (controller-device 1 "NES30 Joystick" "03001eb0c82d000012ab000001000000"
                     #x2dc8 #xab12 1 #t))

; profile : any/c
;   Provides the profile fixture used by the checks below.
(define profile (profile-for-device (controller-device-name nes30)
                                    (controller-device-vendor nes30)
                                    (controller-device-product nes30)))

; available : exact-nonnegative-integer?
;   Provides the available fixture used by the checks below.
(define available (pad-mask 'up 'down 'left 'right 'south 'east 'start 'back))

; nes30-sample : any/c [exact-integer?] [#:device any/c] [#:generation exact-integer?] ->
;     controller-sample?
;   Exercises nes30 sample using the explicit fixtures or arguments supplied by this check.
(define (nes30-sample seq [buttons 0] #:device [dev nes30] #:generation [generation 1])
  (controller-sample generation dev seq (* 16.0 seq) profile buttons available #f))

; make-input-feed : any/c any/c -> procedure?
;   Exercises make input feed using the explicit fixtures or arguments supplied by this check.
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
