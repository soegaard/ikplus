#lang racket/base

;;; Input / Native SDL Mapping Replay

;; Validates the actual SDL3 adapter and packaged NES30 mapping using virtual joysticks populated
;; from the saved USB recording. Unlike the pure input tests, this module exercises the FFI and
;; native device lifecycle.
;;
;; A virtual-device descriptor mirrors the SDL ABI. Recorded signed axis values and pressed
;; raw-button indices are written into SDL, then the normal controller manager polls them back as raw
;; observations and logical button masks. The test also supplies a directional Fire chord,
;; disconnects while held, reconnects under a new instance ID and samples several identical devices
;; independently.
;;
;; Run through the native test path with SDL3 available. Assertions check main-thread initialization,
;; absence of SDL video/audio ownership and unwanted queued joystick events; cleanup detaches virtual
;; devices and closes native handles even on failure.

(require ffi/unsafe json rackunit racket/file racket/list racket/runtime-path racket/string
         "../controller.rkt" "../profiles.rkt" "../sdl3.rkt")

; recording-path : path?
;   Saved NES30 USB observations replayed through native controller fixtures.
(define-runtime-path recording-path "fixtures/nes30-usb.json")

; mapping-path : path?
;   NES30 SDL mapping file loaded by the native controller tests.
(define-runtime-path mapping-path "../mappings/nes30.txt")

;; SDL_VirtualJoystickDesc from SDL_joystick.h (SDL 3.2). The test lets SDL
;; apply the actual mapping to the measured raw data, without physical hardware.
(define-cstruct _virtual-desc
  ([version _uint32] [type _uint16] [padding _uint16]
                     [vendor _uint16] [product _uint16] [axes _uint16] [buttons _uint16]
                     [balls _uint16] [hats _uint16] [touchpads _uint16] [sensors _uint16]
                     [padding1 _uint16] [padding2 _uint16] [button-mask _uint32] [axis-mask _uint32]
                     [name _string/utf-8] [touchpad-desc _pointer] [sensor-desc _pointer]
                     [user _pointer]
                     [update _pointer] [player _pointer] [rumble _pointer] [rumble-triggers
                                                                            _pointer]
                     [set-led _pointer] [send-effect _pointer] [set-sensors _pointer]
                     [cleanup _pointer]))
