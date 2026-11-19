#lang racket/base

;;; Tools / Racket / Deterministic Title Capture

;; Exports a reproducible title-screen sequence for comparing the reconstructed animation with the
;; original game. The command runs the title model and its RGBA compositor offscreen; it does not
;; launch the application or depend on display refresh timing.
;;
;; A supplied 32-bit seed, layout A/B and particle starting pattern determine the replay. Each 50 Hz
;; service produces a model snapshot in timeline.jsonl. Selected stage checkpoints and
;; miniature-fighter advances produce PNGs, with separate hashes for planar frame bytes and the
;; 320-by-200 RGBA result. The manifest records inputs, asset fingerprint, completion and
;; captured-frame metadata, and a contact sheet collects representative stages.
;;
;; The command-line entry point requires a new output directory and accepts --seed, --layout,
;; --particle-start and --limit. --all writes every tick as a PNG instead of only checkpoints.
;; Rendering reads the current state before the next title-step!, preserving the same service/frame
;; relationship used by the game.

(require racket/class racket/cmdline racket/draw racket/file racket/format racket/list
         json
         "../../title/bank.rkt" "../../title/model.rkt")

; digest : bytes? -> string?
;   Formats a byte string's SHA-256 digest for capture manifests and frame comparisons.
(define (digest data)
  (apply string-append
         (for/list ([b (in-bytes (sha256-bytes data))])
           (~r b #:base 16 #:min-width 2 #:pad-string "0"))))

; number-argument : string? string? exact-integer? exact-integer? -> exact-integer?
;   Parses an integer command-line option and rejects values outside its inclusive limits.
(define (number-argument who value low high)
  (define n (string->number value))
  (unless (and (exact-integer? n) (<= low n high))
    (raise-user-error 'title-capture "~a must be an integer from ~a through ~a" who low high))
  n)

; bitmap-from-rgba : bytes? -> (is-a?/c bitmap%)
;   Converts a logical 320-by-200 RGBA frame to an opaque Racket bitmap using ARGB byte order.
(define (bitmap-from-rgba rgba)
  (define pixels (bytes-copy rgba))
  (for ([i (in-range 0 (bytes-length rgba) 4)])
    (bytes-set! pixels i 255)
    (bytes-set! pixels (+ i 1) (bytes-ref rgba i))
    (bytes-set! pixels (+ i 2) (bytes-ref rgba (+ i 1)))
    (bytes-set! pixels (+ i 3) (bytes-ref rgba (+ i 2))))
  (define bitmap (make-bitmap 320 200))
  (send bitmap set-argb-pixels 0 0 320 200 pixels)
  bitmap)

; save-png : (is-a?/c bitmap%) path-string? -> void?
;   Writes a bitmap as PNG and raises an error if the encoder cannot save it.
(define (save-png bitmap file)
  (unless (send bitmap save-file file 'png)
    (error 'title-capture "could not write ~a" file)))

; checkpoint? : (integer-in 0 32) exact-nonnegative-integer? exact-nonnegative-integer?
;     exact-nonnegative-integer? boolean? -> (or/c boolean? (listof exact-nonnegative-integer?))
;   Selects script boundaries and known particle, puzzle, preview and help milestones for frame
;   capture.
(define (checkpoint? stage tick frame exit preview-advanced?)
  (or (zero? tick)
      (and (= stage 2) (memv tick '(100 200 299 300 389 390 450 451)))
      (and preview-advanced? (memv frame '(15 16 17 31 32 33 72 140)))
      (and (= stage 23) (memv tick '(1 58 59)))
      (and (= stage 27) (memv tick '(39 78 79 80 119 158 159)))
      (and (= stage 31) (memv tick '(60 210 440 720 909)))
      (and preview-advanced? (= exit 18))
      (= exit 19)))

; contact-frame? : (integer-in 0 32) exact-nonnegative-integer? -> (or/c boolean? (listof
;     exact-nonnegative-integer?))
;   Selects representative title-stage ticks for the visual contact sheet.
(define (contact-frame? stage tick)
  (or (and (= stage 2) (memv tick '(100 300 390)))
      (and (= stage 14) (= tick 95))
      (and (= stage 18) (= tick 0))
      (and (= stage 23) (= tick 30))
      (and (= stage 25) (= tick 0))
      (and (= stage 27) (= tick 113))
      (and (= stage 31) (memv tick '(60 210 440 720)))))

; write-contact-sheet : (listof (cons/c path-string? string?)) path-string? -> void?
;   Arranges captured frames and labels into a three-column PNG sheet.
(define (write-contact-sheet entries path)
  (define columns 3)
  (define rows (ceiling (/ (length entries) columns)))
  (define cell-width 328)
  (define cell-height 226)
  (define sheet (make-bitmap (* columns cell-width) (* rows cell-height)))
  (define dc (new bitmap-dc% [bitmap sheet]))
  (send dc set-background (make-color 15 19 28))
  (send dc clear)
  (send dc set-text-foreground (make-color 230 233 239))
  (for ([entry (in-list entries)] [i (in-naturals)])
    (define x (+ 4 (* cell-width (remainder i columns))))
    (define y (+ 4 (* cell-height (quotient i columns))))
    (send dc draw-bitmap (read-bitmap (car entry)) x y)
    (send dc draw-text (cdr entry) (+ x 2) (+ y 202)))
  (send dc set-bitmap #f)
  (save-png sheet path))

(module+ main

  ; seed : (integer-in 0 #xffffffff)
  ;   Command-line random seed used to reproduce the captured title sequence.
  (define seed #x1988)

  ; layout : (or/c 'A 'B)
  ;   Puzzle layout selector, A or B, for this capture.
  (define layout 'A)

  ; pattern : (integer-in 0 3)
  ;   Opening particle launch-pattern selector from 0 through 3.
  (define pattern 0)

  ; limit : exact-positive-integer?
  ;   Maximum number of 50 Hz title services before capture stops.
  (define limit 3200)

  ; all? : boolean?
  ;   Whether to save every tick as a PNG instead of only selected checkpoints.
  (define all? #f)

  ; output : string?
  ;   Command-line destination directory for frame PNGs, metadata and the contact sheet.
  (define output
    (command-line
     #:program "title-capture"
     #:once-each
     [("--seed") value "Decimal 32-bit seed (default 6536)"
                 (set! seed (number-argument "seed" value 0 #xffffffff))]
     [("--layout") value "A or B (default A)"
                   (unless (member value '("A" "B")) (raise-user-error 'title-capture
                                                                       "layout must be A or B"))
                   (set! layout (string->symbol value))]
     [("--particle-start") value "Starting pattern 0 through 3 (default 0)"
                           (set! pattern (number-argument "particle start" value 0 3))]
     [("--limit") value "Maximum ticks (default 3200)"
                  (set! limit (number-argument "limit" value 1 10000))]
     [("--all") "Write a PNG for every tick"
                (set! all? #t)]
     #:args (directory)
     directory))

  ; bank : title-bank?
  ;   Validated original title assets used by the capture simulation.
  (define bank (load-title-bank))

  ; title : title-state?
  ;   Deterministic title simulation configured from the command-line options.
  (define title (make-title-state bank #:seed seed #:layout layout #:particle-start pattern))

  ; rgba : bytes?
  ;   Reusable 320-by-200 RGBA buffer for rendered capture frames.
  (define rgba (make-bytes (* 320 200 4)))

  ; previous-preview-frame : exact-nonnegative-integer?
  ;   Previous miniature-fighter frame counter, used to detect a newly advanced preview.
  (define previous-preview-frame 0)

  ; frames : (listof (hash/c symbol? jsexpr?))
  ;   Captured frame metadata accumulated for the output manifest.
  (define frames '())

  ; contact-frames : (listof (cons/c path? string?))
  ;   Captured PNG paths and labels selected for the contact sheet.
  (define contact-frames '())
  (make-directory output)
  (call-with-output-file (build-path output "timeline.jsonl")
    (lambda (out)
      (for ([step (in-range (add1 limit))])
        (define snapshot (title-snapshot title))
        (define stage (title-state-stage title))
        (define tick (title-state-tick title))
        (define frame (title-state-preview-frame title))
        (define preview-advanced? (not (= frame previous-preview-frame)))
        (set! previous-preview-frame frame)
        (write-json snapshot out)
        (newline out)
        (define for-sheet? (contact-frame? stage tick))
        (when (or all? for-sheet?
                  (checkpoint? stage tick frame (title-state-exit-visits title) preview-advanced?))
          (title-write-rgba! title rgba)
          (define name (format "~a-stage-~a.png" (~r step #:min-width 4 #:pad-string "0") stage))
          (define path (build-path output name))
          (save-png (bitmap-from-rgba rgba) path)
          (set! frames (cons (hasheq 'file name 'snapshot snapshot
                                     'planar_sha256 (digest (title-frame-bytes title))
                                     'rgba_sha256 (digest rgba))
                             frames))
          (when for-sheet?
            (set! contact-frames (cons (cons path (format "~a  ~a / ~a"
                                                          (title-stage-name title) stage tick))
                                       contact-frames))))
        #:break (title-finished? title)
        (when (< step limit) (title-step! title)))))
  (unless (null? contact-frames)
    (write-contact-sheet (reverse contact-frames) (build-path output "contact-sheet.png")))
  (call-with-output-file (build-path output "manifest.json")
    (lambda (out)
      (write-json (hasheq 'schema "ikplus.title-capture.v1" 'completed (title-finished? title)
                          'ticks (title-state-service-count title) 'seed seed 'layout
                          (symbol->string layout)
                          'particle_start pattern 'title_bank_sha256 (title-bank-fingerprint bank)
                          'frames (reverse frames))
                  out)
      (newline out)))
  (unless (title-finished? title)
    (raise-user-error 'title-capture "title did not finish within ~a ticks (see ~a)" limit output))
  (printf "IK+ title captured ~a PNGs over ~a ticks in ~a\n"
          (length frames) (title-state-service-count title) output))
