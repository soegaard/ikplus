#lang racket

;;; Diagnostics / Captures / Periscope
;; Records and exports the 512-tick periscope showcase with cancellation and cleanup.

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
;   Owns periscope state and callbacks for one application instance.
(define-unit periscope@
  (import configuration^ ambient^ audio^ clock^ diagnostics^ lifecycle^ pause^ presenter^
          scenery^ scenery-render^ scenes^ service^ window^)
  (export periscope^)

  ; ambient-button : syntax
  ;   Reads and writes ambient button through its owning component; introduces no copied state.
  (define-state-link ambient-button ambient-button-ref ambient-button-set!)

  ; ambient-export-timer : syntax
  ;   Reads and writes ambient export timer through its owning component; introduces no copied
  ;   state.
  (define-state-link ambient-export-timer ambient-export-timer-ref ambient-export-timer-set!)

  ; ambient-recording : syntax
  ;   Reads and writes ambient recording through its owning component; introduces no copied state.
  (define-state-link ambient-recording ambient-recording-ref ambient-recording-set!)

  ; bird-button : syntax
  ;   Reads and writes bird button through its owning component; introduces no copied state.
  (define-state-link bird-button bird-button-ref bird-button-set!)

  ; closed? : syntax
  ;   Reads and writes closed through its owning component; introduces no copied state.
  (define-state-link closed? closed?-ref closed?-set!)

  ; cpu-art : syntax
  ;   Reads and writes cpu art through its owning component; introduces no copied state.
  (define-state-link cpu-art cpu-art-ref cpu-art-set!)

  ; effects : syntax
  ;   Reads and writes effects through its owning component; introduces no copied state.
  (define-state-link effects effects-ref effects-set!)

  ; pacman-button : syntax
  ;   Reads and writes pacman button through its owning component; introduces no copied state.
  (define-state-link pacman-button pacman-button-ref pacman-button-set!)

  ; paused? : syntax
  ;   Reads and writes paused through its owning component; introduces no copied state.
  (define-state-link paused? paused?-ref paused?-set!)

  ; periscope-button : syntax
  ;   Reads and writes periscope button through its owning component; introduces no copied state.
  (define-state-link periscope-button periscope-button-ref periscope-button-set!)

  ; scenery? : syntax
  ;   Reads and writes scenery through its owning component; introduces no copied state.
  (define-state-link scenery? scenery?-ref scenery?-set!)

  ; ticker : syntax
  ;   Reads and writes ticker through its owning component; introduces no copied state.
  (define-state-link ticker ticker-ref ticker-set!)

  ; window : syntax
  ;   Reads and writes window through its owning component; introduces no copied state.
  (define-state-link window window-ref window-set!)

  ; periscope-showcase-state : any/c
  ;   Initializes periscope showcase state before this component begins servicing events.
  (define periscope-showcase-state #f)

  ; periscope-recording : any/c
  ;   Initializes periscope recording before this component begins servicing events.
  (define periscope-recording #f)

  ; periscope-recorded-count : any/c
  ;   Defines periscope recorded count in the representation used by this module.
  (define periscope-recorded-count 0)

  ; periscope-export-directory : any/c
  ;   Initializes periscope export directory before this component begins servicing events.
  (define periscope-export-directory #f)

  ; periscope-export-index : any/c
  ;   Defines periscope export index in the representation used by this module.
  (define periscope-export-index 0)

  ; periscope-export-surface : any/c
  ;   Initializes periscope export surface before this component begins servicing events.
  (define periscope-export-surface #f)

  ; periscope-export-timer : any/c
  ;   Initializes periscope export timer before this component begins servicing events.
  (define periscope-export-timer #f)

  ; periscope-capture-status : any/c
  ;   Holds periscope capture status for the operations in this module.
  (define periscope-capture-status "Periscope capture: idle")

  ; set-periscope-capture-status! : any/c -> any/c
  ;   Updates periscope capture status in the supplied mutable state.
  (define (set-periscope-capture-status! message)
    (set! periscope-capture-status message)
    (refresh-labels!))

  ; stop-periscope-export! : -> void?
  ;   Applies stop periscope export to the component-owned state.
  (define (stop-periscope-export!)
    (when periscope-export-timer
      (send periscope-export-timer stop)
      (set! periscope-export-timer #f))
    (when periscope-export-surface
      (skia-close! periscope-export-surface)
      (set! periscope-export-surface #f)))

  ; cancel-periscope-capture! : -> void?
  ;   Cancels periscope capture in the component-owned state.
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

  ; next-periscope-output-directory : -> any/c
  ;   Returns next periscope output directory for the supplied state or lookup arguments.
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

  ; write-periscope-csv! : any/c -> any/c
  ;   Writes periscope csv in the supplied mutable state.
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

  ; draw-captured-periscope-frame! : any/c -> any/c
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

  ; finish-periscope-export! : [any/c] -> any/c
  ;   Completes periscope export in the supplied mutable state.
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
  ;   Applies export periscope batch to the component-owned state.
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

  ; begin-periscope-export! : -> any/c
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
  ;   Applies preview periscope to the component-owned state.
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

  ; periscope-showcase-state-ref : -> any/c
  ;   Reads the current periscope showcase state from this component.
  (define (periscope-showcase-state-ref) periscope-showcase-state)

  ; periscope-showcase-state-set! : any/c -> void?
  ;   Replaces this component’s periscope showcase state with the supplied value.
  (define (periscope-showcase-state-set! value) (set! periscope-showcase-state value))

  ; periscope-recording-ref : -> any/c
  ;   Reads the current periscope recording from this component.
  (define (periscope-recording-ref) periscope-recording)

  ; periscope-recording-set! : any/c -> void?
  ;   Replaces this component’s periscope recording with the supplied value.
  (define (periscope-recording-set! value) (set! periscope-recording value))

  ; periscope-recorded-count-ref : -> any/c
  ;   Reads the current periscope recorded count from this component.
  (define (periscope-recorded-count-ref) periscope-recorded-count)

  ; periscope-recorded-count-set! : any/c -> void?
  ;   Replaces this component’s periscope recorded count with the supplied value.
  (define (periscope-recorded-count-set! value) (set! periscope-recorded-count value))

  ; periscope-export-timer-ref : -> any/c
  ;   Reads the current periscope export timer from this component.
  (define (periscope-export-timer-ref) periscope-export-timer)

  ; periscope-export-timer-set! : any/c -> void?
  ;   Replaces this component’s periscope export timer with the supplied value.
  (define (periscope-export-timer-set! value) (set! periscope-export-timer value))

  ; periscope-capture-status-ref : -> any/c
  ;   Reads the current periscope capture status from this component.
  (define (periscope-capture-status-ref) periscope-capture-status)

  ; periscope-capture-status-set! : any/c -> void?
  ;   Replaces this component’s periscope capture status with the supplied value.
  (define (periscope-capture-status-set! value) (set! periscope-capture-status value)))
