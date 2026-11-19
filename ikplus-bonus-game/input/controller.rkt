#lang racket/base

;;; Input / Controller Discovery and Samples

;; Manages controller connections behind a driver interface so gameplay and tests do not depend
;; directly on SDL pointers. Native loading is lazy, and startup or polling failures become an
;; unavailable controller state rather than escaping into the game loop.
;;
;; controller-device identifies a connection by instance ID and describes its GUID/capabilities. Each
;; immutable controller-sample adds connection generation, observation sequence, monotonic timestamp,
;; profile and button masks; optional controller-raw data preserves axes, buttons and hats for
;; inspection. Generations distinguish a reconnected device from stale samples. A controller-driver
;; supplies resource-owning callbacks, allowing tests to inject a fake driver and clock.
;;
;; open-controller configures single-device or all-device discovery. controller-poll! and
;; controller-poll-all! refresh native state, retire lost handles, perform throttled discovery and
;; return observations. Inventory, sample, state/error and timing accessors support UI diagnostics.
;; controller-close! releases handles and the driver and tolerates repeated shutdown.

(require racket/list racket/runtime-path "profiles.rkt")

(provide open-controller controller-poll! controller-poll-all! controller-close!
         controller-state controller-error controller-runtime-info
         controller-inventory controller-assigned-device controller-latest
         controller-samples controller-sample-id
         controller-poll-ms controller-discovery-ms
         normalize-controller-options
         (struct-out controller-device) (struct-out controller-runtime)
         (struct-out controller-sample) (struct-out controller-raw)
         (struct-out controller-driver))

