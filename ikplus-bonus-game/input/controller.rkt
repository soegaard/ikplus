#lang racket/base

(require racket/list racket/runtime-path "profiles.rkt")

(provide open-controller controller-poll! controller-close!
         controller-state controller-error controller-runtime-info
         controller-inventory controller-assigned-device controller-latest
         controller-poll-ms controller-discovery-ms
         normalize-controller-options
         (struct-out controller-device) (struct-out controller-runtime)
         (struct-out controller-sample) (struct-out controller-raw)
         (struct-out controller-driver))

(struct controller-device (id name guid vendor product version mapped?) #:transparent)
(struct controller-runtime (version revision library main-thread? subsystems) #:transparent)
(struct controller-sample (generation device sequence time-ms profile buttons available raw) #:transparent)
(struct controller-raw (connection mapping axes button-count buttons hats) #:transparent)
;; A driver owns all native resources. Only the facade holds its opaque handles.
(struct controller-driver (info update! list-devices open-device connected?
                               read-buttons read-raw close-device! close!) #:transparent)
(struct controller (driver-ref state error guid inspect? clock
                               handle assigned profile inventory next-discovery
                               preferred-guid generation sequence latest poll-ms discovery-ms)
  #:mutable)

(define-runtime-path sdl-driver-path "sdl3.rkt")
(define discovery-interval-ms 250.0)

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

(define (load-driver mappings)
  ((dynamic-require sdl-driver-path 'open-sdl-driver) mappings))

(define (open-controller #:mode [mode 'auto] #:guid [guid #f] #:mappings [mappings #f]
                         #:inspect? [inspect? #f] #:driver [make-driver load-driver]
                         #:clock [clock current-inexact-monotonic-milliseconds])
  (define-values (selector path) (normalize-controller-options mode guid mappings))
  (define c (controller #f 'off #f selector inspect? clock
                        #f #f #f '() -inf.0 #f 0 0 #f 0.0 #f))
  (when (eq? mode 'auto)
    (with-handlers ([exn:fail? (lambda (e)
                                (set-controller-state! c 'unavailable)
                                (set-controller-error! c (exn-message e)))])
      (set-controller-driver-ref! c (make-driver path))
      (set-controller-state! c 'waiting)))
  c)

(define (controller-runtime-info c)
  (and (controller-driver-ref c)
       (controller-driver-info (controller-driver-ref c))))

(define (controller-assigned-device c) (controller-assigned c))

(define (drop-device! c d)
  (define h (controller-handle c))
  (set-controller-handle! c #f)
  (set-controller-assigned! c #f)
  (set-controller-profile! c #f)
  (set-controller-latest! c #f)
  (when h ((controller-driver-close-device! d) h)))

(define (release-driver! c d)
  ;; Retire references before closing; repeat shutdown is harmless.
  (set-controller-driver-ref! c #f)
  (dynamic-wind void (lambda () (drop-device! c d)) (controller-driver-close! d)))

(define (controller-close! c)
  (define d (controller-driver-ref c))
  (set-controller-state! c 'closed)
  (when d (release-driver! c d)))

(define (handle-failure! c d e)
  (set-controller-error! c (exn-message e))
  (set-controller-state! c 'unavailable)
  ;; Preserve the original error if shutdown reports a second error.
  (with-handlers ([exn:fail? void]) (release-driver! c d))
  #f)

(define (wanted? c dev)
  (define expected (or (controller-guid c) (controller-preferred-guid c)))
  (and (or (not expected) (equal? expected (controller-device-guid dev)))
       (or (controller-device-mapped? dev) (controller-inspect? c))))

(define (discover! c d began)
  (define inventory (sort ((controller-driver-list-devices d)) < #:key controller-device-id))
  (set-controller-inventory! c inventory)
  (set-controller-next-discovery! c (+ began discovery-interval-ms))
  (unless (controller-handle c)
    (define eligible (filter (lambda (dev) (wanted? c dev)) inventory))
    ;; Diagnostics can inspect an unmapped joystick; gameplay needs a mapping.
    (define-values (mapped unmapped) (partition controller-device-mapped? eligible))
    (for/or ([dev (in-list (append mapped unmapped))])
      (define h ((controller-driver-open-device d) dev (controller-inspect? c)))
      (and h
           (begin
             (set-controller-handle! c h)
             (set-controller-assigned! c dev)
             (set-controller-profile!
              c (profile-for-device (controller-device-name dev)
                                    (controller-device-vendor dev)
                                    (controller-device-product dev)))
             (set-controller-preferred-guid! c (controller-device-guid dev))
             (set-controller-generation! c (add1 (controller-generation c)))
             (set-controller-state! c 'connected)
             #t)))))

(define (controller-poll! c)
  (define d (controller-driver-ref c))
  (set-controller-discovery-ms! c #f)
  (and d
       (with-handlers ([exn:fail? (lambda (e) (handle-failure! c d e))])
         (define clock (controller-clock c))
         (define began (clock))
         ((controller-driver-update! d))
         (define lost? (and (controller-handle c)
                            (not ((controller-driver-connected? d) (controller-handle c)))))
         (when lost?
           (drop-device! c d)
           (set-controller-state! c 'disconnected)
           ;; Report the loss this pass even if a replacement is ready.
           (set-controller-next-discovery! c -inf.0))
         (define checked-at (clock))
         (define read-began
           (cond [(and (not lost?) (>= checked-at (controller-next-discovery c)))
                  (discover! c d checked-at)
                  (define discovered-at (clock))
                  (set-controller-discovery-ms! c (- discovered-at checked-at))
                  discovered-at]
                 [else checked-at]))
         (define h (controller-handle c))
         (define-values (buttons available)
           (if h ((controller-driver-read-buttons d) h) (values 0 0)))
         (define observed-at (clock))
         (set-controller-poll-ms! c (+ (- checked-at began) (- observed-at read-began)))
         (define s
           (and h
                (begin
                  (set-controller-sequence! c (add1 (controller-sequence c)))
                  (controller-sample
                   (controller-generation c) (controller-assigned c) (controller-sequence c)
                   observed-at (controller-profile c) buttons available
                   (and (controller-inspect? c) ((controller-driver-read-raw d) h))))))
         (set-controller-latest! c s)
         s)))
