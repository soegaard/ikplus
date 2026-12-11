#lang racket

;;; Captures / Creature and Leaf-Eater Export

;; Records four-panel showcases for fish/spiders/crawlers, bird variants, Pac-Man paths or leaf-eating
;; crawlers and controls. make-ambient-capture returns operations over a private panel order,
;; independent models, snapshots and export state.
;;
;; captured-ambient-frame values freeze each panel's views, water phases and optional surviving leaf
;; pieces. Leaf panels retain separate backgrounds so one crawler's erasure cannot affect another's
;; comparison. Export paints the same masked atlases as live rendering onto a reusable four-panel CPU
;; surface, writing coordinate/pose/thread CSV data, viewer files and numbered PNGs in an unused
;; directory.
;;
;; preview-ambient! chooses and starts the showcase. begin-ambient-export! stops normal simulation and
;; encodes a bounded batch per GUI callback. cancel-ambient-capture! or finalization releases the
;; timer/surface and restores interactive service, or exits an automatic run. Progress and recording
;; accessors connect to service and diagnostics through callbacks.

(require racket/class
         racket/file
         racket/format
         racket/gui/base
         racket/list
         (except-in skia make-font)
         skia/bitmap
         "../../audio/effects-engine.rkt"
         "../../scenery/background.rkt"
         "../../scenery/ambient.rkt")
(require "../../graphics/font.rkt"
         "../../graphics/assets.rkt"
         "../../graphics/geometry.rkt"
         "config.rkt")

(provide make-ambient-capture
         (struct-out ambient-capture))