;; version : exact-nonnegative-integer?
;;   SDL interface version field initialized to the byte size of this descriptor.
;; type : exact-nonnegative-integer?
;;   SDL_JoystickType enum for the virtual device; the fixture uses the unknown/default type.
;; padding : exact-nonnegative-integer?
;;   Unused sixteen-bit ABI padding initialized to zero.
;; vendor : exact-nonnegative-integer?
;;   Synthetic USB vendor ID used to identify the virtual test device.
;; product : exact-nonnegative-integer?
;;   Synthetic USB product ID used to identify the virtual test device.
;; axes : exact-nonnegative-integer?
;;   Number of raw axes exposed by the virtual joystick.
;; buttons : exact-nonnegative-integer?
;;   Number of raw buttons exposed by the virtual joystick.
;; balls : exact-nonnegative-integer?
;;   Number of trackball inputs; zero for the NES30 fixture.
;; hats : exact-nonnegative-integer?
;;   Number of raw hat inputs exposed by the virtual joystick.
;; touchpads : exact-nonnegative-integer?
;;   Number of touchpad descriptors; zero in this fixture.
;; sensors : exact-nonnegative-integer?
;;   Number of sensor descriptors; zero in this fixture.
;; padding1 : exact-nonnegative-integer?
;;   First unused sixteen-bit word of SDL's trailing count padding, initialized to zero.
;; padding2 : exact-nonnegative-integer?
;;   Second unused sixteen-bit word of SDL's trailing count padding, initialized to zero.
;; button-mask : exact-nonnegative-integer?
;;   SDL gamepad-button capability mask; zero while the fixture supplies its explicit mapping.
;; axis-mask : exact-nonnegative-integer?
;;   SDL gamepad-axis capability mask; zero while the fixture supplies its explicit mapping.
;; name : string?
;;   Display name reported by SDL for the virtual joystick.
;; touchpad-desc : (or/c #f cpointer?)
;;   Pointer to touchpad descriptions, or #f when the touchpad count is zero.
;; sensor-desc : (or/c #f cpointer?)
;;   Pointer to sensor descriptions, or #f when the sensor count is zero.
;; user : (or/c #f cpointer?)
;;   Opaque data passed to descriptor callbacks; #f because this fixture installs none.
;; update : (or/c #f cpointer?)
;;   Optional callback for updating virtual joystick state; #f when state is injected directly.
;; player : (or/c #f cpointer?)
;;   Optional callback for player-index changes; unused by this fixture.
;; rumble : (or/c #f cpointer?)
;;   Optional low/high-frequency rumble callback; unused by this fixture.
;; rumble-triggers : (or/c #f cpointer?)
;;   Optional left/right trigger-rumble callback; unused by this fixture.
;; set-led : (or/c #f cpointer?)
;;   Optional RGB LED callback; unused by this fixture.
;; send-effect : (or/c #f cpointer?)
;;   Optional device-specific effect callback; unused by this fixture.
;; set-sensors : (or/c #f cpointer?)
;;   Optional sensor-enable callback; unused by this fixture.
;; cleanup : (or/c #f cpointer?)
;;   Optional callback to release user data on detach; #f because no callback data is allocated.

(when (equal? (getenv "IKPLUS_TEST_SDL3") "1")
  (test-case
    "Native SDL3 maps NES30 reports, keeps three identical pads independent, and recovers hotplug"
    (define native #f)
    (define ids '())
    (define writers (make-hasheqv))
    (define c
      (open-controller
       #:inspect? #t #:all? #t
       #:driver
       (lambda (mappings)
         (set! native (open-sdl-driver mappings))
         (struct-copy controller-driver native
           [list-devices
            (lambda ()
              (filter (lambda (d) (memv (controller-device-id d) ids))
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
      (set! ids (cons next ids))
      (define dev (findf (lambda (d) (= (controller-device-id d) next))
                         ((controller-driver-list-devices native))))
      (check-not-false dev)
      (define mapping-for-virtual
        (regexp-replace #px"^[^,]+" mapping (controller-device-guid dev)))
      (check-true (>= (SDL_AddGamepadMapping mapping-for-virtual) 0))
      (define writer (SDL_OpenJoystick next))
      (check-not-false writer)
      (hash-set! writers next writer)
      next)
    (define (detach! id)
      (when (hash-has-key? writers id)
        (SDL_CloseJoystick (hash-ref writers id))
        (hash-remove! writers id))
      (check-true (SDL_DetachVirtualJoystick id))
      (set! ids (remv id ids)))
    (dynamic-wind
     void
     (lambda ()
       (check-true (controller-runtime-main-thread? rt))
       (check-equal? (bitwise-and (controller-runtime-subsystems rt) #x30) 0) ; no SDL video/audio
       (define first-id (attach!))
       (define writer (hash-ref writers first-id))
       (define (apply-observation row)
         (for ([x (in-list (hash-ref row 'axes))] [i (in-naturals)])
           (check-true (SDL_SetJoystickVirtualAxis writer i x)))
         (for ([i (in-range (hash-ref fixture 'button_count))])
           (check-true (SDL_SetJoystickVirtualButton writer i (and (memv i (hash-ref row
                                                                                     'pressed)) #t))))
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
       (detach! first-id)
       (check-false (controller-poll! c))
       (check-eq? (controller-state c) 'disconnected)
       (define second-id (attach!))
       (define reconnected (controller-poll! c))
       (check-equal? (controller-sample-generation reconnected) 2)
       (check-not-equal? (controller-device-id (controller-sample-device reconnected)) first-id)
       (define thirds (list second-id (attach!) (attach!)))
       (for ([id (in-list thirds)] [mask '(0 1 2)])
         (define handle (hash-ref writers id))
         (check-true (SDL_SetJoystickVirtualAxis handle 0 (if (= mask 2) 32767 0)))
         (check-true (SDL_SetJoystickVirtualAxis handle 1 (if (= mask 0) -32768 0)))
         (check-true (SDL_SetJoystickVirtualButton handle 0 (= mask 1))))
       (sleep 0.26) ; discovery is throttled
       (define sampled (controller-poll-all! c))
       (check-equal? (map controller-sample-id sampled) thirds)
       (check-true (apply string=? (map (lambda (s) (controller-device-guid
                                                     (controller-sample-device s)))
                                        sampled)))
       (check-equal? (map controller-sample-buttons sampled) (list pad-up pad-south pad-right))
       (detach! second-id)
       (check-equal? (map controller-sample-id (controller-poll-all! c)) (cdr thirds))
       (check-false (SDL_HasEvents #x600 #x6ff)))
     (lambda ()
       (for ([id (in-list ids)]) (detach! id))
       (controller-close! c)))))
