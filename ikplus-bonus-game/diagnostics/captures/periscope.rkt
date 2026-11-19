#lang racket

;;; Captures / Periscope Recording and Export

;; Records all eight original periscope scripts together, then exports the frozen sequence for
;; frame-by-frame comparison. The exported periscope@ unit supplies periscope^ and owns showcase
;; state, retained snapshots, progress and export resources.
;;
;; The application service records 512 captured-periscope-frame values, including periscope/wake
;; views and water variants. Export replays them through the shared scenery painters onto a reusable
;; 320-by-200 CPU surface. An unused output directory receives frames.csv, viewer files and numbered
;; PNGs. Simulation stops during deferred encoding, with small GUI-timer batches keeping export
;; cancellable.
;;
;; preview-periscope! starts recording and disables competing capture controls.
;; begin-periscope-export! starts the deferred write phase. cancel-periscope-capture! and
;; completion/error paths retire the timer/surface and restore interactive service; automatic capture
;; runs report their result and exit. Accessors expose recording storage and progress to
;; service/rendering.

(require racket/class
         racket/file
         racket/format
         racket/gui/base
         (except-in skia make-font)
         skia/bitmap
         "../../audio/effects-engine.rkt"
         "../../scenery/background.rkt")
(require racket/unit
         "../../graphics/assets.rkt"
         "../../graphics/geometry.rkt"
         "config.rkt"
         "../../app/interfaces.rkt"
         "../../app/state-link.rkt")

(provide periscope@)

