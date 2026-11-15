#lang racket/base

(require json racket/class racket/cmdline racket/format racket/list racket/string
         "../input/controller.rkt" "../input/profiles.rkt")

(define (hex n [digits 4]) (~r n #:base 16 #:min-width digits #:pad-string "0"))

(define (device-info d)
  (hasheq 'id (controller-device-id d)
          'name (controller-device-name d)
          'guid (controller-device-guid d)
          'vendor (hex (controller-device-vendor d))
          'product (hex (controller-device-product d))
          'device_version (hex (controller-device-version d))
          'mapped (controller-device-mapped? d)))

(define (runtime-info c)
  (define r (controller-runtime-info c))
  (and r (hasheq 'version (controller-runtime-version r)
                 'revision (controller-runtime-revision r)
                 'library (controller-runtime-library r)
                 'native_main_thread (controller-runtime-main-thread? r)
                 'subsystems (hex (controller-runtime-subsystems r)))))

(define (action-names s)
  (define mask (controller-sample-buttons s))
  (define p (controller-sample-profile s))
  (append (filter (lambda (b) (memq b '(up down left right))) (pad-buttons mask))
          (if (pad-pressed? mask (pad-profile-fire p)) '(fire) '())
          (if (pad-pressed? mask (pad-profile-start p)) '(start) '())
          (if (pad-pressed? mask (pad-profile-select p)) '(select) '())))
(define (names values) (map symbol->string values))

(define (describe c)
  (define r (controller-runtime-info c))
  (define s (controller-latest c))
  (define raw (and s (controller-sample-raw s)))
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
   (if s (format "\nSelected: ~a    Connection ~a    Sample ~a\nProfile: ~a    Available: ~a\nMapped pressed: ~a\nIK+ input: ~a\n"
                 (controller-device-id (controller-sample-device s))
                 (controller-sample-generation s) (controller-sample-sequence s)
                 (pad-profile-name (controller-sample-profile s))
                 (pad-buttons (controller-sample-available s))
                 (or (and (positive? (controller-sample-buttons s))
                          (pad-buttons (controller-sample-buttons s))) "neutral")
                 (action-names s)) "")
   (if raw (format "\nSDL transport: ~a\nRaw axes (~a): ~a\nRaw buttons (~a), pressed indices: ~a\nRaw hats (~a): ~a\nMapping: ~a\n"
                   (controller-raw-connection raw)
                   (length (controller-raw-axes raw)) (controller-raw-axes raw)
                   (controller-raw-button-count raw) (controller-raw-buttons raw)
                   (length (controller-raw-hats raw)) (controller-raw-hats raw)
                   (or (controller-raw-mapping raw) "none")) "")))

(define record-limit 2048)
(struct recording (path began runtime events count last total truncated?) #:mutable)
(define (make-recording path c)
  (and path (recording path (current-inexact-monotonic-milliseconds)
                       (runtime-info c) '() 0 #f 0 #f)))

(define (record! r c sample)
  (when r
    (define raw (and sample (controller-sample-raw sample)))
    (define signature
      (list (controller-state c) (and sample (controller-sample-generation sample))
            (and sample (controller-sample-buttons sample)) raw (controller-inventory c)))
    (set-recording-total! r (add1 (recording-total r)))
    (unless (equal? signature (recording-last r))
      (set-recording-last! r signature)
      (cond
        [(>= (recording-count r) record-limit) (set-recording-truncated?! r #t)]
        [else
         (set-recording-count! r (add1 (recording-count r)))
         (set-recording-events!
          r (cons
             (hasheq 'ms (- (current-inexact-monotonic-milliseconds) (recording-began r))
                     'status (symbol->string (controller-state c))
                     'devices (map device-info (controller-inventory c))
                     'poll_ms (controller-poll-ms c)
                     'sample
                     (if sample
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
                                          'null))
                         'null))
             (recording-events r)))]))))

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

(define (run-list open seconds output)
  (define c (open))
  (define r (make-recording output c))
  (dynamic-wind
    void
    (lambda ()
      (define until (+ (current-inexact-monotonic-milliseconds) (* 1000 (or seconds 1))))
      (let loop ()
        (record! r c (controller-poll! c))
        (when (and (< (current-inexact-monotonic-milliseconds) until)
                   (not (memq (controller-state c) '(off unavailable))))
          (sleep 0.016)
          (loop)))
      (display (describe c))
      (save! r)
      (when (eq? (controller-state c) 'unavailable) (exit 1)))
    (lambda () (controller-close! c))))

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
     (new message% [parent window] [label "D-pad: Up, Up-Right, Right, Down-Right, Down, Down-Left, Left, Up-Left."])
     (new message% [parent window] [label "Then A, B, Start, Select. Release between presses, then save and close."])
     (define editor (new text%))
     (new editor-canvas% [parent window] [editor editor] [style '(auto-hscroll auto-vscroll)])
     (new button% [parent window] [label (if output "Save and close" "Close")]
          [callback (lambda (_button _event) (close!))])
     (send window show #t)
     (define began (current-inexact-monotonic-milliseconds))
     (define until (and seconds (+ began (* 1000 seconds))))
     (define next-display began)
     (define (poll!)
       (define s (controller-poll! c))
       (record! r c s)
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
  (define list? #f)
  (define output #f)
  (define seconds #f)
  (define mode 'auto)
  (define guid #f)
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
   [("--controller-guid") value "Select a device with the given SDL GUID" (set! guid value)]
   [("--controller-mappings") path "Load an SDL3 gamepad mapping file" (set! mappings path)]
   #:args () (void))
  (define-values (normalized-guid mappings-path)
    (normalize-controller-options mode guid mappings 'controller-test))
  (when (and output (file-exists? output))
    (raise-user-error 'controller-test "recording already exists: ~a" output))
  ((if list? run-list run-gui)
   (lambda () (open-controller #:mode mode #:guid normalized-guid
                               #:mappings mappings-path #:inspect? #t))
   seconds output))