(struct controller-device (id name guid vendor product version mapped?) #:transparent)
;; id : exact-nonnegative-integer?
;;   SDL instance ID for this device connection.
;; name : string?
;;   Device name reported by SDL.
;; guid : string?
;;   Hexadecimal SDL GUID used for mappings and device selection.
;; vendor : exact-nonnegative-integer?
;;   USB vendor ID, or zero when unavailable.
;; product : exact-nonnegative-integer?
;;   USB product ID, or zero when unavailable.
;; version : exact-nonnegative-integer?
;;   Device product version reported by SDL.
;; mapped? : boolean?
;;   Whether SDL recognizes a gamepad mapping for this device.
(struct controller-runtime (version revision library main-thread? subsystems) #:transparent)
;; version : string?
;;   SDL version formatted as major.minor.patch.
;; revision : string?
;;   SDL build revision string.
;; library : (or/c #f path-string? bytes?)
;;   Loaded native library filename; #f for test drivers without a native library.
;; main-thread? : boolean?
;;   Whether initialization ran on SDL's native main thread.
;; subsystems : exact-nonnegative-integer?
;;   Bit mask of initialized SDL subsystems.
(struct controller-sample (generation device sequence time-ms profile buttons available
                                      raw) #:transparent)
;; generation : exact-nonnegative-integer?
;;   Connection serial assigned when this device was opened, distinguishing reconnects from stale
;;   samples.
;; device : controller-device?
;;   Identity of the device that produced this observation.
;; sequence : exact-nonnegative-integer?
;;   Monotonic observation number used to discard duplicate or older samples.
;; time-ms : real?
;;   Observation time in monotonic milliseconds.
;; profile : pad-profile?
;;   Button masks mapping this device to game actions.
;; buttons : exact-nonnegative-integer?
;;   Bit mask of currently pressed logical buttons.
;; available : exact-nonnegative-integer?
;;   Bit mask of logical buttons supported by this device.
;; raw : (or/c #f controller-raw?)
;;   Raw joystick observation; #f when inspection is disabled or unavailable.

; controller-sample-id : controller-sample? -> exact-positive-integer?
;   Reads the SDL instance ID from a sample's device descriptor.
(define (controller-sample-id sample) (controller-device-id (controller-sample-device sample)))
(struct controller-raw (connection mapping axes button-count buttons hats) #:transparent)
;; connection : (or/c #f symbol?)
;;   Wired, wireless or unknown connection kind; #f when unavailable.
;; mapping : (or/c #f string?)
;;   SDL gamepad mapping string, or #f without a mapped gamepad.
;; axes : (listof exact-integer?)
;;   Signed 16-bit axis readings in native axis order.
;; button-count : exact-nonnegative-integer?
;;   Total number of raw joystick buttons.
;; buttons : (listof exact-nonnegative-integer?)
;;   Indices of pressed raw buttons.
;; hats : (listof exact-nonnegative-integer?)
;;   SDL direction bit masks in native hat order.
;; A driver owns all native resources. Only the facade holds its opaque handles.
;; The handle type is intentionally unrestricted for injected drivers. Results of update! and
;; close callbacks are ignored; open-device instead returns #f on failure or a driver-owned handle.
(struct controller-driver (info update! list-devices open-device connected?
                                read-buttons read-raw close-device! close!) #:transparent)
;; info : controller-runtime?
;;   Native runtime details reported by this driver.
;; update! : (-> any/c)
;;   No-argument callback that refreshes native device state.
;; list-devices : (-> (listof controller-device?))
;;   No-argument callback returning a list of controller-device records.
;; open-device : (-> controller-device? boolean? any/c)
;;   Opens a device with an inspection flag; returns an opaque handle or #f on failure.
;; connected? : (-> any/c boolean?)
;;   Tests whether the device identified by an opaque handle is still connected.
;; read-buttons : (-> any/c (values exact-nonnegative-integer? exact-nonnegative-integer?))
;;   Returns pressed and available logical button masks for an opaque handle.
;; read-raw : (-> any/c (or/c #f controller-raw?))
;;   Returns a controller-raw observation for an opaque handle, or #f when unavailable.
;; close-device! : (-> any/c any/c)
;;   Releases the native resources held by an opaque device handle.
;; close! : (-> any/c)
;;   No-argument callback that shuts down the driver.
(struct connection (handle device profile generation) #:transparent)
;; handle : any/c
;;   Opaque value returned by the driver open-device callback; device-handle for SDL3.
;; device : controller-device?
;;   Identity and capabilities of the opened controller.
;; profile : pad-profile?
;;   Button masks used to interpret this device.
;; generation : exact-nonnegative-integer?
;;   Connection generation used to reject samples from a previous connection.
(struct controller (driver-ref state error guid inspect? all? clock
                               connections inventory next-discovery
                               preferred-guid generation sequence samples poll-ms discovery-ms)
  #:mutable)
;; driver-ref : (or/c #f controller-driver?)
;;   Native or injected driver callbacks, or #f when controller support is disabled or released.
;; state : symbol?
;;   Lifecycle status such as off, waiting, connected, disconnected, unavailable or closed.
;; error : (or/c #f string?)
;;   Last driver failure message, or #f if no failure has been recorded.
;; guid : (or/c #f string?)
;;   Optional user-selected SDL GUID limiting which device model can be opened.
;; inspect? : boolean?
;;   Enables raw joystick inspection and permits devices without a standardized gamepad mapping.
;; all? : boolean?
;;   Opens every eligible controller when true; otherwise keeps a single selected device.
;; clock : (-> real?)
;;   Procedure returning monotonic milliseconds for discovery deadlines and poll measurements.
;; connections : (hash/c exact-integer? connection?)
;;   Hash from SDL instance IDs to open handles, profiles and connection generations.
;; inventory : (listof controller-device?)
;;   Device descriptors from the latest discovery pass, ordered by instance ID.
;; next-discovery : real?
;;   Monotonic millisecond deadline for the next inventory scan.
;; preferred-guid : (or/c #f string?)
;;   Remembered model GUID for reconnecting the selected single-controller device.
;; generation : exact-nonnegative-integer?
;;   Monotonically increasing serial assigned to newly opened connections.
;; sequence : exact-nonnegative-integer?
;;   Monotonically increasing serial assigned to individual samples across all devices.
;; samples : (listof controller-sample?)
;;   Most recent samples from open devices, ordered by SDL instance ID.
;; poll-ms : real?
;;   Duration of the latest input poll in milliseconds, excluding device discovery.
;; discovery-ms : (or/c #f real?)
;;   Duration of discovery during the latest poll, or #f if no scan ran.

; sdl-driver-path : path?
;   SDL3 driver module loaded lazily when controller support is opened.
(define-runtime-path sdl-driver-path "sdl3.rkt")

; discovery-interval-ms : real?
;   Minimum interval between normal controller inventory scans, in milliseconds.
(define discovery-interval-ms 250.0)

; normalize-controller-options : (or/c 'auto 'off) (or/c #f string?) (or/c #f path-string?) [symbol?]
;     -> (values (or/c #f string?) (or/c #f path?))
;   Validates mode, optional GUID and mapping file, returning a lowercase selector and complete file
;   path.
(define (normalize-controller-options mode guid mappings [who 'ikplus])
  (unless (memq mode '(auto off))
    (raise-user-error who "--controller must be auto or off"))
  (when (and guid (not (and (string? guid) (regexp-match? #px"^[0-9a-fA-F]{32}$" guid))))
    (raise-user-error who "--controller-guid must be a 32-digit hexadecimal SDL GUID"))
  (when (and (eq? mode 'off) (or guid mappings))
    (raise-user-error who "controller selection and mappings require --controller auto"))
  (define path (and mappings (path->complete-path mappings)))
  (when (and path (not (file-exists? path)))
    (raise-user-error who "controller mapping file does not exist: ~a" path))
  (values (and guid (string-downcase guid)) path))

; load-driver : (or/c #f path-string?) -> controller-driver?
;   Dynamically loads the SDL adapter so disabled controller support needs no native library.
(define (load-driver mappings)
  ((dynamic-require sdl-driver-path 'open-sdl-driver) mappings))

; open-controller : [#:mode (or/c 'auto 'off)] [#:guid (or/c #f string?)] [#:mappings (or/c #f
;     path-string?)] [#:inspect? boolean?] [#:all? boolean?] [#:driver (-> (or/c #f path?)
;     controller-driver?)] [#:clock (-> real?)] -> controller?
;   Creates a manager and optionally opens its driver, recording startup failures as unavailable
;   instead of raising into gameplay.
(define (open-controller #:mode [mode 'auto] #:guid [guid #f] #:mappings [mappings #f]
                         #:inspect? [inspect? #f] #:all? [all? #f] #:driver [make-driver
                                                                             load-driver]
                         #:clock [clock current-inexact-monotonic-milliseconds])
  (define-values (selector path) (normalize-controller-options mode guid mappings))
  (define c (controller #f 'off #f selector inspect? all? clock
                        (make-hasheqv) '() -inf.0 #f 0 0 '() 0.0 #f))
  (when (eq? mode 'auto)
    (with-handlers ([exn:fail? (lambda (e)
                                 (set-controller-state! c 'unavailable)
                                 (set-controller-error! c (exn-message e)))])
      (set-controller-driver-ref! c (make-driver path))
      (set-controller-state! c 'waiting)))
  c)

; controller-runtime-info : controller? -> (or/c #f controller-runtime?)
;   Returns native-driver version and platform diagnostics when a driver is open.
(define (controller-runtime-info c)
  (and (controller-driver-ref c)
       (controller-driver-info (controller-driver-ref c))))

; controller-latest : controller? -> (or/c #f controller-sample?)
;   Returns the first sample from the latest poll, or #f when no device was sampled.
(define (controller-latest c)
  (define samples (controller-samples c))
  (and (pair? samples) (car samples)))

; controller-assigned-device : controller? -> (or/c #f controller-device?)
;   Returns the device descriptor of the current single-controller sample, or #f.
(define (controller-assigned-device c)
  (define sample (controller-latest c))
  (and sample (controller-sample-device sample)))

; drop-device! : controller? controller-driver? exact-positive-integer? -> any/c
;   Removes a connection from the manager and closes its native device handle.
(define (drop-device! c d id)
  (define owned (hash-ref (controller-connections c) id))
  (hash-remove! (controller-connections c) id)
  ((controller-driver-close-device! d) (connection-handle owned)))

; release-driver! : controller? controller-driver? -> void?
;   Retire references before closing; repeat shutdown is harmless.
(define (release-driver! c d)
  ;; Retire references before closing; repeat shutdown is harmless.
  (set-controller-driver-ref! c #f)
  (set-controller-samples! c '())
  (define problem #f)
  (dynamic-wind
   void
   (lambda ()
     (for ([id (in-list (hash-keys (controller-connections c)))])
       (with-handlers ([exn:fail? (lambda (e) (unless problem (set! problem e)))])
         (drop-device! c d id))))
   (controller-driver-close! d))
  (when problem (raise problem)))

; controller-close! : controller? -> void?
;   Marks the manager closed and releases all device and driver resources.
(define (controller-close! c)
  (define d (controller-driver-ref c))
  (set-controller-state! c 'closed)
  (when d (release-driver! c d)))

; handle-failure! : controller? controller-driver? exn:fail? -> null?
;   Records a driver failure, releases resources best-effort and returns an empty sample list.
(define (handle-failure! c d e)
  (set-controller-error! c (exn-message e))
  (set-controller-state! c 'unavailable)
  ;; Preserve the original error if shutdown reports a second error.
  (with-handlers ([exn:fail? void]) (release-driver! c d))
  '())

; wanted? : controller? controller-device? -> boolean?
;   Checks the GUID selection and mapping requirements, allowing unmapped devices only in inspection
;   mode.
(define (wanted? c dev)
  (define expected (or (controller-guid c) (controller-preferred-guid c)))
  (and (or (not expected) (equal? expected (controller-device-guid dev)))
       (or (controller-device-mapped? dev) (controller-inspect? c))))

; discover! : controller? controller-driver? real? -> void?
;   Refreshes inventory and opens eligible devices, preferring mapped gamepads and assigning each
;   connection a new generation.
(define (discover! c d began)
  (define inventory (sort ((controller-driver-list-devices d)) < #:key controller-device-id))
  (set-controller-inventory! c inventory)
  (set-controller-next-discovery! c (+ began discovery-interval-ms))
  (define all? (controller-all? c))
  (define connections (controller-connections c))
  (when (or all? (hash-empty? connections))
    (define eligible
      (filter (lambda (dev)
                (and (wanted? c dev)
                     (not (hash-has-key? connections (controller-device-id dev)))))
              inventory))
    ;; Diagnostics can inspect an unmapped joystick; gameplay needs a mapping.
    (define-values (mapped unmapped) (partition controller-device-mapped? eligible))
    (for ([dev (in-list (append mapped unmapped))]
          #:break (and (not all?) (not (hash-empty? connections))))
      (define h ((controller-driver-open-device d) dev (controller-inspect? c)))
      (when h
        (define generation (add1 (controller-generation c)))
        (define profile (profile-for-device (controller-device-name dev)
                                            (controller-device-vendor dev)
                                            (controller-device-product dev)))
        (set-controller-generation! c generation)
        (hash-set! connections (controller-device-id dev) (connection h dev profile generation))
        (unless all? (set-controller-preferred-guid! c (controller-device-guid dev)))
        (set-controller-state! c 'connected)))))

; controller-poll! : controller? -> (or/c #f controller-sample?)
;   Polls every managed device and returns the first resulting sample for single-controller callers.
(define (controller-poll! c)
  (controller-poll-all! c)
  (controller-latest c))

; controller-poll-all! : controller? -> (listof controller-sample?)
;   Updates SDL state, closes lost devices, performs due discovery and samples all connections with
;   timing diagnostics.
(define (controller-poll-all! c)
  (define d (controller-driver-ref c))
  (set-controller-discovery-ms! c #f)
  (if (not d) '()
      (with-handlers ([exn:fail? (lambda (e) (handle-failure! c d e))])
        (define clock (controller-clock c))
        (define began (clock))
        ((controller-driver-update! d))
        (define connections (controller-connections c))
        (define lost
          (for/list ([(id owned) (in-hash connections)]
                     #:unless ((controller-driver-connected? d) (connection-handle owned)))
            id))
        (unless (null? lost)
          (for ([id (in-list lost)]) (drop-device! c d id))
          (when (hash-empty? connections) (set-controller-state! c 'disconnected))
          ;; Report the loss this pass even if a replacement is ready.
          (set-controller-next-discovery! c -inf.0))
        (define checked-at (clock))
        (define read-began
          (cond [(and (null? lost) (>= checked-at (controller-next-discovery c)))
                 (discover! c d checked-at)
                 (define discovered-at (clock))
                 (set-controller-discovery-ms! c (- discovered-at checked-at))
                 discovered-at]
                [else checked-at]))
        (define samples
          (for/list ([id (in-list (sort (hash-keys connections) <))])
            (define owned (hash-ref connections id))
            (define h (connection-handle owned))
            (define-values (buttons available) ((controller-driver-read-buttons d) h))
            (define observed-at (clock))
            (set-controller-sequence! c (add1 (controller-sequence c)))
            (controller-sample
             (connection-generation owned) (connection-device owned) (controller-sequence c)
             observed-at (connection-profile owned) buttons available
             (and (controller-inspect? c) ((controller-driver-read-raw d) h)))))
        (set-controller-poll-ms! c (+ (- checked-at began) (- (clock) read-began)))
        (set-controller-samples! c samples)
        samples)))
