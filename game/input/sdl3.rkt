#lang racket/base

;;; Input / SDL3 Native Adapter

;; Implements the controller-driver callbacks over SDL3's input ABI. It initializes gamepad support
;; and polling without taking ownership of the game's video or audio systems, and is loaded only when
;; controller support is requested.
;;
;; Device descriptors use SDL instance IDs and GUIDs. Opaque device-handle records retain
;; gamepad/joystick pointers, supported logical-button mappings and optional raw-inspection metadata.
;; Raw axes are signed 16-bit values, buttons are native indices and hats are direction masks.
;; Packaged NES30 USB mappings supplement SDL's mapping database; ordinary gameplay requires a usable
;; mapped D-pad.
;;
;; open-sdl-driver loads the explicit IKPLUS_SDL3_LIBRARY or a platform library, binds the FFI,
;; configures main-thread polling and installs mappings. It returns enumeration, open/read/close
;; callbacks used by controller.rkt. Those callbacks own native handles and free them during device
;; or driver shutdown.

(require ffi/unsafe racket/format racket/list racket/runtime-path
         "controller.rkt" "profiles.rkt")
(provide open-sdl-driver)

;; Bind only the input ABI, so opening the game needs no SDL Racket package,
;; video, audio, or foreign callbacks. See SDL_init.h, SDL_joystick.h,
;; SDL_guid.h and SDL_gamepad.h (SDL 3.2 or later).

; sdl-init-gamepad : exact-integer?
;   SDL subsystem flag used to initialize gamepad support.
(define sdl-init-gamepad #x2000)

; sdl-hint-default : exact-integer?
;   SDL hint priority that allows an existing user setting to take precedence.
(define sdl-hint-default 0)

; sdl-hint-override : exact-integer?
;   SDL hint priority used when the adapter must enforce its polling configuration.
(define sdl-hint-override 2)

; _SDL_JoystickID : ctype?
;   Keeps the SDL typedef spelling at the FFI boundary; values are unsigned 32-bit IDs.
(define _SDL_JoystickID _uint32)
(define-cstruct _SDL_GUID ([data (_array _uint8 16)]))
;; data : array?
;;   FFI array of sixteen unsigned 8-bit bytes forming the SDL joystick GUID.

;; SDL_GamepadButton values. The profile owns the meaning IK+ assigns to them.

; sdl-controls : (listof (cons/c exact-nonnegative-integer? exact-nonnegative-integer?))
;   Pairs of internal button masks and SDL gamepad-button enum values.
(define sdl-controls
  (for/list ([entry (in-list '((south . 0) (east . 1) (west . 2) (north . 3)
                                           (back . 4) (guide . 5) (start . 6)
                                           (up . 11) (down . 12) (left . 13) (right . 14)))])
    (cons (pad-mask (car entry)) (cdr entry))))

; dpad-mask : exact-nonnegative-integer?
;   Required four-direction mask used to reject incomplete gameplay mappings.
(define dpad-mask (pad-mask 'up 'down 'left 'right))

