#lang racket/base

;;; Tools / Racket / Controller Test
;; Interactive controller probe and saved event recording.

(require json racket/class racket/cmdline racket/format racket/list racket/string
         "../../input/controller.rkt" "../../input/profiles.rkt")

; hex : any/c [exact-integer?] -> any/c
;   Exercises hex using the explicit fixtures or arguments supplied by this check.
(define (hex n [digits 4]) (~r n #:base 16 #:min-width digits #:pad-string "0"))

; device-info : any/c -> hash?
;   Exercises device info using the explicit fixtures or arguments supplied by this check.
(define (device-info d)
  (hasheq 'id (controller-device-id d)
          'name (controller-device-name d)
          'guid (controller-device-guid d)
          'vendor (hex (controller-device-vendor d))
          'product (hex (controller-device-product d))
          'device_version (hex (controller-device-version d))
          'mapped (controller-device-mapped? d)))

; runtime-info : any/c -> any/c
;   Exercises runtime info using the explicit fixtures or arguments supplied by this check.
(define (runtime-info c)
  (define r (controller-runtime-info c))
  (and r (hasheq 'version (controller-runtime-version r)
                 'revision (controller-runtime-revision r)
                 'library (controller-runtime-library r)
                 'native_main_thread (controller-runtime-main-thread? r)
                 'subsystems (hex (controller-runtime-subsystems r)))))

; action-names : any/c -> list?
;   Exercises action names using the explicit fixtures or arguments supplied by this check.
(define (action-names s)
  (define mask (controller-sample-buttons s))
  (define p (controller-sample-profile s))
  (append (filter (lambda (b) (memq b '(up down left right))) (pad-buttons mask))
          (if (pad-pressed? mask (pad-profile-fire p)) '(fire) '())
          (if (pad-pressed? mask (pad-profile-start p)) '(start) '())
          (if (pad-pressed? mask (pad-profile-select p)) '(select) '())))

; names : any/c -> any/c
;   Exercises names using the explicit fixtures or arguments supplied by this check.
(define (names values) (map symbol->string values))

; describe-sample : any/c -> string?
;   Exercises describe sample using the explicit fixtures or arguments supplied by this check.
(define (describe-sample s)
  (define raw (controller-sample-raw s))
  (string-append
   (format
    "\n~a #~a    Connection ~a    Sample ~a\nProfile: ~a    Available: ~a\
\nMapped pressed: ~a\nIK+ input: ~a\n"
    (controller-device-name (controller-sample-device s)) (controller-sample-id s)
    (controller-sample-generation s) (controller-sample-sequence s)
    (pad-profile-name (controller-sample-profile s))
    (pad-buttons (controller-sample-available s))
    (if (positive? (controller-sample-buttons s)) (pad-buttons
                                                   (controller-sample-buttons s)) "neutral")
    (action-names s))
   (if raw (format
            "SDL transport: ~a\nRaw axes (~a): ~a\nRaw buttons (~a), pressed indic\
es: ~a\nRaw hats (~a): ~a\nMapping: ~a\n"
            (controller-raw-connection raw)
            (length (controller-raw-axes raw)) (controller-raw-axes raw)
            (controller-raw-button-count raw) (controller-raw-buttons raw)
            (length (controller-raw-hats raw)) (controller-raw-hats raw)
            (or (controller-raw-mapping raw) "none")) "")))

; describe : any/c -> string?
;   Exercises describe using the explicit fixtures or arguments supplied by this check.
(define (describe c)
  (define r (controller-runtime-info c))
  (string-append
   (format "Racket ~a (~a)    ~a\n" (version) (system-type 'arch)
           (if r (format "SDL ~a / native main thread: ~a"
                         (controller-runtime-version r) (controller-runtime-main-thread? r))
               "SDL unavailable"))
   (if r (format "~a\n~a (SDL flags 0x~a)\n" (controller-runtime-library r)
                 (controller-runtime-revision r) (hex (controller-runtime-subsystems r))) "")
   (format "\nController: ~a    SDL poll: ~a ms\n" (controller-state c)
           (~r (controller-poll-ms c) #:precision '(= 3)))
   (if (controller-error c) (string-append (controller-error c) "\n") "")
   (if (null? (controller-inventory c)) "No joysticks enumerated.\n"
       (apply string-append
              (for/list ([d (in-list (controller-inventory c))])
                (format "~a  ~a  ~a:~a (rev ~a)  ~a\n  ~a\n"
                        (controller-device-id d) (controller-device-name d)
                        (hex (controller-device-vendor d)) (hex (controller-device-product d))
                        (hex (controller-device-version d))
                        (if (controller-device-mapped? d) "mapped" "raw only")
                        (controller-device-guid d)))))
   (apply string-append (map describe-sample (controller-samples c)))))

; record-limit : exact-integer?
;   Defines record limit in the representation used by this module.
(define record-limit 2048)
(struct recording (path began runtime events count last total truncated?) #:mutable)
;; path : path-string?
;;   Path retained by the recording record.
;; began : real?
;;   Began retained by the recording record.
;; runtime : (or/c #f hash?)
;;   Runtime retained by the recording record.
;; events : (listof hash?)
;;   Events retained by the recording record.
;; count : exact-nonnegative-integer?
;;   Count retained by the recording record.
;; last : (or/c #f list?)
;;   Last retained by the recording record.
;; total : exact-nonnegative-integer?
;;   Total retained by the recording record.
;; truncated? : boolean?
;;   Whether truncated.

; make-recording : any/c any/c -> any/c
;   Exercises make recording using the explicit fixtures or arguments supplied by this check.
(define (make-recording path c)
  (and path (recording path (current-inexact-monotonic-milliseconds)
                       (runtime-info c) '() 0 #f 0 #f)))

; sample-info : any/c -> hash?
;   Exercises sample info using the explicit fixtures or arguments supplied by this check.
(define (sample-info sample)
  (define raw (controller-sample-raw sample))
  (hasheq 'sequence (controller-sample-sequence sample)
          'generation (controller-sample-generation sample)
          'device (device-info (controller-sample-device sample))
          'profile (symbol->string (pad-profile-name (controller-sample-profile sample)))
          'pressed (names (pad-buttons (controller-sample-buttons sample)))
          'available (names (pad-buttons (controller-sample-available sample)))
          'actions (names (action-names sample))
          'raw (if raw
                   (hasheq 'transport (symbol->string (controller-raw-connection raw))
                           'axes (controller-raw-axes raw)
                           'button_count (controller-raw-button-count raw)
                           'buttons (controller-raw-buttons raw)
                           'hats (controller-raw-hats raw)
                           'mapping (or (controller-raw-mapping raw) 'null))
                   'null)))

; record! : any/c any/c any/c -> void?
;   Exercises record using the explicit fixtures or arguments supplied by this check.
(define (record! r c samples)
  (when r
    (define signature
      (list (controller-state c) (controller-inventory c)
            (for/list ([sample (in-list samples)])
              (list (controller-sample-generation sample) (controller-sample-buttons sample)
                    (controller-sample-raw sample)))))
    (set-recording-total! r (add1 (recording-total r)))
    (unless (equal? signature (recording-last r))
      (set-recording-last! r signature)
      (cond
        [(>= (recording-count r) record-limit) (set-recording-truncated?! r #t)]
        [else
         (set-recording-count! r (add1 (recording-count r)))
         (define observations (map sample-info samples))
         (set-recording-events!
          r (cons
             (hasheq 'ms (- (current-inexact-monotonic-milliseconds) (recording-began r))
                     'status (symbol->string (controller-state c))
                     'devices (map device-info (controller-inventory c))
                     'poll_ms (controller-poll-ms c)
                     'sample (if (pair? observations) (car observations) 'null)
                     'samples observations)
             (recording-events r)))]))))

; save! : any/c -> void?
;   Exercises save using the explicit fixtures or arguments supplied by this check.
(define (save! r)
  (when r
    (call-with-output-file (recording-path r)
      (lambda (out)
        (write-json (hasheq 'racket (version) 'architecture (symbol->string (system-type 'arch))
                            'sdl (or (recording-runtime r) 'null)
                            'polls (recording-total r) 'truncated (recording-truncated? r)
                            'observations (reverse (recording-events r)))
                    out)
        (newline out))
      #:exists 'error)
    (printf "IK+ controller recording saved: ~a (~a observations)\n"
            (recording-path r) (recording-count r))))

; run-list : any/c any/c any/c -> any/c
;   Exercises run list using the explicit fixtures or arguments supplied by this check.
(define (run-list open seconds output)
  (define c (open))
  (define r (make-recording output c))
  (dynamic-wind
   void
   (lambda ()
     (define until (+ (current-inexact-monotonic-milliseconds) (* 1000 (or seconds 1))))
     (let loop ()
       (record! r c (controller-poll-all! c))
       (when (and (< (current-inexact-monotonic-milliseconds) until)
                  (not (memq (controller-state c) '(off unavailable))))
         (sleep 0.016)
         (loop)))
     (display (describe c))
     (save! r)
     (when (eq? (controller-state c) 'unavailable) (exit 1)))
   (lambda () (controller-close! c))))

; run-gui : any/c any/c any/c -> any/c
;   Exercises run gui using the explicit fixtures or arguments supplied by this check.
(define (run-gui open seconds output)
  (define (gui name) (dynamic-require 'racket/gui/base name))
  (define frame% (gui 'frame%))
  (define timer% (gui 'timer%))
  (define text% (gui 'text%))
  (define editor-canvas% (gui 'editor-canvas%))
  (define message% (gui 'message%))
  (define button% (gui 'button%))
  ((gui 'queue-callback)
   (lambda ()
     (define c (open))
     (define r (make-recording output c))
     (define ticker #f)
     (define closed? #f)
     (define (close!)
       (unless closed?
         (set! closed? #t)
         (when ticker (send ticker stop))
         (controller-close! c)
         (send window show #f)
         (with-handlers ([exn:fail? (lambda (e) (eprintf "~a\n" (exn-message e)) (exit 1))])
           (save! r))))
     (define window
       (new (class frame% (super-new) (define/augment (on-close) (close!)))
            [label "IK+ Controller Test — SDL3"] [width 800] [height 480]))
     (new message% [parent window] [label
                                    "D-pad: Up, Up-Right, Right, Down-Right, Down, Down-Le\
ft, Left, Up-Left."])
     (new message% [parent window] [label
                                    "Then A, B, Start, Select. Release between presses, th\
en save and close."])
     (define editor (new text%))
     (new editor-canvas% [parent window] [editor editor] [style '(auto-hscroll auto-vscroll)])
     (new button% [parent window] [label (if output "Save and close" "Close")]
          [callback (lambda (_button _event) (close!))])
     (send window show #t)
     (define began (current-inexact-monotonic-milliseconds))
     (define until (and seconds (+ began (* 1000 seconds))))
     (define next-display began)
     (define (poll!)
       (record! r c (controller-poll-all! c))
       (define now (current-inexact-monotonic-milliseconds))
       (when (>= now next-display)
         (set! next-display (+ now 100.0))
         (send editor begin-edit-sequence)
         (send editor lock #f)
         (send editor erase)
         (send editor insert (describe c))
         (send editor set-position 0)
         (send editor lock #t)
         (send editor end-edit-sequence))
       (when (and until (>= now until))
         (display (describe c))
         (define unavailable? (eq? (controller-state c) 'unavailable))
         (close!)
         (when unavailable? (exit 1))))
     (set! ticker (new timer% [notify-callback poll!]))
     (poll!)
     (unless closed? (send ticker start 16)))
   #f))

(module+ main

  ; list? : any/c
  ;   Initializes list before this component begins servicing events.
  (define list? #f)

  ; output : any/c
  ;   Initializes output before this component begins servicing events.
  (define output #f)

  ; seconds : any/c
  ;   Initializes seconds before this component begins servicing events.
  (define seconds #f)

  ; mode : any/c
  ;   Holds mode for the operations in this module.
  (define mode 'auto)

  ; guid : any/c
  ;   Initializes guid before this component begins servicing events.
  (define guid #f)

  ; mappings : any/c
  ;   Initializes mappings before this component begins servicing events.
  (define mappings #f)
  (command-line
   #:program "IK+ controller test"
   #:once-each
   [("--list") "List SDL devices and current state in the terminal" (set! list? #t)]
   [("--record") path "Save a bounded JSON recording on close" (set! output path)]
   [("--seconds") duration "Automatically stop after this many seconds"
                  (define n (string->number duration))
                  (unless (and (real? n) (< 0 n +inf.0))
                    (raise-user-error 'controller-test "--seconds must be a positive number"))
                  (set! seconds n)]
   [("--controller") value "auto or off" (set! mode (string->symbol value))]
   [("--controller-guid") value "Inspect devices with the given SDL GUID" (set! guid value)]
   [("--controller-mappings") path "Load an SDL3 gamepad mapping file" (set! mappings path)]
   #:args () (void))

  ; normalized-guid : (values any/c any/c)
  ;   Binds the related values in the order returned by the initialization expression.
  (define-values (normalized-guid mappings-path)
    (normalize-controller-options mode guid mappings 'controller-test))
  (when (and output (file-exists? output))
    (raise-user-error 'controller-test "recording already exists: ~a" output))
  ((if list? run-list run-gui)
   (lambda () (open-controller #:mode mode #:guid normalized-guid
                               #:mappings mappings-path #:inspect? #t #:all? #t))
   seconds output))
