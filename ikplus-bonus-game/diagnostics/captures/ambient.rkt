#lang racket

;;; Diagnostics / Captures / Ambient
;; Records and exports ambient, bird, Pac-Man and leaf-eater showcase frames.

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
(require racket/unit
         "../../graphics/font.rkt"
         "../../graphics/assets.rkt"
         "../../graphics/geometry.rkt"
         "config.rkt"
         "../../app/interfaces.rkt"
         "../../app/state-link.rkt")

(provide ambient@)

; ambient@ : unit?
;   Owns ambient state and callbacks for one application instance.
(define-unit ambient@
  (import configuration^ audio^ clock^ diagnostics^ lifecycle^ pause^ periscope^ presenter^
          scenery^ scenery-render^ scenes^ service^ window^)
  (export ambient^)

  ; ambient-button : syntax
  ;   Reads and writes ambient button through its owning component; introduces no copied state.
  (define-state-link ambient-button ambient-button-ref ambient-button-set!)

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

  ; leaf-button : syntax
  ;   Reads and writes leaf button through its owning component; introduces no copied state.
  (define-state-link leaf-button leaf-button-ref leaf-button-set!)

  ; pacman-button : syntax
  ;   Reads and writes pacman button through its owning component; introduces no copied state.
  (define-state-link pacman-button pacman-button-ref pacman-button-set!)

  ; paused? : syntax
  ;   Reads and writes paused through its owning component; introduces no copied state.
  (define-state-link paused? paused?-ref paused?-set!)

  ; periscope-button : syntax
  ;   Reads and writes periscope button through its owning component; introduces no copied state.
  (define-state-link periscope-button periscope-button-ref periscope-button-set!)

  ; periscope-export-timer : syntax
  ;   Reads and writes periscope export timer through its owning component; introduces no copied
  ;   state.
  (define-state-link periscope-export-timer periscope-export-timer-ref periscope-export-timer-set!)

  ; periscope-recording : syntax
  ;   Reads and writes periscope recording through its owning component; introduces no copied state.
  (define-state-link periscope-recording periscope-recording-ref periscope-recording-set!)

  ; scenery? : syntax
  ;   Reads and writes scenery through its owning component; introduces no copied state.
  (define-state-link scenery? scenery?-ref scenery?-set!)

  ; ticker : syntax
  ;   Reads and writes ticker through its owning component; introduces no copied state.
  (define-state-link ticker ticker-ref ticker-set!)

  ; view : syntax
  ;   Reads and writes view through its owning component; introduces no copied state.
  (define-state-link view view-ref view-set!)

  ; ambient-showcase-state : any/c
  ;   Initializes ambient showcase state before this component begins servicing events.
  (define ambient-showcase-state #f)

  ; ambient-recording : any/c
  ;   Initializes ambient recording before this component begins servicing events.
  (define ambient-recording #f)

  ; ambient-capture-target : any/c
  ;   Holds ambient capture target for the operations in this module.
  (define ambient-capture-target ambient-capture-length)

  ; ambient-recorded-count : any/c
  ;   Defines ambient recorded count in the representation used by this module.
  (define ambient-recorded-count 0)

  ; ambient-export-directory : any/c
  ;   Initializes ambient export directory before this component begins servicing events.
  (define ambient-export-directory #f)

  ; ambient-export-index : any/c
  ;   Defines ambient export index in the representation used by this module.
  (define ambient-export-index 0)

  ; ambient-export-surface : any/c
  ;   Initializes ambient export surface before this component begins servicing events.
  (define ambient-export-surface #f)

  ; ambient-export-timer : any/c
  ;   Initializes ambient export timer before this component begins servicing events.
  (define ambient-export-timer #f)

  ; ambient-capture-status : any/c
  ;   Holds ambient capture status for the operations in this module.
  (define ambient-capture-status "Ambient capture: idle")

  ; ambient-panel-order : any/c
  ;   Holds ambient panel order for the operations in this module.
  (define ambient-panel-order standard-ambient-panels)

  ; leaf-panel-backgrounds : any/c
  ;   Initializes leaf panel backgrounds before this component begins servicing events.
  (define leaf-panel-backgrounds #f)

  ; set-ambient-capture-status! : any/c -> any/c
  ;   Updates ambient capture status in the supplied mutable state.
  (define (set-ambient-capture-status! message)
    (set! ambient-capture-status message)
    (refresh-labels!))

  ; stop-ambient-export! : -> void?
  ;   Applies stop ambient export to the component-owned state.
  (define (stop-ambient-export!)
    (when ambient-export-timer
      (send ambient-export-timer stop)
      (set! ambient-export-timer #f))
    (when ambient-export-surface
      (skia-close! ambient-export-surface)
      (set! ambient-export-surface #f)))

  ; cancel-ambient-capture! : -> void?
  ;   Cancels ambient capture in the component-owned state.
  (define (cancel-ambient-capture!)
    (define busy? (or ambient-recording ambient-export-timer))
    (define exporting? (or ambient-export-timer ambient-export-surface))
    (stop-ambient-export!)
    (set! ambient-showcase-state #f)
    (set! ambient-recording #f)
    (set! ambient-recorded-count 0)
    (set! ambient-export-index 0)
    (when ambient-button (send ambient-button enable #t))
    (when bird-button (send bird-button enable #t))
    (when pacman-button (send pacman-button enable #t))
    (when leaf-button (send leaf-button enable #t))
    (when periscope-button (send periscope-button enable #t))
    (set! leaf-panel-backgrounds #f)
    (when exporting?
      (reset-clock!)
      (when (and ticker (not closed?)) (send ticker start 16)))
    (when busy?
      ;; A canceled export never overwrites or deletes its partial files.
      (set-ambient-capture-status! "Ambient capture: canceled")))

  ; next-ambient-output-directory : -> any/c
  ;   Returns next ambient output directory for the supplied state or lookup arguments.
  (define (next-ambient-output-directory)
    (define birds? (eq? (car ambient-panel-order) 'bird-0))
    (define pacman? (eq? (car ambient-panel-order) 'pacman-0))
    (define leaf? (eq? (car ambient-panel-order) 'leaf-0))
    (define root (cond [birds? bird-capture-root]
                       [pacman? pacman-capture-root]
                       [leaf? leaf-capture-root]
                       [else ambient-capture-root]))
    (make-directory* root)
    (let loop ([serial 1])
      (define directory
        (build-path root
                    (format "~a-~a"
                            (cond [birds? "birds"]
                                  [pacman? "pacman"]
                                  [leaf? "leaf-eater"]
                                  [else "ambient"])
                            (~r serial #:min-width 3 #:pad-string "0"))))
      (if (or (directory-exists? directory) (file-exists? directory))
          (loop (add1 serial))
          directory)))

  ; write-ambient-csv! : any/c -> any/c
  ;   Writes ambient csv in the supplied mutable state.
  (define (write-ambient-csv! directory)
    (call-with-output-file (build-path directory "frames.csv")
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
              (cond [(memq panel '(fish-left fish-right)) 16]
                    [(memq panel pacman-ambient-panels) 4]
                    [(memq panel leaf-ambient-panels) 1]
                    [else 8]))
            (define poses
              (for/hash ([view (in-list views)])
                (values (ambient-view-location view) view)))
            (for ([location (in-list
                             (if (memq panel leaf-ambient-panels)
                                 (list (list-ref leaf-ambient-sites
                                                 (index-of leaf-ambient-panels panel)))
                                 (range locations)))])
              (define view (hash-ref poses location #f))
              (define silk (and view (ambient-spider-thread view)))
              (fprintf out "~a,~a,~a,~a,~a,~a,~a,~a,~a,~a,~a,~a,~a\n"
                       (add1 tick) (add1 tick) panel location
                       (if view (ambient-view-kind view) "END")
                       (if view (ambient-view-direction view) "")
                       (if view (ambient-view-x view) "")
                       (if view (ambient-view-y view) "")
                       (if view (ambient-view-frame view) "END")
                       (if view (ambient-view-cycle view) "")
                       (if silk (first silk) "")
                       (if silk (second silk) "")
                       (if silk (third silk) ""))))))
      #:exists 'error))

  ; draw-captured-ambient-frame! : any/c -> void?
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
      (with-canvas-state canvas
        (canvas-translate! canvas (* scene-width (remainder i 2))
                           (* scene-height (quotient i 2)))
        (canvas-clip-rect! canvas 0 0 scene-width scene-height)
        (draw-image-rect canvas (art-set-background cpu-art)
                         0 0 scene-width scene-height #:sampling 'nearest)
        (draw-water-effects canvas cpu-art frame)
        (when (captured-ambient-frame-leaf-parts frame)
          (draw-leaf-parts canvas (art-set-effects cpu-art)
                           (list-ref (captured-ambient-frame-leaf-parts frame) i)))
        (draw-ambient-views canvas cpu-art views)
        (draw-ambient-location-numbers canvas (art-set-font cpu-art) views)
        (draw-retail-text canvas (art-set-font cpu-art)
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
                          4 2))))

  ; finish-ambient-export! : [any/c] -> any/c
  ;   Completes ambient export in the supplied mutable state.
  (define (finish-ambient-export! [failure #f])
    (define destination ambient-export-directory)
    (stop-ambient-export!)
    (set! ambient-showcase-state #f)
    (set! ambient-recording #f)
    (when ambient-button (send ambient-button enable #t))
    (when bird-button (send bird-button enable #t))
    (when pacman-button (send pacman-button enable #t))
    (when leaf-button (send leaf-button enable #t))
    (when periscope-button (send periscope-button enable #t))
    (set! leaf-panel-backgrounds #f)
    (unless auto-ambient-capture?
      (reset-clock!)
      (when (and ticker (not closed?)) (send ticker start 16)))
    (if failure
        (begin
          (set-ambient-capture-status! "Ambient export FAILED; see terminal")
          (eprintf "IK+ ambient capture incomplete in ~a: ~a\n"
                   destination (exn-message failure)))
        (begin
          (set-ambient-capture-status!
           (format "Saved ~a four-panel PNGs, frames.csv and view.html"
                   ambient-capture-target))
          (eprintf "IK+ ambient capture ready: ~a\n" destination)))
    (if auto-ambient-capture?
        (begin (close-window!) (exit (if failure 1 0)))
        (request-frame!)))

  ; export-ambient-batch! : -> void?
  ;   Applies export ambient batch to the component-owned state.
  (define (export-ambient-batch!)
    (with-handlers ([exn:fail? (lambda (error)
                                 (finish-ambient-export! error))])
      (for ([_ (in-range ambient-export-batch)]
            #:break (= ambient-export-index ambient-capture-target))
        (define frame (vector-ref ambient-recording ambient-export-index))
        (define file
          (build-path ambient-export-directory
                      (format "frame-~a.png"
                              (~r (add1 ambient-export-index)
                                  #:min-width 4 #:pad-string "0"))))
        (draw-captured-ambient-frame! frame)
        (unless (send (surface->bitmap ambient-export-surface)
                      save-file file 'png)
          (error 'ambient-capture "could not write ~a" file))
        (set! ambient-export-index (add1 ambient-export-index)))
      (when (or (= ambient-export-index ambient-capture-target)
                (zero? (modulo ambient-export-index 16)))
        (set-ambient-capture-status!
         (format "Exporting PNGs: ~a / ~a"
                 ambient-export-index ambient-capture-target)))
      (when (= ambient-export-index ambient-capture-target)
        (finish-ambient-export!))))

  ; begin-ambient-export! : -> any/c
  ;   Starts ambient export in the component-owned state.
  (define (begin-ambient-export!)
    (when ticker (send ticker stop))
    (with-handlers ([exn:fail? (lambda (error)
                                 (finish-ambient-export! error))])
      (make-directory ambient-export-directory)
      (write-ambient-csv! ambient-export-directory)
      (copy-file (case (car ambient-panel-order)
                   [(bird-0) bird-viewer-path]
                   [(pacman-0) pacman-viewer-path]
                   [(leaf-0) leaf-viewer-path]
                   [else ambient-viewer-path])
                 (build-path ambient-export-directory "view.html"))
      (set! ambient-export-surface
            (make-surface (* 2 scene-width) (* 2 scene-height)))
      (set-ambient-capture-status!
       (format "Exporting PNGs: 0 / ~a" ambient-capture-target))
      (set! ambient-export-timer
            (new timer% [notify-callback export-ambient-batch!]))
      (send ambient-export-timer start 10)))

  ; preview-ambient! : [boolean?] [boolean?] [boolean?] -> void?
  ;   Applies preview ambient to the supplied mutable state.
  (define (preview-ambient! [birds? #f] [pacman? #f] [leaf? #f])
    (unless (or (not (practice-bonus?)) ambient-recording ambient-export-timer
                periscope-recording periscope-export-timer)
      (effects-reset! effects)
      (with-handlers ([exn:fail?
                       (lambda (error)
                         (set-ambient-capture-status!
                          "Could not start ambient capture; see terminal")
                         (eprintf "IK+ ambient capture: ~a\n"
                                  (exn-message error))
                         (when auto-ambient-capture?
                           (close-window!)
                           (exit 1)))])
        (set! ambient-panel-order
              (cond [birds? bird-ambient-panels]
                    [pacman? pacman-ambient-panels]
                    [leaf? leaf-ambient-panels]
                    [else standard-ambient-panels]))
        (set! ambient-capture-target
              (cond [pacman? pacman-capture-length]
                    [leaf? leaf-capture-length]
                    [else ambient-capture-length]))
        (set! ambient-export-directory (next-ambient-output-directory))
        (set! ambient-recording (make-vector ambient-capture-target #f))
        (set! ambient-recorded-count 0)
        (set! ambient-export-index 0)
        (set! ambient-showcase-state
              (cond [birds? (make-bird-showcase)]
                    [pacman? (make-pacman-showcase)]
                    [leaf? (make-leaf-crawler-showcase)]
                    [else (make-ambient-showcase)]))
        (set! leaf-panel-backgrounds
              (and leaf?
                   (for/vector ([i (in-range 4)])
                     (define bg (make-background-world #:seed (+ #x1988 i)))
                     (background-force-leaf-pile! bg)
                     bg)))
        (set! scenery? #t)
        (set-background-animations! #t)
        (when paused? (toggle-pause!))
        (when ambient-button (send ambient-button enable #f))
        (when bird-button (send bird-button enable #f))
        (when pacman-button (send pacman-button enable #f))
        (when leaf-button (send leaf-button enable #f))
        (when periscope-button (send periscope-button enable #f))
        (set-ambient-capture-status!
         (format "Recording: 0 / ~a (50 Hz)" ambient-capture-target))
        (eprintf
         "IK+ ~a capture: ~a ticks (~a s) -> ~a\n"
         (cond [birds? "bird (all sites/variants)"]
               [pacman? "Pac-Man (all four travel phases)"]
               [leaf? "leaf-eating crawler (sites 3/6; controls 4/7)"]
               [else "fish/spider/crawler"])
         ambient-capture-target (/ ambient-capture-target 50.0)
         ambient-export-directory)
        (request-frame!))))

  ; ambient-showcase-state-ref : -> any/c
  ;   Reads the current ambient showcase state from this component.
  (define (ambient-showcase-state-ref) ambient-showcase-state)

  ; ambient-showcase-state-set! : any/c -> void?
  ;   Replaces this component’s ambient showcase state with the supplied value.
  (define (ambient-showcase-state-set! value) (set! ambient-showcase-state value))

  ; ambient-recording-ref : -> any/c
  ;   Reads the current ambient recording from this component.
  (define (ambient-recording-ref) ambient-recording)

  ; ambient-recording-set! : any/c -> void?
  ;   Replaces this component’s ambient recording with the supplied value.
  (define (ambient-recording-set! value) (set! ambient-recording value))

  ; ambient-capture-target-ref : -> any/c
  ;   Reads the current ambient capture target from this component.
  (define (ambient-capture-target-ref) ambient-capture-target)

  ; ambient-capture-target-set! : any/c -> void?
  ;   Replaces this component’s ambient capture target with the supplied value.
  (define (ambient-capture-target-set! value) (set! ambient-capture-target value))

  ; ambient-recorded-count-ref : -> any/c
  ;   Reads the current ambient recorded count from this component.
  (define (ambient-recorded-count-ref) ambient-recorded-count)

  ; ambient-recorded-count-set! : any/c -> void?
  ;   Replaces this component’s ambient recorded count with the supplied value.
  (define (ambient-recorded-count-set! value) (set! ambient-recorded-count value))

  ; ambient-export-timer-ref : -> any/c
  ;   Reads the current ambient export timer from this component.
  (define (ambient-export-timer-ref) ambient-export-timer)

  ; ambient-export-timer-set! : any/c -> void?
  ;   Replaces this component’s ambient export timer with the supplied value.
  (define (ambient-export-timer-set! value) (set! ambient-export-timer value))

  ; ambient-capture-status-ref : -> any/c
  ;   Reads the current ambient capture status from this component.
  (define (ambient-capture-status-ref) ambient-capture-status)

  ; ambient-capture-status-set! : any/c -> void?
  ;   Replaces this component’s ambient capture status with the supplied value.
  (define (ambient-capture-status-set! value) (set! ambient-capture-status value))

  ; ambient-panel-order-ref : -> any/c
  ;   Reads the current ambient panel order from this component.
  (define (ambient-panel-order-ref) ambient-panel-order)

  ; ambient-panel-order-set! : any/c -> void?
  ;   Replaces this component’s ambient panel order with the supplied value.
  (define (ambient-panel-order-set! value) (set! ambient-panel-order value))

  ; leaf-panel-backgrounds-ref : -> any/c
  ;   Reads the current leaf panel backgrounds from this component.
  (define (leaf-panel-backgrounds-ref) leaf-panel-backgrounds)

  ; leaf-panel-backgrounds-set! : any/c -> void?
  ;   Replaces this component’s leaf panel backgrounds with the supplied value.
  (define (leaf-panel-backgrounds-set! value) (set! leaf-panel-backgrounds value)))