(struct ambient-capture
        (ambient-capture-status-ref ambient-capture-status-set!
                                    ambient-capture-target-ref
                                    ambient-export-timer-ref
                                    ambient-panel-order-ref
                                    ambient-recorded-count-ref
                                    ambient-recorded-count-set!
                                    ambient-recording-ref
                                    ambient-showcase-state-ref
                                    ambient-showcase-state-set!
                                    begin-ambient-export!
                                    cancel-ambient-capture!
                                    leaf-panel-backgrounds-ref
                                    preview-ambient!)
  #:transparent)
;; ambient-capture-status-ref : (-> string?)
;;   Returns the progress text for recording and exporting ambient frames.
;; ambient-capture-status-set! : (-> string? void?)
;;   Replaces the progress text for recording and exporting ambient frames.
;; ambient-capture-target-ref : (-> exact-positive-integer?)
;;   Returns the number of frames requested for the current ambient capture.
;; ambient-export-timer-ref : (-> (or/c #f (is-a?/c timer%)))
;;   Returns the GUI timer that exports recorded ambient frames incrementally.
;; ambient-panel-order-ref : (-> (listof symbol?))
;;   Returns the ordered panel names included in the ambient capture.
;; ambient-recorded-count-ref : (-> exact-nonnegative-integer?)
;;   Returns the number of ambient frames recorded so far.
;; ambient-recorded-count-set! : (-> exact-nonnegative-integer? void?)
;;   Replaces the number of ambient frames recorded so far.
;; ambient-recording-ref : (-> (or/c #f (vectorof (or/c #f captured-ambient-frame?))))
;;   Returns the recorded ambient frames awaiting playback or PNG export.
;; ambient-showcase-state-ref : (-> (or/c #f ambient-showcase?))
;;   Returns the independent creature animations used by ambient capture panels.
;; ambient-showcase-state-set! : (-> (or/c #f ambient-showcase?) void?)
;;   Replaces the independent creature animations used by ambient capture panels.
;; begin-ambient-export! : (-> void?)
;;   Stops simulation, writes capture metadata and viewer files, then starts incremental PNG export on
;;   a reusable four-panel surface.
;; cancel-ambient-capture! : (-> void?)
;;   Cancels recording/export, clears retained frames, reenables capture controls and resumes the game
;;   timer if export had stopped it.
;; leaf-panel-backgrounds-ref : (-> (or/c #f (vectorof background-world?)))
;;   Returns the precomposited backgrounds used by the leaf-eater capture panels.
;; preview-ambient! : (->* () (boolean? boolean? boolean?) void?)
;;   Starts the selected creature, bird, Pac-Man or leaf-eater recording with independent panel models
;;   and disabled competing capture controls.

; make-ambient-capture : #:auto-ambient-capture? boolean? #:ambient-button-ref (-> (or/c #f (is-a?/c
;     button%))) #:bird-button-ref (-> (or/c #f (is-a?/c button%))) #:close-window! (-> void?)
;     #:closed?-ref (-> boolean?) #:cpu-art-ref (-> (or/c #f art-set?))
;     #:draw-ambient-location-numbers (-> canvas? image? (listof ambient-view?) void?)
;     #:draw-ambient-views (-> canvas? art-set? (listof ambient-view?) void?) #:draw-leaf-parts (->
;     canvas? image? (listof (list/c exact-integer? exact-integer? exact-nonnegative-integer?
;     exact-nonnegative-integer? exact-positive-integer? exact-positive-integer?)) void?)
;     #:draw-water-effects (->* (canvas? art-set?) ((or/c #f captured-periscope-frame?
;     captured-ambient-frame?) #:shore? boolean? #:reflection? boolean?) void?) #:effects-ref (->
;     effects-engine?) #:leaf-button-ref (-> (or/c #f (is-a?/c button%))) #:pacman-button-ref (->
;     (or/c #f (is-a?/c button%))) #:paused?-ref (-> boolean?) #:periscope-button-ref (-> (or/c #f
;     (is-a?/c button%))) #:periscope-export-timer-ref (-> (or/c #f (is-a?/c timer%)))
;     #:periscope-recording-ref (-> (or/c #f (vectorof (or/c #f captured-periscope-frame?))))
;     #:practice-bonus? (-> boolean?) #:refresh-labels! (-> void?) #:request-frame! (-> void?)
;     #:reset-clock! (-> void?) #:scenery?-set! (-> boolean? void?) #:set-background-animations! (->
;     boolean? void?) #:ticker-ref (-> (or/c #f (is-a?/c timer%))) #:toggle-pause! (-> void?) ->
;     ambient-capture?
;   Creates a creature recorder; preview/export operations acquire capture resources on demand.
(define (make-ambient-capture #:auto-ambient-capture? auto-ambient-capture?
                              #:ambient-button-ref ambient-button-ref
                              #:bird-button-ref bird-button-ref
                              #:close-window! close-window!
                              #:closed?-ref closed?-ref
                              #:cpu-art-ref cpu-art-ref
                              #:draw-ambient-location-numbers draw-ambient-location-numbers
                              #:draw-ambient-views draw-ambient-views
                              #:draw-leaf-parts draw-leaf-parts
                              #:draw-water-effects draw-water-effects
                              #:effects-ref effects-ref
                              #:leaf-button-ref leaf-button-ref
                              #:pacman-button-ref pacman-button-ref
                              #:paused?-ref paused?-ref
                              #:periscope-button-ref periscope-button-ref
                              #:periscope-export-timer-ref periscope-export-timer-ref
                              #:periscope-recording-ref periscope-recording-ref
                              #:practice-bonus? practice-bonus?
                              #:refresh-labels! refresh-labels!
                              #:request-frame! request-frame!
                              #:reset-clock! reset-clock!
                              #:scenery?-set! scenery?-set!
                              #:set-background-animations! set-background-animations!
                              #:ticker-ref ticker-ref
                              #:toggle-pause! toggle-pause!)

  ; ambient-showcase-state : (or/c #f ambient-showcase?)
  ;   The independent creature animations used by ambient capture panels.
  (define ambient-showcase-state #f)

  ; ambient-recording : (or/c #f (vectorof (or/c #f captured-ambient-frame?)))
  ;   The recorded ambient frames awaiting playback or PNG export.
  (define ambient-recording #f)

  ; ambient-capture-target : exact-positive-integer?
  ;   The number of frames requested for the current ambient capture.
  (define ambient-capture-target ambient-capture-length)

  ; ambient-recorded-count : exact-nonnegative-integer?
  ;   The number of ambient frames recorded so far.
  (define ambient-recorded-count 0)

  ; ambient-export-directory : (or/c #f path?)
  ;   Destination directory reserved for the current ambient recording and its exported files.
  (define ambient-export-directory #f)

  ; ambient-export-index : exact-nonnegative-integer?
  ;   Zero-based index of the next recorded ambient frame to export as PNG.
  (define ambient-export-index 0)

  ; ambient-export-surface : (or/c #f surface?)
  ;   Reusable raster surface on which recorded ambient frames are composed for PNG export.
  (define ambient-export-surface #f)

  ; ambient-export-timer : (or/c #f (is-a?/c timer%))
  ;   The GUI timer that exports recorded ambient frames incrementally.
  (define ambient-export-timer #f)

  ; ambient-capture-status : string?
  ;   The progress text for recording and exporting ambient frames.
  (define ambient-capture-status "Ambient capture: idle")

  ; ambient-panel-order : (listof symbol?)
  ;   The ordered panel names included in the ambient capture.
  (define ambient-panel-order standard-ambient-panels)

  ; leaf-panel-backgrounds : (or/c #f (vectorof background-world?))
  ;   The precomposited backgrounds used by the leaf-eater capture panels.
  (define leaf-panel-backgrounds #f)

  ; set-ambient-capture-status! : string? -> void?
  ;   Changes capture progress text and refreshes the diagnostics labels.
  (define (set-ambient-capture-status! message)
    (set! ambient-capture-status message)
    (refresh-labels!))

  ; stop-ambient-export! : -> void?
  ;   Stops the incremental export timer and releases its raster surface.
  (define (stop-ambient-export!)
    (when ambient-export-timer
      (send ambient-export-timer stop)
      (set! ambient-export-timer #f))
    (when ambient-export-surface
      (skia-close! ambient-export-surface)
      (set! ambient-export-surface #f)))

  ; cancel-ambient-capture! : -> void?
  ;   Cancels recording/export, clears retained frames, reenables capture controls and resumes the
  ;   game timer if export had stopped it.
  (define (cancel-ambient-capture!)
    (define busy? (or ambient-recording ambient-export-timer))
    (define exporting? (or ambient-export-timer ambient-export-surface))
    (stop-ambient-export!)
    (set! ambient-showcase-state #f)
    (set! ambient-recording #f)
    (set! ambient-recorded-count 0)
    (set! ambient-export-index 0)
    (when (ambient-button-ref)
      (send (ambient-button-ref) enable #t))
    (when (bird-button-ref)
      (send (bird-button-ref) enable #t))
    (when (pacman-button-ref)
      (send (pacman-button-ref) enable #t))
    (when (leaf-button-ref)
      (send (leaf-button-ref) enable #t))
    (when (periscope-button-ref)
      (send (periscope-button-ref) enable #t))
    (set! leaf-panel-backgrounds #f)
    (when exporting?
      (reset-clock!)
      (when (and (ticker-ref) (not (closed?-ref)))
        (send (ticker-ref) start 16)))
    (when busy?
      ;; A canceled export never overwrites or deletes its partial files.
      (set-ambient-capture-status! "Ambient capture: canceled")))

  ; next-ambient-output-directory : -> path?
  ;   Finds an unused numbered directory under the selected ambient capture root without overwriting
  ;   an earlier recording.
  (define (next-ambient-output-directory)
    (define birds? (eq? (car ambient-panel-order) 'bird-0))
    (define pacman? (eq? (car ambient-panel-order) 'pacman-0))
    (define leaf? (eq? (car ambient-panel-order) 'leaf-0))
    (define root
      (cond
        [birds? bird-capture-root]
        [pacman? pacman-capture-root]
        [leaf? leaf-capture-root]
        [else ambient-capture-root]))
    (make-directory* root)
    (let loop ([serial 1])
      (define directory
        (build-path root
                    (format "~a-~a"
                            (cond
                              [birds? "birds"]
                              [pacman? "pacman"]
                              [leaf? "leaf-eater"]
                              [else "ambient"])
                            (~r serial #:min-width 3 #:pad-string "0"))))
      (if (or (directory-exists? directory) (file-exists? directory))
          (loop (add1 serial))
          directory)))

  ; write-ambient-csv! : path-string? -> void?
  ;   Writes per-frame creature positions, atlas poses and spider-thread coordinates for each capture
  ;   panel.
  (define (write-ambient-csv! directory)
    (call-with-output-file
     (build-path directory "frames.csv")
     (lambda (out)
       (displayln
        "frame,tick,panel,location,kind,direction,draw_x,draw_y,pose,cycle,thr\
ead_x,thread_start_y,thread_end_y_exclusive"
        out)
       (for ([tick (in-range ambient-capture-target)])
         (define frame (vector-ref ambient-recording tick))
         (for ([panel (in-list ambient-panel-order)]
               [views (in-list (captured-ambient-frame-panels frame))])
           (define locations
             (cond
               [(memq panel '(fish-left fish-right)) 16]
               [(memq panel pacman-ambient-panels) 4]
               [(memq panel leaf-ambient-panels) 1]
               [else 8]))
           (define poses
             (for/hash ([view (in-list views)])
               (values (ambient-view-location view) view)))
           (for ([location (in-list (if (memq panel leaf-ambient-panels)
                                        (list (list-ref leaf-ambient-sites
                                                        (index-of leaf-ambient-panels panel)))
                                        (range locations)))])
             (define view (hash-ref poses location #f))
             (define silk (and view (ambient-spider-thread view)))
             (fprintf out
                      "~a,~a,~a,~a,~a,~a,~a,~a,~a,~a,~a,~a,~a\n"
                      (add1 tick)
                      (add1 tick)
                      panel
                      location
                      (if view
                          (ambient-view-kind view)
                          "END")
                      (if view
                          (ambient-view-direction view)
                          "")
                      (if view
                          (ambient-view-x view)
                          "")
                      (if view
                          (ambient-view-y view)
                          "")
                      (if view
                          (ambient-view-frame view)
                          "END")
                      (if view
                          (ambient-view-cycle view)
                          "")
                      (if silk
                          (first silk)
                          "")
                      (if silk
                          (second silk)
                          "")
                      (if silk
                          (third silk)
                          ""))))))
     #:exists 'error))

  ; draw-captured-ambient-frame! : captured-ambient-frame? -> void?
  ;   Four independent 320x200 panels for fish/spiders/crawlers, bird silhouettes, or the four
  ;   retail Pac-Man travel phases.
  (define (draw-captured-ambient-frame! frame)
    ;; Four independent 320x200 panels for fish/spiders/crawlers, bird
    ;; silhouettes, or the four retail Pac-Man travel phases.
    (define canvas (surface-canvas ambient-export-surface))
    (canvas-clear! canvas "#111822")
    (for ([panel (in-list ambient-panel-order)]
          [views (in-list (captured-ambient-frame-panels frame))]
          [i (in-naturals)])
      (with-canvas-state
       canvas
       (canvas-translate! canvas (* scene-width (remainder i 2)) (* scene-height (quotient i 2)))
       (canvas-clip-rect! canvas 0 0 scene-width scene-height)
       (draw-image-rect! canvas
                         (art-set-background (cpu-art-ref))
                         0
                         0
                         scene-width
                         scene-height
                         #:sampling 'nearest)
       (draw-water-effects canvas (cpu-art-ref) frame)
       (when (captured-ambient-frame-leaf-parts frame)
         (draw-leaf-parts canvas
                          (art-set-effects (cpu-art-ref))
                          (list-ref (captured-ambient-frame-leaf-parts frame) i)))
       (draw-ambient-views canvas (cpu-art-ref) views)
       (draw-ambient-location-numbers canvas (art-set-font (cpu-art-ref)) views)
       (draw-retail-text canvas
                         (art-set-font (cpu-art-ref))
                         (case panel
                           [(fish-left) "FISH LEFT"]
                           [(fish-right) "FISH RIGHT"]
                           [(spider) "SPIDERS"]
                           [(crawler) "CRAWLERS"]
                           [(bird-0) "BIRD VARIANT 0"]
                           [(bird-1) "BIRD VARIANT 1"]
                           [(bird-2) "BIRD VARIANT 2"]
                           [(bird-3) "BIRD VARIANT 3"]
                           [(pacman-0) "PAC PATH 0"]
                           [(pacman-1) "PAC PATH 1"]
                           [(pacman-2) "PAC PATH 2"]
                           [(pacman-3) "PAC PATH 3"]
                           [(leaf-0) "LEAF EATER SITE 3"]
                           [(leaf-1) "LEAF EATER SITE 6"]
                           [(leaf-2) "CONTROL SITE 4"]
                           [(leaf-3) "CONTROL SITE 7"])
                         4
                         2))))

  ; finish-ambient-export! : [(or/c #f exn:fail?)] -> void?
  ;   Releases export resources and reports completion or failure, resuming interactive play or
  ;   exiting an automatic capture run.
  (define (finish-ambient-export! [failure #f])
    (define destination ambient-export-directory)
    (stop-ambient-export!)
    (set! ambient-showcase-state #f)
    (set! ambient-recording #f)
    (when (ambient-button-ref)
      (send (ambient-button-ref) enable #t))
    (when (bird-button-ref)
      (send (bird-button-ref) enable #t))
    (when (pacman-button-ref)
      (send (pacman-button-ref) enable #t))
    (when (leaf-button-ref)
      (send (leaf-button-ref) enable #t))
    (when (periscope-button-ref)
      (send (periscope-button-ref) enable #t))
    (set! leaf-panel-backgrounds #f)
    (unless auto-ambient-capture?
      (reset-clock!)
      (when (and (ticker-ref) (not (closed?-ref)))
        (send (ticker-ref) start 16)))
    (if failure
        (begin
          (set-ambient-capture-status! "Ambient export FAILED; see terminal")
          (eprintf "IK+ ambient capture incomplete in ~a: ~a\n" destination (exn-message failure)))
        (begin
          (set-ambient-capture-status! (format "Saved ~a four-panel PNGs, frames.csv and view.html"
                                               ambient-capture-target))
          (eprintf "IK+ ambient capture ready: ~a\n" destination)))
    (if auto-ambient-capture?
        (begin
          (close-window!)
          (exit (if failure 1 0)))
        (request-frame!)))

  ; export-ambient-batch! : -> void?
  ;   Draws and saves a bounded batch of recorded PNG frames, updates progress and finishes when the
  ;   target is reached.
  (define (export-ambient-batch!)
    (with-handlers ([exn:fail? (lambda (error) (finish-ambient-export! error))])
      (for ([_ (in-range ambient-export-batch)]
            #:break (= ambient-export-index ambient-capture-target))
        (define frame (vector-ref ambient-recording ambient-export-index))
        (define file
          (build-path ambient-export-directory
                      (format "frame-~a.png"
                              (~r (add1 ambient-export-index) #:min-width 4 #:pad-string "0"))))
        (draw-captured-ambient-frame! frame)
        (unless (send (surface->bitmap ambient-export-surface) save-file file 'png)
          (error 'ambient-capture "could not write ~a" file))
        (set! ambient-export-index (add1 ambient-export-index)))
      (when (or (= ambient-export-index ambient-capture-target)
                (zero? (modulo ambient-export-index 16)))
        (set-ambient-capture-status!
         (format "Exporting PNGs: ~a / ~a" ambient-export-index ambient-capture-target)))
      (when (= ambient-export-index ambient-capture-target)
        (finish-ambient-export!))))

  ; begin-ambient-export! : -> void?
  ;   Stops simulation, writes capture metadata and viewer files, then starts incremental PNG export
  ;   on a reusable four-panel surface.
  (define (begin-ambient-export!)
    (when (ticker-ref)
      (send (ticker-ref) stop))
    (with-handlers ([exn:fail? (lambda (error) (finish-ambient-export! error))])
      (make-directory ambient-export-directory)
      (write-ambient-csv! ambient-export-directory)
      (copy-file (case (car ambient-panel-order)
                   [(bird-0) bird-viewer-path]
                   [(pacman-0) pacman-viewer-path]
                   [(leaf-0) leaf-viewer-path]
                   [else ambient-viewer-path])
                 (build-path ambient-export-directory "view.html"))
      (set! ambient-export-surface (make-surface (* 2 scene-width) (* 2 scene-height)))
      (set-ambient-capture-status! (format "Exporting PNGs: 0 / ~a" ambient-capture-target))
      (set! ambient-export-timer (new timer% [notify-callback export-ambient-batch!]))
      (send ambient-export-timer start 10)))

  ; preview-ambient! : [boolean?] [boolean?] [boolean?] -> void?
  ;   Starts the selected creature, bird, Pac-Man or leaf-eater recording with independent panel
  ;   models and disabled competing capture controls.
  (define (preview-ambient! [birds? #f] [pacman? #f] [leaf? #f])
    (unless (or (not (practice-bonus?))
                ambient-recording
                ambient-export-timer
                (periscope-recording-ref)
                (periscope-export-timer-ref))
      (effects-reset! (effects-ref))
      (with-handlers ([exn:fail?
                       (lambda (error)
                         (set-ambient-capture-status! "Could not start ambient capture; see terminal")
                         (eprintf "IK+ ambient capture: ~a\n" (exn-message error))
                         (when auto-ambient-capture?
                           (close-window!)
                           (exit 1)))])
        (set! ambient-panel-order
              (cond
                [birds? bird-ambient-panels]
                [pacman? pacman-ambient-panels]
                [leaf? leaf-ambient-panels]
                [else standard-ambient-panels]))
        (set! ambient-capture-target
              (cond
                [pacman? pacman-capture-length]
                [leaf? leaf-capture-length]
                [else ambient-capture-length]))
        (set! ambient-export-directory (next-ambient-output-directory))
        (set! ambient-recording (make-vector ambient-capture-target #f))
        (set! ambient-recorded-count 0)
        (set! ambient-export-index 0)
        (set! ambient-showcase-state
              (cond
                [birds? (make-bird-showcase)]
                [pacman? (make-pacman-showcase)]
                [leaf? (make-leaf-crawler-showcase)]
                [else (make-ambient-showcase)]))
        (set! leaf-panel-backgrounds
              (and leaf?
                   (for/vector ([i (in-range 4)])
                     (define bg (make-background-world #:seed (+ #x1988 i)))
                     (background-force-leaf-pile! bg)
                     bg)))
        (scenery?-set! #t)
        (set-background-animations! #t)
        (when (paused?-ref)
          (toggle-pause!))
        (when (ambient-button-ref)
          (send (ambient-button-ref) enable #f))
        (when (bird-button-ref)
          (send (bird-button-ref) enable #f))
        (when (pacman-button-ref)
          (send (pacman-button-ref) enable #f))
        (when (leaf-button-ref)
          (send (leaf-button-ref) enable #f))
        (when (periscope-button-ref)
          (send (periscope-button-ref) enable #f))
        (set-ambient-capture-status! (format "Recording: 0 / ~a (50 Hz)" ambient-capture-target))
        (eprintf "IK+ ~a capture: ~a ticks (~a s) -> ~a\n"
                 (cond
                   [birds? "bird (all sites/variants)"]
                   [pacman? "Pac-Man (all four travel phases)"]
                   [leaf? "leaf-eating crawler (sites 3/6; controls 4/7)"]
                   [else "fish/spider/crawler"])
                 ambient-capture-target
                 (/ ambient-capture-target 50.0)
                 ambient-export-directory)
        (request-frame!))))

  ; ambient-showcase-state-ref : -> (or/c #f ambient-showcase?)
  ;   Returns the independent creature animations used by ambient capture panels.
  (define (ambient-showcase-state-ref)
    ambient-showcase-state)

  ; ambient-showcase-state-set! : (or/c #f ambient-showcase?) -> void?
  ;   Replaces the independent creature animations used by ambient capture panels.
  (define (ambient-showcase-state-set! value)
    (set! ambient-showcase-state value))

  ; ambient-recording-ref : -> (or/c #f (vectorof (or/c #f captured-ambient-frame?)))
  ;   Returns the recorded ambient frames awaiting playback or PNG export.
  (define (ambient-recording-ref)
    ambient-recording)

  ; ambient-capture-target-ref : -> exact-positive-integer?
  ;   Returns the number of frames requested for the current ambient capture.
  (define (ambient-capture-target-ref)
    ambient-capture-target)

  ; ambient-recorded-count-ref : -> exact-nonnegative-integer?
  ;   Returns the number of ambient frames recorded so far.
  (define (ambient-recorded-count-ref)
    ambient-recorded-count)

  ; ambient-recorded-count-set! : exact-nonnegative-integer? -> void?
  ;   Replaces the number of ambient frames recorded so far.
  (define (ambient-recorded-count-set! value)
    (set! ambient-recorded-count value))

  ; ambient-export-timer-ref : -> (or/c #f (is-a?/c timer%))
  ;   Returns the GUI timer that exports recorded ambient frames incrementally.
  (define (ambient-export-timer-ref)
    ambient-export-timer)

  ; ambient-capture-status-ref : -> string?
  ;   Returns the progress text for recording and exporting ambient frames.
  (define (ambient-capture-status-ref)
    ambient-capture-status)

  ; ambient-capture-status-set! : string? -> void?
  ;   Replaces the progress text for recording and exporting ambient frames.
  (define (ambient-capture-status-set! value)
    (set! ambient-capture-status value))

  ; ambient-panel-order-ref : -> (listof symbol?)
  ;   Returns the ordered panel names included in the ambient capture.
  (define (ambient-panel-order-ref)
    ambient-panel-order)

  ; leaf-panel-backgrounds-ref : -> (or/c #f (vectorof background-world?))
  ;   Returns the precomposited backgrounds used by the leaf-eater capture panels.
  (define (leaf-panel-backgrounds-ref)
    leaf-panel-backgrounds)

  (ambient-capture ambient-capture-status-ref
                   ambient-capture-status-set!
                   ambient-capture-target-ref
                   ambient-export-timer-ref
                   ambient-panel-order-ref
                   ambient-recorded-count-ref
                   ambient-recorded-count-set!
                   ambient-recording-ref
                   ambient-showcase-state-ref
                   ambient-showcase-state-set!
                   begin-ambient-export!
                   cancel-ambient-capture!
                   leaf-panel-backgrounds-ref
                   preview-ambient!))