; periscope@ : unit?
;   Records the eight periscope showcases and exports their frozen frames with matching water effects.
(define-unit periscope@
  (import configuration^ ambient^ audio^ clock^ diagnostics^ lifecycle^ pause^ presenter^
          scenery^ scenery-render^ scenes^ service^ window^)
  (export periscope^)

  ; ambient-button : syntax
  ;   Shared access to the diagnostics button that starts the ambient-animation capture.
  (define-state-link ambient-button ambient-button-ref ambient-button-set!)

  ; ambient-export-timer : syntax
  ;   Shared access to the GUI timer that exports recorded ambient frames incrementally.
  (define-state-link ambient-export-timer ambient-export-timer-ref ambient-export-timer-set!)

  ; ambient-recording : syntax
  ;   Shared access to the recorded ambient frames awaiting playback or PNG export.
  (define-state-link ambient-recording ambient-recording-ref ambient-recording-set!)

  ; bird-button : syntax
  ;   Shared access to the diagnostics button that starts the bird capture.
  (define-state-link bird-button bird-button-ref bird-button-set!)

  ; closed? : syntax
  ;   Shared access to the flag preventing callbacks from using resources after window shutdown.
  (define-state-link closed? closed?-ref closed?-set!)

  ; cpu-art : syntax
  ;   Shared access to the courtyard, font and sprite images loaded for raster rendering.
  (define-state-link cpu-art cpu-art-ref cpu-art-set!)

  ; effects : syntax
  ;   Shared access to the audio engine that sends music and sound-effect commands to its worker.
  (define-state-link effects effects-ref effects-set!)

  ; pacman-button : syntax
  ;   Shared access to the diagnostics button that starts the Pac-Man capture.
  (define-state-link pacman-button pacman-button-ref pacman-button-set!)

  ; paused? : syntax
  ;   Shared access to the application freeze flag checked before simulation updates.
  (define-state-link paused? paused?-ref paused?-set!)

  ; periscope-button : syntax
  ;   Shared access to the diagnostics button that starts the periscope capture.
  (define-state-link periscope-button periscope-button-ref periscope-button-set!)

  ; scenery? : syntax
  ;   Shared access to the flag enabling the courtyard background image.
  (define-state-link scenery? scenery?-ref scenery?-set!)

  ; ticker : syntax
  ;   Shared access to the GUI timer driving input polling, simulation and frame requests.
  (define-state-link ticker ticker-ref ticker-set!)

  ; window : syntax
  ;   Shared access to the top-level game frame.
  (define-state-link window window-ref window-set!)

  ; periscope-showcase-state : (or/c #f periscope-showcase?)
  ;   The independent periscope scripts shown together in capture mode.
  (define periscope-showcase-state #f)

  ; periscope-recording : (or/c #f (vectorof (or/c #f captured-periscope-frame?)))
  ;   The recorded periscope frames awaiting playback or PNG export.
  (define periscope-recording #f)

  ; periscope-recorded-count : exact-nonnegative-integer?
  ;   The number of periscope frames recorded so far.
  (define periscope-recorded-count 0)

  ; periscope-export-directory : (or/c #f path?)
  ;   Destination directory reserved for the current periscope recording and its exported files.
  (define periscope-export-directory #f)

  ; periscope-export-index : exact-nonnegative-integer?
  ;   Zero-based index of the next recorded periscope frame to export as PNG.
  (define periscope-export-index 0)

  ; periscope-export-surface : (or/c #f surface?)
  ;   Reusable raster surface on which recorded periscope frames are composed for PNG export.
  (define periscope-export-surface #f)

  ; periscope-export-timer : (or/c #f (is-a?/c timer%))
  ;   The GUI timer that exports recorded periscope frames incrementally.
  (define periscope-export-timer #f)

  ; periscope-capture-status : string?
  ;   The progress text for recording and exporting periscope frames.
  (define periscope-capture-status "Periscope capture: idle")

  ; set-periscope-capture-status! : string? -> void?
  ;   Changes capture progress text and refreshes the diagnostics labels.
  (define (set-periscope-capture-status! message)
    (set! periscope-capture-status message)
    (refresh-labels!))

  ; stop-periscope-export! : -> void?
  ;   Stops the incremental export timer and releases its raster surface.
  (define (stop-periscope-export!)
    (when periscope-export-timer
      (send periscope-export-timer stop)
      (set! periscope-export-timer #f))
    (when periscope-export-surface
      (skia-close! periscope-export-surface)
      (set! periscope-export-surface #f)))

  ; cancel-periscope-capture! : -> void?
  ;   Cancels recording/export, clears retained frames, reenables capture controls and resumes the
  ;   game timer if export had stopped it.
  (define (cancel-periscope-capture!)
    (define busy? (or periscope-recording periscope-export-timer))
    (define exporting? (or periscope-export-timer periscope-export-surface))
    (stop-periscope-export!)
    (set! periscope-showcase-state #f)
    (set! periscope-recording #f)
    (set! periscope-recorded-count 0)
    (set! periscope-export-index 0)
    (when periscope-button (send periscope-button enable #t))
    (when ambient-button (send ambient-button enable #t))
    (when bird-button (send bird-button enable #t))
    (when pacman-button (send pacman-button enable #t))
    (when exporting?
      (reset-clock!)
      (when (and ticker (not closed?)) (send ticker start 16)))
    (when busy?
      ;; Preserve any already written frames: never remove partial captures.
      (set-periscope-capture-status! "Periscope capture: canceled")))

  ; next-periscope-output-directory : -> path?
  ;   Finds an unused numbered directory under the selected periscope capture root without overwriting
  ;   an earlier recording.
  (define (next-periscope-output-directory)
    (make-directory* periscope-capture-root)
    (let loop ([serial 1])
      (define directory
        (build-path periscope-capture-root
                    (format "periscopes-~a"
                            (~r serial #:min-width 3 #:pad-string "0"))))
      (if (or (directory-exists? directory) (file-exists? directory))
          (loop (add1 serial))
          directory)))

  ; write-periscope-csv! : path-string? -> void?
  ;   Writes each recorded periscope location, script pose, screen position and wake frame to
  ;   frames.csv.
  (define (write-periscope-csv! directory)
    (call-with-output-file (build-path directory "frames.csv")
      (lambda (out)
        (displayln "frame,tick,location,script,draw_x,draw_y,pose,wake" out)
        (for ([i (in-range periscope-capture-length)])
          (define frame (vector-ref periscope-recording i))
          (define poses
            (for/hash ([p (in-list (captured-periscope-frame-views frame))])
              (values (periscope-view-location-index p) p)))
          (for ([location (in-range 8)])
            (define p (hash-ref poses location #f))
            (fprintf out "~a,~a,~a,~a,~a,~a,~a,~a\n"
                     (add1 i) (add1 i) location location
                     (if p (- (periscope-view-x p) 32) "")
                     (if p (periscope-view-y p) "")
                     (cond [(not p) "END"]
                           [(= (periscope-view-frame p) #xfe) "FE"]
                           [else (periscope-view-frame p)])
                     (if p (periscope-view-wake p) "")))))
      #:exists 'error))

  ; draw-captured-periscope-frame! : captured-periscope-frame? -> void?
  ;   Replay the exact same pre-masked Skia atlas rectangles and recorded shoreline/sun variants,
  ;   onto the 320x200 CPU surface.
  (define (draw-captured-periscope-frame! frame)
    ;; Replay the exact same pre-masked Skia atlas rectangles and recorded
    ;; shoreline/sun variants, onto the 320x200 CPU surface. There is NO
    ;; GPU readback, video timing dependency, or re-simulation of the scripts.
    ;; Hide the fighter and projectiles to expose all eight water positions.
    (define canvas (surface-canvas periscope-export-surface))
    (canvas-clear! canvas "#111822")
    (draw-image-rect canvas (art-set-background cpu-art)
                     0 0 scene-width scene-height #:sampling 'nearest)
    (draw-water-effects canvas cpu-art frame)
    (draw-periscope-views canvas (art-set-effects cpu-art)
                          (captured-periscope-frame-views frame))
    (draw-periscope-location-numbers
     canvas (art-set-font cpu-art)
     (captured-periscope-frame-views frame)))

  ; finish-periscope-export! : [(or/c #f exn:fail?)] -> void?
  ;   Releases export resources and reports completion or failure, resuming interactive play or
  ;   exiting an automatic capture run.
  (define (finish-periscope-export! [failure #f])
    (define destination periscope-export-directory)
    (stop-periscope-export!)
    (set! periscope-showcase-state #f)
    (set! periscope-recording #f)
    (when periscope-button (send periscope-button enable #t))
    (when ambient-button (send ambient-button enable #t))
    (when bird-button (send bird-button enable #t))
    (when pacman-button (send pacman-button enable #t))
    (unless auto-periscope-capture?
      (reset-clock!)
      (when (and ticker (not closed?)) (send ticker start 16)))
    (if failure
        (begin
          (set-periscope-capture-status! "Capture export FAILED; see terminal")
          (eprintf "IK+ periscope capture incomplete in ~a: ~a\n"
                   destination (exn-message failure)))
        (begin
          (set-periscope-capture-status! "Saved 512 PNGs, frames.csv and view.html")
          (eprintf "IK+ periscope capture ready: ~a\n" destination)))
    (if auto-periscope-capture?
        (begin
          (close-window!)
          (exit (if failure 1 0)))
        (request-frame!)))

  ; export-periscope-batch! : -> void?
  ;   Draws and saves a bounded batch of recorded PNG frames, updates progress and finishes when the
  ;   target is reached.
  (define (export-periscope-batch!)
    (with-handlers ([exn:fail? (lambda (error)
                                 (finish-periscope-export! error))])
      (for ([_ (in-range periscope-export-batch)]
            #:break (= periscope-export-index periscope-capture-length))
        (define frame
          (vector-ref periscope-recording periscope-export-index))
        (define file
          (build-path periscope-export-directory
                      (format "frame-~a.png"
                              (~r (add1 periscope-export-index)
                                  #:min-width 4 #:pad-string "0"))))
        (draw-captured-periscope-frame! frame)
        (unless (send (surface->bitmap periscope-export-surface)
                      save-file file 'png)
          (error 'periscope-capture "could not write ~a" file))
        (set! periscope-export-index (add1 periscope-export-index)))
      (when (or (= periscope-export-index periscope-capture-length)
                (zero? (modulo periscope-export-index 16)))
        (set-periscope-capture-status!
         (format "Exporting PNGs: ~a / ~a"
                 periscope-export-index periscope-capture-length)))
      (when (= periscope-export-index periscope-capture-length)
        (finish-periscope-export!))))

  ; begin-periscope-export! : -> void?
  ;   Freeze the 50 Hz timer during deferred PNG encoding, then restore it.
  (define (begin-periscope-export!)
    ;; Freeze the 50 Hz timer during deferred PNG encoding, then restore it.
    ;; GUI export works in four-frame batches to keep the window responsive.
    (when ticker (send ticker stop))
    (with-handlers ([exn:fail? (lambda (error)
                                 (finish-periscope-export! error))])
      (make-directory periscope-export-directory)
      (write-periscope-csv! periscope-export-directory)
      (copy-file periscope-viewer-path
                 (build-path periscope-export-directory "view.html"))
      (set! periscope-export-surface
            (make-surface scene-width scene-height))
      (set-periscope-capture-status! "Exporting PNGs: 0 / 512")
      (set! periscope-export-timer
            (new timer% [notify-callback export-periscope-batch!]))
      (send periscope-export-timer start 10)))

  ; preview-periscope! : -> void?
  ;   Starts a 512-frame recording of all eight periscope scripts during ball practice, disabling
  ;   competing capture controls.
  (define (preview-periscope!)
    (unless (or (not (practice-bonus?)) periscope-recording periscope-export-timer
                ambient-recording ambient-export-timer)
      (effects-reset! effects)
      (with-handlers ([exn:fail?
                       (lambda (error)
                         (set-periscope-capture-status!
                          "Could not start capture; see terminal")
                         (eprintf "IK+ periscope capture: ~a\n"
                                  (exn-message error))
                         (when auto-periscope-capture?
                           (close-window!)
                           (exit 1)))])
        (set! periscope-export-directory (next-periscope-output-directory))
        (set! periscope-recording (make-vector periscope-capture-length #f))
        (set! periscope-recorded-count 0)
        (set! periscope-export-index 0)
        (set! periscope-showcase-state (make-periscope-showcase))
        (set! scenery? #t)
        (set-background-animations! #t)
        (when paused? (toggle-pause!))
        (when periscope-button (send periscope-button enable #f))
        (when ambient-button (send ambient-button enable #f))
        (when bird-button (send bird-button enable #f))
        (when pacman-button (send pacman-button enable #f))
        (set-periscope-capture-status! "Recording: 0 / 512 (50 Hz)")
        (eprintf "IK+ periscope capture started: 512 ticks (10.24 s) -> ~a\n"
                 periscope-export-directory)
        (request-frame!))))

  ; periscope-showcase-state-ref : -> (or/c #f periscope-showcase?)
  ;   Returns the independent periscope scripts shown together in capture mode.
  (define (periscope-showcase-state-ref) periscope-showcase-state)

  ; periscope-showcase-state-set! : (or/c #f periscope-showcase?) -> void?
  ;   Replaces the independent periscope scripts shown together in capture mode.
  (define (periscope-showcase-state-set! value) (set! periscope-showcase-state value))

  ; periscope-recording-ref : -> (or/c #f (vectorof (or/c #f captured-periscope-frame?)))
  ;   Returns the recorded periscope frames awaiting playback or PNG export.
  (define (periscope-recording-ref) periscope-recording)

  ; periscope-recording-set! : (or/c #f (vectorof (or/c #f captured-periscope-frame?))) -> void?
  ;   Replaces the recorded periscope frames awaiting playback or PNG export.
  (define (periscope-recording-set! value) (set! periscope-recording value))

  ; periscope-recorded-count-ref : -> exact-nonnegative-integer?
  ;   Returns the number of periscope frames recorded so far.
  (define (periscope-recorded-count-ref) periscope-recorded-count)

  ; periscope-recorded-count-set! : exact-nonnegative-integer? -> void?
  ;   Replaces the number of periscope frames recorded so far.
  (define (periscope-recorded-count-set! value) (set! periscope-recorded-count value))

  ; periscope-export-timer-ref : -> (or/c #f (is-a?/c timer%))
  ;   Returns the GUI timer that exports recorded periscope frames incrementally.
  (define (periscope-export-timer-ref) periscope-export-timer)

  ; periscope-export-timer-set! : (or/c #f (is-a?/c timer%)) -> void?
  ;   Replaces the GUI timer that exports recorded periscope frames incrementally.
  (define (periscope-export-timer-set! value) (set! periscope-export-timer value))

  ; periscope-capture-status-ref : -> string?
  ;   Returns the progress text for recording and exporting periscope frames.
  (define (periscope-capture-status-ref) periscope-capture-status)

  ; periscope-capture-status-set! : string? -> void?
  ;   Replaces the progress text for recording and exporting periscope frames.
  (define (periscope-capture-status-set! value) (set! periscope-capture-status value)))
