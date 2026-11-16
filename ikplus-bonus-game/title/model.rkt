#lang racket/base

(require "bank.rkt" "planar.rkt" "palette.rkt" "panels.rkt" "particles.rkt" "puzzle.rkt"
         "random.rkt" "fighter-preview.rkt" "replicas.rkt")

(provide make-title-state title-reset! title-step! title-vblank! title-preview-visit!
         title-finished? title-write-rgba! title-frame-revision title-snapshot
         title-stage-name title-state-stage title-state-tick title-state-preview-frame
         title-state-service-count title-state-exit-visits title-state-master
         title-frame-bytes title-visible-words)

;; The first preview silhouettes in the retail recording change about every
;; 100 ms. Pace the whole foreground visit, including the replica history.
(define preview-interval-ticks 5)

(struct title-state
  (bank layout start rng screen palette particles puzzle preview history
        [startup #:mutable] [master #:mutable] [service-count #:mutable]
        [stage #:mutable] [tick #:mutable] [advance? #:mutable] [script-finished? #:mutable]
        [next-preview-service #:mutable] [preview-frame #:mutable] [exit-visits #:mutable]
        [raster #:mutable] [ramp-cursor #:mutable] [revision #:mutable])
  #:transparent)

(define (make-title-state bank #:seed [seed #x1988] #:layout [layout 'A]
                          #:particle-start [start 0] #:random-words [supply #f])
  (unless (memq layout '(A B)) (raise-argument-error 'make-title-state "'A or 'B" layout))
  (unless (and (exact-integer? start) (<= 0 start 3))
    (raise-argument-error 'make-title-state "particle start 0 through 3" start))
  (define state
    (title-state bank layout start (make-title-random seed supply)
                 (make-bytes raster-bytes) (make-title-palette bank)
                 (make-particles) (make-puzzle bank) (make-fighter-preview bank)
                 (make-replica-history)
                 0 0 0 0 0 #f #f #f 0 0 #x23 0 0))
  (title-reset! state)
  state)

(define (data state name) (title-bank-data (title-state-bank state) name))
(define (words state name) (title-bank-words (title-state-bank state) name))
(define (screen state) (title-state-screen state))
(define (palette state) (title-state-palette state))
(define (advance! state) (set-title-state-advance?! state #t))
(define (dirty! state)
  (set-title-state-revision! state (add1 (title-state-revision state))))

(define (title-reset! state #:master [master 0])
  (set-title-state-startup! state 2)
  (set-title-state-master! state (bitwise-and master #xff))
  (set-title-state-service-count! state 0)
  (set-title-state-stage! state 0)
  (set-title-state-tick! state 0)
  (set-title-state-advance?! state #f)
  (set-title-state-script-finished?! state #f)
  (set-title-state-next-preview-service! state #f)
  (set-title-state-preview-frame! state 0)
  (set-title-state-exit-visits! state 0)
  (set-title-state-raster! state #x23)
  (set-title-state-ramp-cursor! state 0)
  (define rng (title-state-rng state))
  (random-reset! rng)
  (fighter-preview-reset! (title-state-preview state) rng)
  (palette-reset! (palette state) (words state 'TitleBlackPalette))
  (bytes-fill! (screen state) 0)
  (replica-history-reset! (title-state-history state))
  (puzzle-reset! (title-state-puzzle state) 7)
  (dirty! state))

(define (prepare-title! state)
  (particles-reset! (title-state-particles state) (title-state-bank state)
                    (title-state-rng state) (title-state-start state))
  (title-logo! (screen state) (data state 'TitleArt))
  (clear-logo-high-plane! (screen state))
  (advance! state)
  (dirty! state))

(define (initialize-points! state)
  (set-title-state-raster! state #x23)
  (set-title-state-ramp-cursor! state 0)
  (advance! state))

(define (paint-points! state)
  (particles-step! (title-state-particles state) (title-state-bank state)
                   (screen state) (title-state-tick state))
  (dirty! state))

(define (animate-points! state)
  (define tick (s16 (title-state-tick state)))
  (define raster (title-state-raster state))
  (cond
    [(> tick 450) (advance! state)]
    [else
     (define p (palette state))
     (define base (words state 'TitleParticleBasePalette))
     (palette-set-wipe! p raster)
     (palette-install! p base 0 8)
     (palette-install! p base 0 8 8)
     (paint-points! state)
     (define cursor (title-state-ramp-cursor state))
     (define color (vector-ref (words state 'TitleParticleColorRamp) (arithmetic-shift cursor -1)))
     (unless (zero? color)
       (set-title-state-ramp-cursor! state (add1 cursor))
       (palette-direct! p 13 color))
     (cond
       [(and (odd? (title-state-master state)) (<= raster #xa0))
        (set-title-state-raster! state (add1 raster))]
       [(>= tick 300)
        (when (= tick 300)
          (particles-redirect! (title-state-particles state) (title-state-bank state)
                               (title-state-rng state)))
        (define late (words state 'TitleParticleLatePalettes))
        (define offset (if (>= tick 390) 8 0))
        (for ([i (in-range 8)]) (palette-direct! p (+ i 8) (vector-ref late (+ offset i))))])]))

(define (fade! state target interval)
  (when (palette-fade! (palette state) (words state target) interval) (advance! state)))

(define ((point-fade target interval) state)
  (fade! state target interval)
  (paint-points! state))

(define ((color-fade target interval) state) (fade! state target interval))

(define ((hold n) state)
  (when (>= (s16 (title-state-tick state)) n) (advance! state)))

(define ((draw-panel paint) state)
  (paint (screen state) (data state 'TitleArt))
  (dirty! state)
  (advance! state))

(define (release-preview! state)
  (fade! state 'TitlePreviewReadyPalette 2)
  (when (title-state-advance? state)
    (fighter-preview-release! (title-state-preview state))
    (set-title-state-next-preview-service! state (title-state-service-count state))))

(define (isolate-credits! state)
  (title-isolated-credits! (screen state) (data state 'TitleArt)
    (lambda () (palette-install! (palette state) (words state 'TitleIsolatedCreditPalette))))
  (dirty! state)
  (advance! state))

(define (clear-center! state)
  (title-center! (screen state) (data state 'TitleBlackPalette))
  (palette-install! (palette state) (words state 'TitleBlackPalette) 0 8 8)
  (dirty! state)
  (advance! state))

(define (init-puzzle! state)
  (define selector (bitwise-and (random-byte! (title-state-rng state)) 6))
  (define stride (vector-ref (words state 'TitlePuzzleStrideChoices) (arithmetic-shift selector -1)))
  (puzzle-reset! (title-state-puzzle state) stride)
  (palette-install! (palette state) (words state 'TitlePuzzlePalette))
  (advance! state))

(define (cycle-puzzle! state)
  (palette-cycle-puzzle! (palette state) (title-state-master state)))

(define (reveal-puzzle! state)
  (cycle-puzzle! state)
  (when (puzzle-reveal! (title-state-puzzle state) (screen state) (title-state-bank state)
                        (title-state-layout state))
    (advance! state))
  (dirty! state))

(define (slide-puzzle! state)
  (cycle-puzzle! state)
  (when (puzzle-slide! (title-state-puzzle state) (screen state) (title-state-layout state))
    (advance! state))
  (dirty! state))

(define (split-puzzle! state)
  (cycle-puzzle! state)
  (when (puzzle-split! (title-state-puzzle state) (screen state) (title-state-master state))
    (advance! state))
  (dirty! state))

;; The handler index is the position in the R66 table at $2B02.
(define stages
  (vector
   void
   initialize-points!
   animate-points!
   (lambda (s) (paint-points! s) ((hold 5) s))
   (point-fade 'TitleParticleAccentPalette 4)
   (point-fade 'TitleParticleBlackTarget 5)
   (lambda (s) (bytes-fill! (screen s) 0) (dirty! s) (advance! s))
   (draw-panel title-logo!)
   (draw-panel title-upper-credits!)
   (draw-panel title-lower-credits!)
   (color-fade 'TitleLogoPalette1 1)
   (color-fade 'TitleLogoPalette2 1)
   (color-fade 'TitleLogoPalette3 1)
   release-preview!
   (hold 300)
   (color-fade 'TitleRedCreditPalette 3)
   (color-fade 'TitleHiddenCreditPalette 3)
   isolate-credits!
   (hold 50)
   (color-fade 'TitleLogoPalette3 3)
   clear-center!
   (hold 20)
   init-puzzle!
   reveal-puzzle!
   slide-puzzle!
   (lambda (s) (cycle-puzzle! s) ((hold 200) s))
   (lambda (s) (cycle-puzzle! s) (puzzle-start-split! (title-state-puzzle s)) (advance! s))
   split-puzzle!
   clear-center!
   (lambda (s) ((hold 50) s)
     (when (title-state-advance? s) (palette-start-help! (palette s))))
   (draw-panel title-help!)
   (lambda (s)
     (when (palette-step-help! (palette s) (words s 'TitleHelpColorLeadIn)
                               (words s 'TitleHelpColorStream))
       (advance! s)))))

(define stage-names
  '#("Setup" "Particle setup" "Particle wipe" "Final points" "Point colors" "Fade to black"
     "Clear display" "Logo" "Upper credits" "Lower credits"
     "Logo yellow" "Logo cyan" "Logo colors" "Preview colors" "Fighter preview"
     "Red credits" "Hide credits" "Full credits" "Hold credits" "Fade credits"
     "Clear center" "Hold center" "Puzzle setup" "Reveal puzzle" "Slide tiles"
     "Puzzle colors" "Split setup" "Split card" "Clear card" "Help setup"
     "Controls panel" "Help colors" "Final preview"))

(define (title-stage-name state) (vector-ref stage-names (title-state-stage state)))
(define (title-finished? state) (= (title-state-exit-visits state) 19))
(define (title-frame-revision state) (title-state-revision state))
(define (title-frame-bytes state) (bytes->immutable-bytes (screen state)))
(define (title-visible-words state) (vector->list (title-palette-visible (palette state))))

(define (title-vblank! state #:frozen? [frozen? #f])
  (set-title-state-service-count! state (add1 (title-state-service-count state)))
  (set-title-state-master! state (u8 (add1 (title-state-master state))))
  (set-title-state-tick! state (u16 (add1 (title-state-tick state))))
  (define old-stage (title-state-stage state))
  (define p (palette state))
  (when (palette-publish! p (if (zero? old-stage) (words state 'TitleBlackPalette)
                               (title-palette-current p)))
    (dirty! state))
  (unless (and (title-state-advance? state) (title-state-script-finished? state))
    (when (title-state-advance? state)
      (set-title-state-advance?! state #f)
      (set-title-state-stage! state (add1 old-stage))
      (set-title-state-tick! state 0))
    (define stage (title-state-stage state))
    (if (= stage (vector-length stages))
        (set-title-state-script-finished?! state #t)
        (unless frozen? ((vector-ref stages stage) state)))))

(define (title-preview-visit! state)
  (define next (title-state-next-preview-service state))
  (when (and next (>= (title-state-service-count state) next) (not (title-finished? state)))
    (set-title-state-next-preview-service! state
                                          (+ (title-state-service-count state) preview-interval-ticks))
    (define frame (title-state-preview-frame state))
    (define done? (title-state-script-finished? state))
    (define preview (title-state-preview state))
    (fighter-preview-step! preview (title-state-rng state) (title-state-master state) frame (not done?))
    (when done? (set-title-state-exit-visits! state (add1 (title-state-exit-visits state))))
    (unless (title-finished? state)
      (define history (title-state-history state))
      (replicas-capture! history (preview-mask preview) frame)
      (replicas-draw! history (title-bank-replicas (title-state-bank state)) frame (screen state))
      (set-title-state-preview-frame! state (u16 (add1 frame)))
      (dirty! state))))

(define (title-step! state)
  (unless (title-finished? state)
    (title-vblank! state)
    (cond
      [(positive? (title-state-startup state))
       (define remaining (sub1 (title-state-startup state)))
       (set-title-state-startup! state remaining)
       (when (zero? remaining) (prepare-title! state))]
      [else (title-preview-visit! state)])))

(define (title-write-rgba! state pixels)
  (palette-write-rgba! (palette state) (screen state) pixels))

(define (title-snapshot state)
  (define p (palette state))
  (define puzzle (title-state-puzzle state))
  (hasheq 'stage (title-state-stage state) 'stage_name (title-stage-name state)
          'stage_tick (title-state-tick state) 'service (title-state-service-count state)
          'master_tick (title-state-master state) 'advance (title-state-advance? state)
          'script_finished (title-state-script-finished? state)
          'preview_ready (and (title-state-next-preview-service state) #t)
          'preview_frame (title-state-preview-frame state) 'exit_visits (title-state-exit-visits state)
          'tiles (puzzle-tiles puzzle) 'move_index (puzzle-move-index puzzle)
          'move_pixel (puzzle-move-pixels puzzle) 'split_passes (puzzle-split-passes puzzle)
          'split_ticks_left (puzzle-split-left puzzle)
          'help_words (title-palette-help-cursor p) 'help_cycles (title-palette-help-cycles p)
          'help_delay (title-palette-help-delay p) 'help_steps (title-palette-help-steps p)
          'palette_ram (vector->list (title-palette-current p)) 'palette (title-visible-words state)
          'raster_band (or (title-palette-wipe p) 'null) 'revision (title-frame-revision state)
          'fighters (fighter-preview-snapshot (title-state-preview state))))
