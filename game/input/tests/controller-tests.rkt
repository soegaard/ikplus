#lang racket/base

;;; Input / Discovery and Resource Lifecycle Tests

;; Exercises controller.rkt using an injected driver and controllable monotonic clock, so discovery
;; and reconnect behavior can be checked without SDL or physical devices. The mutable rig supplies
;; inventory, button masks and failures and records update/open/close/quit calls.
;;
;; Scenarios cover deterministic device selection, simultaneous handles, failed opens, GUID
;; restrictions, raw inspection and throttled discovery. Failure tests verify that disabled or
;; unavailable backends do not repeatedly reload and that resources are released when reads fail.
;; Option checks reject invalid selectors and mapping files. Run with raco test; the event log makes
;; lifecycle ordering observable.

(require rackunit racket/file racket/list "fixtures.rkt" "../controller.rkt" "../profiles.rkt")

(struct rig (devices refused read-fails? buttons time events) #:mutable)
;; devices : (listof controller-device?)
;;   Device descriptors returned by the fake driver's inventory scan.
;; refused : (listof exact-nonnegative-integer?)
;;   Instance IDs for which the fake open callback should fail.
;; read-fails? : boolean?
;;   Forces button reads to raise a device-failure exception.
;; buttons : (or/c exact-nonnegative-integer? hash?)
;;   Common button mask, or per-device hash of masks, returned by fake polling.
;; time : real?
;;   Controllable monotonic time in milliseconds used to test discovery deadlines.
;; events : list?
;;   Reverse-chronological log of update, enumeration, open, close and quit calls.

; make-rig : -> rig?
;   Creates an empty fake inventory with zero time, no pressed buttons and no injected failures.
(define (make-rig) (rig '() '() #f 0 0.0 '()))

; fake-driver : rig? -> controller-driver?
;   Builds driver callbacks over the mutable fixture, logging resource operations and simulating
;   polling failures.
(define (fake-driver r)
  (define (log! entry) (set-rig-events! r (cons entry (rig-events r))))
  (controller-driver
   (controller-runtime "test" "fake" #f #t #x6200)
   (lambda () (log! 'update))
   (lambda () (log! 'enumerate) (rig-devices r))
   (lambda (d inspect?)
     (define id (controller-device-id d))
     (log! (list 'open id inspect?))
     (and (not (memv id (rig-refused r))) id))
   (lambda (id) (for/or ([d (in-list (rig-devices r))]) (= (controller-device-id d) id)))
   (lambda (id)
     (when (rig-read-fails? r) (error 'fake "device failed while reading"))
     (define buttons (rig-buttons r))
     (values (if (hash? buttons) (hash-ref buttons id 0) buttons)
             (pad-mask 'up 'down 'left 'right 'south 'east 'start 'back)))
   (lambda (_) (controller-raw 'wired #f '(0 0) 4 '() '()))
   (lambda (id) (log! (list 'close id)))
   (lambda () (log! 'quit))))

; connect : rig? [#:guid (or/c #f string?)] [#:inspect? boolean?] -> controller?
;   Opens a controller manager against the fake driver and its controllable clock.
(define (connect r #:guid [guid #f] #:inspect? [inspect? #f])
  (open-controller #:guid guid #:inspect? inspect? #:driver (lambda (_) (fake-driver r))
                   #:clock (lambda () (rig-time r))))

; tick! : rig? controller? [real?] -> (or/c #f controller-sample?)
;   Advances the fake clock and polls the controller once.
(define (tick! r c [ms 250.0])
  (set-rig-time! r (+ (rig-time r) ms))
  (controller-poll! c))

; other : controller-device?
;   A second controller identity with a different instance ID and GUID for device-selection tests.
(define other
  (struct-copy controller-device nes30 [id 9] [name "Other Pad"] [guid (make-string 32 #\a)]))

; replacement : controller-device?
;   The NES30 identity with a new instance ID, representing reconnection of the same model.
(define replacement (struct-copy controller-device nes30 [id 10]))

(test-case "One update services all handles and a failed open does not discard other pads"
  (define r (make-rig))
  (define third (struct-copy controller-device nes30 [id 15]))
  (set-rig-devices! r (list third other nes30 replacement))
  (set-rig-refused! r (list (controller-device-id other)))
  (set-rig-buttons! r (hash 1 pad-left 10 pad-start 15 pad-down))
  (define c (open-controller #:all? #t #:driver (lambda (_) (fake-driver r))
                             #:clock (lambda () (rig-time r))))
  (define first (controller-poll-all! c))
  (check-equal? (map controller-sample-id first) '(1 10 15))
  (check-equal? (map controller-sample-buttons first) (list pad-left pad-start pad-down))
  (set-rig-devices! r (list nes30 third))
  (check-equal? (map controller-sample-id (controller-poll-all! c)) '(1 15))
  (check-equal? (count (lambda (e) (eq? e 'update)) (rig-events r)) 2)
  (check-equal? (count (lambda (e) (eq? e 'enumerate)) (rig-events r)) 1)
  (controller-close! c)
  (controller-close! c)
  (check-equal? (count (lambda (e) (eq? e 'quit)) (rig-events r)) 1)
  (for ([id '(1 10 15)])
    (check-equal? (count (lambda (e) (equal? e (list 'close id))) (rig-events r)) 1)))

(test-case "Auto waits, orders eligible devices, and does not switch while assigned"
  (define r (make-rig))
  (define c (connect r))
  (check-false (tick! r c))
  (check-eq? (controller-state c) 'waiting)
  (set-rig-devices! r (list other nes30))
  (check-false (tick! r c 16))
  (check-equal? (controller-assigned-device c) #f)
  (define first (tick! r c))
  (check-equal? (controller-sample-device first) nes30)
  (check-equal? (controller-sample-generation first) 1)
  (set-rig-devices! r (list nes30))
  (check-equal? (controller-sample-device (tick! r c)) nes30)
  (set-rig-devices! r (list other nes30))
  (set-rig-buttons! r (pad-mask 'up 'right 'south))
  (check-equal? (controller-sample-buttons (tick! r c 16)) (rig-buttons r))
  (check-equal? (filter list? (reverse (rig-events r))) '((open 1 #f)))
  (controller-close! c))

(test-case
  "Disconnect reports loss before replacement, accepts only the same profile, and closes once"
  (define r (make-rig))
  (set-rig-devices! r (list nes30 other))
  (define c (connect r))
  (define first (tick! r c))
  (set-rig-devices! r (list other))
  (check-false (tick! r c 16))
  (check-eq? (controller-state c) 'disconnected)
  (check-false (tick! r c 16))
  (check-false (controller-assigned-device c))
  (set-rig-devices! r (list other replacement))
  (define second (tick! r c))
  (check-equal? (controller-sample-device second) replacement)
  (check-equal? (controller-sample-generation second) 2)
  (check-true (> (controller-sample-sequence second) (controller-sample-sequence first)))
  (controller-close! c)
  (controller-close! c)
  (check-false (tick! r c))
  (check-eq? (controller-state c) 'closed)
  (check-equal? (filter (lambda (x) (or (list? x) (eq? x 'quit))) (reverse (rig-events r)))
                '((open 1 #f) (close 1) (open 10 #f) (close 10) quit)))

(test-case "GUID selection, raw diagnostics and open failure are distinct"
  (define r (make-rig))
  (define unmapped (struct-copy controller-device nes30 [mapped? #f]))
  (set-rig-devices! r (list unmapped other))
  (define gameplay (connect r #:guid (string-upcase (controller-device-guid unmapped))))
  (check-false (tick! r gameplay))
  (check-equal? (controller-inventory gameplay) (list unmapped other))
  (controller-close! gameplay)
  (define diagnostic (connect r #:guid (controller-device-guid unmapped) #:inspect? #t))
  (define sample (tick! r diagnostic))
  (check-equal? (controller-sample-device sample) unmapped)
  (check-eq? (controller-raw-connection (controller-sample-raw sample)) 'wired)
  (controller-close! diagnostic)
  (set-rig-devices! r (list nes30 other))
  (set-rig-refused! r (list (controller-device-id nes30)))
  (define c (connect r))
  (check-equal? (controller-sample-device (tick! r c)) other)
  (controller-close! c))

(test-case "Disabled, unavailable and failed backends do not try to load or reopen every tick"
  (define opens 0)
  (define (fail _) (set! opens (add1 opens)) (error 'fake "missing library or symbol"))
  (define off (open-controller #:mode 'off #:driver fail))
  (check-false (controller-poll! off))
  (check-equal? opens 0)
  (define unavailable (open-controller #:driver fail))
  (for ([i (in-range 10)]) (check-false (controller-poll! unavailable)))
  (check-equal? opens 1)
  (check-eq? (controller-state unavailable) 'unavailable)
  (check-regexp-match #rx"missing library" (controller-error unavailable))
  (define r (make-rig))
  (set-rig-devices! r (list nes30))
  (define c (connect r))
  (check-not-false (tick! r c))
  (set-rig-read-fails?! r #t)
  (check-false (tick! r c 16))
  (check-eq? (controller-state c) 'unavailable)
  (check-false (controller-latest c))
  (check-false (controller-assigned-device c))
  (controller-close! c)
  (check-equal? (take (rig-events r) 2) '(quit (close 1))))

(test-case "CLI options reject invalid GUIDs, disabled selection and missing mappings"
  (check-exn exn:fail:user? (lambda () (normalize-controller-options 'maybe #f #f)))
  (check-exn exn:fail:user? (lambda () (normalize-controller-options 'auto "abc" #f)))
  (check-exn exn:fail:user? (lambda () (normalize-controller-options 'off
                                                                     (make-string 32 #\0) #f)))
  (define temporary (make-temporary-file "ikplus-mapping-~a" 'directory))
  (dynamic-wind void
                (lambda ()
                  (check-exn exn:fail:user?
                             (lambda () (normalize-controller-options
                                         'auto #f (build-path temporary "absent.txt")))))
                (lambda () (delete-directory temporary))))
