#lang racket/base

(require ffi/unsafe json rackunit racket/file racket/list racket/runtime-path racket/string
         "../controller.rkt" "../profiles.rkt" "../sdl3.rkt")

(define-runtime-path recording-path "fixtures/nes30-usb.json")
(define-runtime-path mapping-path "../mappings/nes30.txt")

;; SDL_VirtualJoystickDesc from SDL_joystick.h (SDL 3.2). The test lets SDL
;; apply the actual mapping to the measured raw data, without physical hardware.
(define-cstruct _virtual-desc
  ([version _uint32] [type _uint16] [padding _uint16]
   [vendor _uint16] [product _uint16] [axes _uint16] [buttons _uint16]
   [balls _uint16] [hats _uint16] [touchpads _uint16] [sensors _uint16]
   [padding1 _uint16] [padding2 _uint16] [button-mask _uint32] [axis-mask _uint32]
   [name _string/utf-8] [touchpad-desc _pointer] [sensor-desc _pointer] [user _pointer]
   [update _pointer] [player _pointer] [rumble _pointer] [rumble-triggers _pointer]
   [set-led _pointer] [send-effect _pointer] [set-sensors _pointer] [cleanup _pointer]))

(when (equal? (getenv "IKPLUS_TEST_SDL3") "1")
  (test-case "Native SDL3 maps the recorded NES30 reports and recovers hotplug without queued events"
    (define native #f)
    (define id #f)
    (define writer #f)
    (define c
      (open-controller
       #:inspect? #t
       #:driver
       (lambda (mappings)
         (set! native (open-sdl-driver mappings))
         (struct-copy controller-driver native
                      [list-devices
                       (lambda ()
                         (filter (lambda (d) (eqv? (controller-device-id d) id))
                                 ((controller-driver-list-devices native))))]))))
    (define rt (controller-runtime-info c))
    (check-not-false rt (or (controller-error c) "SDL3 initialized"))
    (define lib (ffi-lib (controller-runtime-library rt)))
    (define-syntax-rule (bind name type) (define name (get-ffi-obj 'name lib type)))
    (bind SDL_AttachVirtualJoystick (_fun _virtual-desc-pointer -> _uint32))
    (bind SDL_DetachVirtualJoystick (_fun _uint32 -> _stdbool))
    (bind SDL_OpenJoystick (_fun _uint32 -> _pointer))
    (bind SDL_CloseJoystick (_fun _pointer -> _void))
    (bind SDL_SetJoystickVirtualAxis (_fun _pointer _int _int16 -> _stdbool))
    (bind SDL_SetJoystickVirtualButton (_fun _pointer _int _stdbool -> _stdbool))
    (bind SDL_AddGamepadMapping (_fun _string/utf-8 -> _int))
    (bind SDL_HasEvents (_fun _uint32 _uint32 -> _stdbool))
    (bind SDL_GetError (_fun -> _string/utf-8))
    (define fixture (call-with-input-file recording-path read-json))
    (define mapping (string-trim (file->string mapping-path)))
    (define (attach!)
      (define desc
        (make-virtual-desc (ctype-sizeof _virtual-desc) 0 0 #xCAFE #xDEC0
                           (hash-ref fixture 'axis_count) (hash-ref fixture 'button_count)
                           0 (hash-ref fixture 'hat_count) 0 0 0 0 0 0
                           "IK+ Virtual Test Pad" #f #f #f #f #f #f #f #f #f #f #f))
      (define next (SDL_AttachVirtualJoystick desc))
      (unless (positive? next) (error 'SDL_AttachVirtualJoystick "~a" (SDL_GetError)))
      (set! id next)
      (define dev (findf (lambda (d) (= (controller-device-id d) id))
                         ((controller-driver-list-devices native))))
      (check-not-false dev)
      (define mapping-for-virtual
        (regexp-replace #px"^[^,]+" mapping (controller-device-guid dev)))
      (check-true (>= (SDL_AddGamepadMapping mapping-for-virtual) 0))
      (set! writer (SDL_OpenJoystick id))
      (check-not-false writer))
    (define (detach!)
      (when writer (SDL_CloseJoystick writer) (set! writer #f))
      (when id
        (check-true (SDL_DetachVirtualJoystick id))
        (set! id #f)))
    (dynamic-wind
      void
      (lambda ()
        (check-true (controller-runtime-main-thread? rt))
        (check-equal? (bitwise-and (controller-runtime-subsystems rt) #x30) 0) ; no SDL video/audio
        (attach!)
        (define first-id id)
        (define (apply-observation row)
          (for ([x (in-list (hash-ref row 'axes))] [i (in-naturals)])
            (check-true (SDL_SetJoystickVirtualAxis writer i x)))
          (for ([i (in-range (hash-ref fixture 'button_count))])
            (check-true (SDL_SetJoystickVirtualButton writer i (and (memv i (hash-ref row 'pressed)) #t))))
          (define s (controller-poll! c))
          (check-not-false s)
          (check-equal? (controller-raw-axes (controller-sample-raw s)) (hash-ref row 'axes))
          (check-equal? (controller-raw-buttons (controller-sample-raw s)) (hash-ref row 'pressed))
          (check-equal? (pad-buttons (controller-sample-buttons s))
                        (map string->symbol (hash-ref row 'mapped)) (hash-ref row 'physical)))
        (define rows (hash-ref fixture 'cases))
        (for ([row (in-list rows)]) (apply-observation row) (apply-observation (car rows)))
        ;; Test a directional Fire chord and unplug without releasing it.
        (apply-observation
         (hash-set* (list-ref rows 2) 'physical "Up+Right+A" 'pressed '(0)
                    'mapped '("up" "right" "south")))
        (check-false (SDL_HasEvents #x600 #x6ff))
        (detach!)
        (check-false (controller-poll! c))
        (check-eq? (controller-state c) 'disconnected)
        (attach!)
        (define reconnected (controller-poll! c))
        (check-equal? (controller-sample-generation reconnected) 2)
        (check-not-equal? (controller-device-id (controller-sample-device reconnected)) first-id)
        (check-false (SDL_HasEvents #x600 #x6ff)))
      (lambda ()
        (detach!)
        (controller-close! c)))))
