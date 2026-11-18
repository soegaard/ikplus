#lang racket/base

;;; Input / Controller
;; Device samples, polling interface and lazy native driver loading.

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
;; Fields are listed in constructor order.
;; id: Id retained by the controller device record.
;; name: Name retained by the controller device record.
;; guid: Guid retained by the controller device record.
;; vendor: Vendor retained by the controller device record.
;; product: Product retained by the controller device record.
;; version: Version retained by the controller device record.
;; mapped?: Whether mapped; updated only when the owning model changes it.
(struct controller-runtime (version revision library main-thread? subsystems) #:transparent)
;; Fields are listed in constructor order.
;; version: Version retained by the controller runtime record.
;; revision: Revision identifying the current state/publication.
;; library: Library retained by the controller runtime record.
;; main-thread?: Whether main thread; updated only when the owning model changes it.
;; subsystems: Subsystems retained by the controller runtime record.
(struct controller-sample (generation device sequence time-ms profile buttons available
                                      raw) #:transparent)
;; Fields are listed in constructor order.
;; generation: Generation identifying the current state/publication.
;; device: Device retained by the controller sample record.
;; sequence: Sequence retained by the controller sample record.
;; time-ms: Time ms retained by the controller sample record.
;; profile: Profile retained by the controller sample record.
;; buttons: Buttons retained by the controller sample record.
;; available: Available retained by the controller sample record.
;; raw: Raw retained by the controller sample record.

; controller-sample-id : any/c -> any/c
;   Returns controller sample id for the supplied state or lookup arguments.
(define (controller-sample-id sample) (controller-device-id (controller-sample-device sample)))
(struct controller-raw (connection mapping axes button-count buttons hats) #:transparent)
;; Fields are listed in constructor order.
;; connection: Connection retained by the controller raw record.
;; mapping: Mapping retained by the controller raw record.
;; axes: Axes retained by the controller raw record.
;; button-count: Button count retained by the controller raw record.
;; buttons: Buttons retained by the controller raw record.
;; hats: Hats retained by the controller raw record.
;; A driver owns all native resources. Only the facade holds its opaque handles.
(struct controller-driver (info update! list-devices open-device connected?
                                read-buttons read-raw close-device! close!) #:transparent)
;; Fields are listed in constructor order.
;; info: Info retained by the controller driver record.
;; update!: Update retained by the controller driver record.
;; list-devices: List devices retained by the controller driver record.
;; open-device: Open device retained by the controller driver record.
;; connected?: Whether connected; updated only when the owning model changes it.
;; read-buttons: Read buttons retained by the controller driver record.
;; read-raw: Read raw retained by the controller driver record.
;; close-device!: Close device retained by the controller driver record.
;; close!: Close retained by the controller driver record.
(struct connection (handle device profile generation) #:transparent)
;; Fields are listed in constructor order.
;; handle: Handle retained by the connection record.
;; device: Device retained by the connection record.
;; profile: Profile retained by the connection record.
;; generation: Generation identifying the current state/publication.
(struct controller (driver-ref state error guid inspect? all? clock
                               connections inventory next-discovery
                               preferred-guid generation sequence samples poll-ms discovery-ms)
  #:mutable)
;; Fields are listed in constructor order.
;; driver-ref: Driver ref retained by the controller record.
;; state: State retained by the controller record.
;; error: Error retained by the controller record.
;; guid: Guid retained by the controller record.
;; inspect?: Whether inspect; updated only when the owning model changes it.
;; all?: Whether all; updated only when the owning model changes it.
;; clock: Clock retained by the controller record.
;; connections: Connections retained by the controller record.
;; inventory: Inventory retained by the controller record.
;; next-discovery: Next discovery retained by the controller record.
;; preferred-guid: Preferred guid retained by the controller record.
;; generation: Generation identifying the current state/publication.
;; sequence: Sequence retained by the controller record.
;; samples: Samples retained by the controller record.
;; poll-ms: Poll ms retained by the controller record.
;; discovery-ms: Discovery ms retained by the controller record.
;; Mutable fields belong to the component that created the record.

; sdl-driver-path : path?
;   Anchors the sdl driver path to this module, independent of the process working directory.
(define-runtime-path sdl-driver-path "sdl3.rkt")

; discovery-interval-ms : real?
;   Holds discovery interval ms for the operations in this module.
(define discovery-interval-ms 250.0)

; normalize-controller-options : any/c any/c any/c [symbol?] -> (values any/c any/c)
;   Returns normalize controller options for the supplied state or lookup arguments.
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

; load-driver : any/c -> any/c
;   Loads driver for the supplied arguments.
(define (load-driver mappings)
  ((dynamic-require sdl-driver-path 'open-sdl-driver) mappings))

; open-controller : [#:mode symbol?] [#:guid any/c] [#:mappings any/c] [#:inspect? boolean?] [#:all?
;     boolean?] [#:driver any/c] [#:clock any/c] -> any/c
;   Returns open controller for the supplied state or lookup arguments.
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

; controller-runtime-info : any/c -> any/c
;   Returns controller runtime info for the supplied state or lookup arguments.
(define (controller-runtime-info c)
  (and (controller-driver-ref c)
       (controller-driver-info (controller-driver-ref c))))

; controller-latest : any/c -> any/c
;   Returns controller latest for the supplied state or lookup arguments.
(define (controller-latest c)
  (define samples (controller-samples c))
  (and (pair? samples) (car samples)))

; controller-assigned-device : any/c -> any/c
;   Returns controller assigned device for the supplied state or lookup arguments.
(define (controller-assigned-device c)
  (define sample (controller-latest c))
  (and sample (controller-sample-device sample)))

; drop-device! : any/c any/c any/c -> any/c
;   Applies drop device to the supplied mutable state.
(define (drop-device! c d id)
  (define owned (hash-ref (controller-connections c) id))
  (hash-remove! (controller-connections c) id)
  ((controller-driver-close-device! d) (connection-handle owned)))

; release-driver! : any/c any/c -> void?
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

; controller-close! : any/c -> void?
;   Applies controller close to the supplied mutable state.
(define (controller-close! c)
  (define d (controller-driver-ref c))
  (set-controller-state! c 'closed)
  (when d (release-driver! c d)))

; handle-failure! : any/c any/c any/c -> list?
;   Applies handle failure to the supplied mutable state.
(define (handle-failure! c d e)
  (set-controller-error! c (exn-message e))
  (set-controller-state! c 'unavailable)
  ;; Preserve the original error if shutdown reports a second error.
  (with-handlers ([exn:fail? void]) (release-driver! c d))
  '())

; wanted? : any/c any/c -> any/c
;   Tests whether wanted holds for the supplied state.
(define (wanted? c dev)
  (define expected (or (controller-guid c) (controller-preferred-guid c)))
  (and (or (not expected) (equal? expected (controller-device-guid dev)))
       (or (controller-device-mapped? dev) (controller-inspect? c))))

; discover! : any/c any/c any/c -> void?
;   Applies discover to the supplied mutable state.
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

; controller-poll! : any/c -> any/c
;   Applies controller poll to the supplied mutable state.
(define (controller-poll! c)
  (controller-poll-all! c)
  (controller-latest c))

; controller-poll-all! : any/c -> any/c
;   Applies controller poll all to the supplied mutable state.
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