; nes30-mappings : path?
;   Packaged SDL3 mappings for supported NES30 USB identities.
(define-runtime-path nes30-mappings "mappings/nes30.txt")
(struct device-handle (pad joy controls available connection mapping axes buttons hats)
  #:transparent)
;; pad : (or/c #f cpointer?)
;;   Open SDL gamepad pointer, or #f for a raw joystick inspected without a mapping.
;; joy : (or/c #f cpointer?)
;;   Joystick pointer used for raw inspection; borrowed from the gamepad when one is open.
;; controls : (listof (cons/c exact-integer? exact-integer?))
;;   Supported internal-mask/SDL-button pairs to query during each poll.
;; available : exact-nonnegative-integer?
;;   Combined mask of all standardized buttons supported by the device.
;; connection : (or/c #f symbol?)
;;   Wired, wireless or unknown connection classification when raw inspection is enabled.
;; mapping : (or/c #f string?)
;;   SDL mapping string retained for diagnostics, or #f when not requested or unavailable.
;; axes : exact-nonnegative-integer?
;;   Number of raw joystick axes to inspect.
;; buttons : exact-nonnegative-integer?
;;   Number of raw joystick buttons to inspect.
;; hats : exact-nonnegative-integer?
;;   Number of raw joystick hats to inspect.

; load-sdl-library : -> ffi-lib?
;   Loads the explicit IKPLUS_SDL3_LIBRARY override or searches platform-specific SDL3 library
;   locations.
(define (load-sdl-library)
  (define override (getenv "IKPLUS_SDL3_LIBRARY"))
  (define candidates
    (case (system-type 'os)
      [(macosx) '("/opt/homebrew/opt/sdl3/lib/libSDL3.0.dylib"
                  "/usr/local/opt/sdl3/lib/libSDL3.0.dylib"
                  "libSDL3.0.dylib" "libSDL3.dylib" "/Library/Frameworks/SDL3.framework/SDL3")]
      [(windows) '("SDL3.dll")]
      [else '("libSDL3.so.0" "libSDL3.so")]))
  (cond
    [override (ffi-lib override)]
    [else (or (for/or ([name (in-list candidates)]) (ffi-lib name #:fail (lambda () #f)))
              (error 'SDL3 "native SDL3 library was not found (see game/docs/controllers.md)"))]))

; open-sdl-driver : (or/c #f path-string?) -> controller-driver?
;   Binds SDL3, configures main-thread polling and mappings, and returns callbacks that own device
;   enumeration and cleanup.
(define (open-sdl-driver mappings)
  (define lib (load-sdl-library))
  (define-syntax-rule (bind name type)
    (define name (get-ffi-obj 'name lib type)))
  (bind SDL_GetVersion (_fun -> _int))
  (define v (SDL_GetVersion))
  (unless (<= 3002000 v 3999999)
    (error 'SDL3 "require SDL 3.2 or newer in the SDL3 series (found version number ~a)" v))
  (bind SDL_GetRevision (_fun -> _string/utf-8))
  (bind SDL_SetMainReady (_fun -> _void))
  (bind SDL_IsMainThread (_fun -> _stdbool))
  (bind SDL_Init (_fun _uint32 -> _stdbool))
  (bind SDL_Quit (_fun -> _void))
  (bind SDL_WasInit (_fun _uint32 -> _uint32))
  (bind SDL_GetError (_fun -> _string/utf-8))
  (bind SDL_SetHintWithPriority (_fun _string/utf-8 _string/utf-8 _int -> _stdbool))
  (bind SDL_SetJoystickEventsEnabled (_fun _stdbool -> _void))
  (bind SDL_SetGamepadEventsEnabled (_fun _stdbool -> _void))
  (bind SDL_SetEventEnabled (_fun _uint32 _stdbool -> _void))
  (bind SDL_UpdateGamepads (_fun -> _void))
  (bind SDL_FlushEvents (_fun _uint32 _uint32 -> _void))
  (bind SDL_GetJoysticks (_fun (n : (_ptr o _int)) -> (arr : _pointer) -> (values arr n)))
  (bind SDL_free (_fun _pointer -> _void))
  (bind SDL_GetJoystickNameForID (_fun _SDL_JoystickID -> _string/utf-8))
  (bind SDL_GetJoystickVendorForID (_fun _SDL_JoystickID -> _uint16))
  (bind SDL_GetJoystickProductForID (_fun _SDL_JoystickID -> _uint16))
  (bind SDL_GetJoystickProductVersionForID (_fun _SDL_JoystickID -> _uint16))
  (bind SDL_GetJoystickGUIDForID (_fun _SDL_JoystickID -> _SDL_GUID))
  (bind SDL_GUIDToString
        (_fun _SDL_GUID (out : (_bytes o 33)) (_int = 33) -> _void
              -> (string->immutable-string (bytes->string/latin-1 (subbytes out 0 32)))))
  (bind SDL_IsGamepad (_fun _SDL_JoystickID -> _stdbool))
  (bind SDL_OpenGamepad (_fun _SDL_JoystickID -> _pointer))
  (bind SDL_CloseGamepad (_fun _pointer -> _void))
  (bind SDL_GamepadConnected (_fun _pointer -> _stdbool))
  (bind SDL_GamepadHasButton (_fun _pointer _int -> _stdbool))
  (bind SDL_GetGamepadButton (_fun _pointer _int -> _stdbool))
  (bind SDL_GetGamepadJoystick (_fun _pointer -> _pointer))
  (bind SDL_GetGamepadMapping (_fun _pointer -> _pointer))
  (bind SDL_AddGamepadMappingsFromFile (_fun _path -> _int))
  (bind SDL_OpenJoystick (_fun _SDL_JoystickID -> _pointer))
  (bind SDL_CloseJoystick (_fun _pointer -> _void))
  (bind SDL_JoystickConnected (_fun _pointer -> _stdbool))
  (bind SDL_GetJoystickConnectionState (_fun _pointer -> _int))
  (bind SDL_GetNumJoystickAxes (_fun _pointer -> _int))
  (bind SDL_GetNumJoystickButtons (_fun _pointer -> _int))
  (bind SDL_GetNumJoystickHats (_fun _pointer -> _int))
  (bind SDL_GetJoystickAxis (_fun _pointer _int -> _int16))
  (bind SDL_GetJoystickButton (_fun _pointer _int -> _stdbool))
  (bind SDL_GetJoystickHat (_fun _pointer _int -> _uint8))

  (define (sdl-error operation)
    (error 'SDL3 "~a: ~a" operation (SDL_GetError)))
  (define (update!)
    (SDL_UpdateGamepads)
    ;; SDL can push device-added events directly when applying a mapping.
    ;; Drain just the joystick/gamepad range without pumping window events.
    (SDL_FlushEvents #x600 #x6ff))
  (define (device-list)
    (define-values (ids count) (SDL_GetJoysticks))
    (unless ids (sdl-error "enumerating joysticks"))
    (dynamic-wind
     void
     (lambda ()
       (for/list ([i (in-range count)])
         (define id (ptr-ref ids _SDL_JoystickID i))
         (controller-device id
                            (string->immutable-string
                             (or (SDL_GetJoystickNameForID id) "Unknown joystick"))
                            (SDL_GUIDToString (SDL_GetJoystickGUIDForID id))
                            (SDL_GetJoystickVendorForID id)
                            (SDL_GetJoystickProductForID id)
                            (SDL_GetJoystickProductVersionForID id)
                            (SDL_IsGamepad id))))
     (lambda () (SDL_free ids))))
  (define (mapping-string pad)
    (define p (SDL_GetGamepadMapping pad))
    (and p (dynamic-wind void
                         (lambda () (string->immutable-string (cast p _pointer _string/utf-8)))
                         (lambda () (SDL_free p)))))
  (define (open-device dev inspect?)
    (define id (controller-device-id dev))
    (define pad (and (controller-device-mapped? dev) (SDL_OpenGamepad id)))
    (define joy (and inspect?
                     (if pad (SDL_GetGamepadJoystick pad) (SDL_OpenJoystick id))))
    (define (release)
      (cond [pad (SDL_CloseGamepad pad)] [joy (SDL_CloseJoystick joy)]))
    ;; An unplug may race enumeration. Let the next discovery try again.
    (cond
      [(not (or pad joy)) #f]
      [else
       (with-handlers ([exn:fail? (lambda (e) (release) (raise e))])
         (define controls
           (if pad (filter (lambda (b) (SDL_GamepadHasButton pad (cdr b))) sdl-controls) '()))
         (define available (for/fold ([mask 0]) ([b (in-list controls)]) (bitwise-ior mask
                                                                                      (car b))))
         (cond
           [(and (not inspect?) (not (= (bitwise-and available dpad-mask) dpad-mask)))
            (release)
            #f]
           [else
            (device-handle pad joy controls available
                           (and joy (case (SDL_GetJoystickConnectionState joy)
                                      [(1) 'wired] [(2) 'wireless] [else 'unknown]))
                           (and inspect? pad (mapping-string pad))
                           (if joy (SDL_GetNumJoystickAxes joy) 0)
                           (if joy (SDL_GetNumJoystickButtons joy) 0)
                           (if joy (SDL_GetNumJoystickHats joy) 0))]))]))
  (define (connected? h)
    (if (device-handle-pad h)
        (SDL_GamepadConnected (device-handle-pad h))
        (SDL_JoystickConnected (device-handle-joy h))))
  (define (read-buttons h)
    (define pad (device-handle-pad h))
    (values (for/fold ([mask 0]) ([b (in-list (device-handle-controls h))])
              (if (SDL_GetGamepadButton pad (cdr b)) (bitwise-ior mask (car b)) mask))
            (device-handle-available h)))
  (define (read-raw h)
    (define joy (device-handle-joy h))
    (and joy
         (controller-raw (device-handle-connection h) (device-handle-mapping h)
                         (for/list ([i (in-range (device-handle-axes h))])
                           (SDL_GetJoystickAxis joy i))
                         (device-handle-buttons h)
                         (for/list ([i (in-range (device-handle-buttons h))]
                                    #:when (SDL_GetJoystickButton joy i))
                           i)
                         (for/list ([i (in-range (device-handle-hats h))])
                           (SDL_GetJoystickHat joy i)))))
  (define (close-device! h)
    (cond [(device-handle-pad h) => SDL_CloseGamepad]
          [(device-handle-joy h) => SDL_CloseJoystick]))
  (define (close!)
    (unless (SDL_IsMainThread) (error 'SDL3 "shutdown must run on the native main thread"))
    (SDL_Quit))

  (SDL_SetMainReady)
  (unless (SDL_IsMainThread) (error 'SDL3 "startup must run on the native main thread"))
  ;; On the wired NES30 the macOS Game Controller driver reports stuck
  ;; directions and omits Select. Use SDL's IOKit driver by default on Mac;
  ;; other controllers can still opt in via SDL_JOYSTICK_MFI=1.
  (when (eq? (system-type 'os) 'macosx)
    (SDL_SetHintWithPriority "SDL_JOYSTICK_MFI" "0" sdl-hint-default))
  ;; Racket, not SDL, owns the window. The GUI gates collected input on
  ;; activation and re-arms only after an observed physical neutral state.
  (SDL_SetHintWithPriority "SDL_JOYSTICK_ALLOW_BACKGROUND_EVENTS" "1" sdl-hint-override)
  (unless (SDL_Init sdl-init-gamepad)
    (define message (SDL_GetError))
    (close!)
    (error 'SDL3 "initializing gamepads: ~a" message))
  (with-handlers ([exn:fail? (lambda (e) (close!) (raise e))])
    (SDL_SetGamepadEventsEnabled #f)
    (SDL_SetJoystickEventsEnabled #f)
    ;; The two group setters omit JOYSTICK_UPDATE_COMPLETE,
    ;; GAMEPAD_UPDATE_COMPLETE and GAMEPAD_STEAM_HANDLE_UPDATED.
    (for ([event (in-list '(#x608 #x65a #x65b))])
      (SDL_SetEventEnabled event #f))
    (for ([path (in-list (list (and (file-exists? nes30-mappings) nes30-mappings) mappings))]
          #:when path)
      (when (negative? (SDL_AddGamepadMappingsFromFile path))
        (error 'SDL3 "could not load mappings from ~a: ~a" path (SDL_GetError))))
    (controller-driver
     (controller-runtime (format "~a.~a.~a" (quotient v 1000000)
                                 (remainder (quotient v 1000) 1000) (remainder v 1000))
                         (SDL_GetRevision) (ffi-lib-name lib) (SDL_IsMainThread) (SDL_WasInit 0))
     update! device-list open-device connected? read-buttons read-raw close-device! close!)))
