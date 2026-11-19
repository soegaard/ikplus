#lang racket/base

;;; Title / Script and Publication State Machine

;; Runs the complete title sequence: particle/logo opening, fades and credits, miniature fighters,
;; production-card puzzle, help colors and final preview drain. It owns model time and planar pixels;
;; drawing the current frame does not advance the sequence.
;;
;; A title-state combines a four-plane 320-by-200 screen, working/published palettes, particles,
;; puzzle, preview fighters and replica history. Script-stage ticks, an incremented master byte,
;; unbounded 50 Hz service count and preview-frame count are distinct. Preview updates occur every
;; five services (10 Hz), and nineteen closing visits finish the sequence. A revision changes when
;; pixels or visible colors need recomposition. Deferred stage changes preserve palette publication
;; order.
;;
;; make-title-state and title-reset! initialize the shared seeded sequence. title-step! performs one
;; service; title-vblank! and title-preview-visit! expose its separate phases for tests.
;; title-finished? signals attract progression. title-write-rgba! decodes visible pixels, while frame
;; bytes, palette words and title-snapshot provide copied diagnostic state.

(require "bank.rkt" "planar.rkt" "palette.rkt" "panels.rkt" "particles.rkt" "puzzle.rkt"
         "../game/random.rkt" "fighter-preview.rkt" "replicas.rkt")

(provide make-title-state title-reset! title-step! title-vblank! title-preview-visit!
         title-finished? title-write-rgba! title-frame-revision title-snapshot
         title-stage-name title-state-stage title-state-tick title-state-preview-frame
         title-state-service-count title-state-exit-visits title-state-master
         title-frame-bytes title-visible-words)

;; The first preview silhouettes in the retail recording change about every
;; 100 ms. Pace the whole foreground visit, including the replica history.

; preview-interval-ticks : exact-integer?
;   Number of 50 Hz services between miniature-fighter updates, giving a 10 Hz preview.
(define preview-interval-ticks 5)

(struct title-state
  (bank layout start rng screen palette particles puzzle preview history
        [startup #:mutable] [master #:mutable] [service-count #:mutable]
        [stage #:mutable] [tick #:mutable] [advance? #:mutable] [script-finished? #:mutable]
        [next-preview-service #:mutable] [preview-frame #:mutable] [exit-visits #:mutable]
        [raster #:mutable] [ramp-cursor #:mutable] [revision #:mutable])
  #:transparent)
;; bank : title-bank?
;;   Decoded title artwork, palettes, scripts and fighter animation tables.
;; layout : (or/c 'A 'B)
;;   Puzzle layout selector, A or B, passed to tile reveal and slide operations.
;; start : exact-integer?
;;   Particle launch-pattern selector, from 0 through 3.
;; rng : title-random?
;;   Deterministic random source shared by particles, puzzle selection and preview fighters.
;; screen : bytes?
;;   Mutable 320-by-200 planar display: four bitplanes interleaved by row.
;; palette : title-palette?
;;   Working and published colors, fades and raster color effects.
;; particles : (vectorof particle?)
;;   Positions and velocities for the opening particle effect.
;; puzzle : puzzle?
;;   Tile arrangement and progress through the reveal, slide and split sequence.
;; preview : preview?
;;   The three simulated fighters and their combined silhouette buffer.
;; history : replica-history?
;;   Recent silhouette frames used to draw delayed miniature replicas.
;; startup : exact-integer?
;;   Services remaining before preparing the logo and opening particles; initialized to two.
;; master : exact-integer?
;;   Wrapping eight-bit service counter used for palette effects and AI timing.
;; service-count : exact-integer?
;;   Unbounded count of 50 Hz services since reset, used to schedule preview updates.
;; stage : exact-integer?
;;   Index into the title script; the final index represents the closing preview.
;; tick : exact-integer?
;;   Wrapping 16-bit count of 50 Hz services in the current script stage.
;; advance? : boolean?
;;   Whether the next vertical-blank service should enter the following script stage.
;; script-finished? : boolean?
;;   Whether all scripted panels have completed and only the closing preview remains.
;; next-preview-service : (or/c #f exact-nonnegative-integer?)
;;   Service-count deadline for the next fighter update, or #f before preview release.
;; preview-frame : exact-integer?
;;   Wrapping 16-bit fighter-update count used to index replica history and reveal groups.
;; exit-visits : exact-integer?
;;   Preview updates completed after the script; 19 completes the title sequence.
;; raster : exact-integer?
;;   Current raster row of the opening particle palette wipe.
;; ramp-cursor : exact-integer?
;;   Half-word progress through the particle color ramp; each color lasts two visits.
;; revision : exact-integer?
;;   Counter incremented when display pixels or published colors change, for render-cache
;;   invalidation.

; make-title-state : title-bank? [#:seed (integer-in 0 #xffffffff)] [#:layout (or/c 'A 'B)]
;     [#:particle-start (integer-in 0 3)] [#:random-words (or/c #f (-> (integer-in 0 #xffff)))] ->
;     title-state?
;   Allocates the planar screen and title subsystems, validates layout options and resets the
;   sequence.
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

; data : title-state? symbol? -> bytes?
;   Retrieves a named byte table from this title state's asset bank.
(define (data state name) (title-bank-data (title-state-bank state) name))

; words : title-state? symbol? -> (vectorof (integer-in 0 #xffff))
;   Retrieves a named 16-bit word table from this title state's asset bank.
(define (words state name) (title-bank-words (title-state-bank state) name))

; screen : title-state? -> bytes?
;   Returns the mutable planar display buffer used by title painters.
(define (screen state) (title-state-screen state))

; palette : title-state? -> title-palette?
;   Returns the palette animation state associated with the title display.
(define (palette state) (title-state-palette state))

; advance! : title-state? -> void?
;   Requests a transition to the next script stage on the following service.
(define (advance! state) (set-title-state-advance?! state #t))

; dirty! : title-state? -> void?
;   Invalidates cached title images by incrementing the display revision.
(define (dirty! state)
  (set-title-state-revision! state (add1 (title-state-revision state))))

; title-reset! : title-state? [#:master exact-integer?] -> void?
;   Restores title clocks, script position, random state, fighters, palette and display to their
;   startup values.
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

; prepare-title! : title-state? -> void?
;   Initializes the opening particles, paints the logo and requests the first animation stage.
(define (prepare-title! state)
  (particles-reset! (title-state-particles state) (title-state-bank state)
                    (title-state-rng state) (title-state-start state))
  (title-logo! (screen state) (data state 'TitleArt))
  (clear-logo-high-plane! (screen state))
  (advance! state)
  (dirty! state))

; initialize-points! : title-state? -> void?
;   Restarts the particle palette wipe and color ramp, then requests the animation stage.
(define (initialize-points! state)
  (set-title-state-raster! state #x23)
  (set-title-state-ramp-cursor! state 0)
  (advance! state))

; paint-points! : title-state? -> void?
;   Advances and draws the opening particles for the current stage tick, then invalidates the image
;   cache.
(define (paint-points! state)
  (particles-step! (title-state-particles state) (title-state-bank state)
                   (screen state) (title-state-tick state))
  (dirty! state))

; animate-points! : title-state? -> void?
;   Runs the opening particle wipe, color ramp and late redirection until its 450-tick stage ends.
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

; fade! : title-state? symbol? exact-integer? -> void?
;   Steps toward a named palette and requests the next stage when the fade finishes.
(define (fade! state target interval)
  (when (palette-fade! (palette state) (words state target) interval) (advance! state)))

; point-fade : symbol? exact-integer? -> (-> title-state? void?)
;   Builds a stage callback that fades toward a named palette while continuing particle animation.
(define ((point-fade target interval) state)
  (fade! state target interval)
  (paint-points! state))

; color-fade : symbol? exact-integer? -> (-> title-state? void?)
;   Builds a stage callback that advances after reaching a named palette at the specified fade
;   interval.
(define ((color-fade target interval) state) (fade! state target interval))

; hold : exact-nonnegative-integer? -> (-> title-state? void?)
;   Builds a stage callback that waits until its local tick count reaches the requested duration.
(define ((hold n) state)
  (when (>= (s16 (title-state-tick state)) n) (advance! state)))

; draw-panel : (-> bytes? bytes? any/c) -> (-> title-state? void?)
;   Builds a stage callback that paints a title-art panel, invalidates the image and immediately
;   requests the next stage.
(define ((draw-panel paint) state)
  (paint (screen state) (data state 'TitleArt))
  (dirty! state)
  (advance! state))

; release-preview! : title-state? -> void?
;   Fades in preview colors and schedules the first fighter update when that fade completes.
(define (release-preview! state)
  (fade! state 'TitlePreviewReadyPalette 2)
  (when (title-state-advance? state)
    (fighter-preview-release! (title-state-preview state))
    (set-title-state-next-preview-service! state (title-state-service-count state))))

; isolate-credits! : title-state? -> void?
;   Draws the isolated credits with their dedicated palette and requests the following stage.
(define (isolate-credits! state)
  (title-isolated-credits!
   (screen state) (data state 'TitleArt)
   (lambda ()
     (palette-install! (palette state) (words state 'TitleIsolatedCreditPalette))))
  (dirty! state)
  (advance! state))

; clear-center! : title-state? -> void?
;   Clears the central title panel and its upper palette entries before requesting the next stage.
(define (clear-center! state)
  (title-center! (screen state) (data state 'TitleBlackPalette))
  (palette-install! (palette state) (words state 'TitleBlackPalette) 0 8 8)
  (dirty! state)
  (advance! state))

; init-puzzle! : title-state? -> void?
;   Chooses an original reveal stride, resets the tile puzzle and installs its palette.
(define (init-puzzle! state)
  (define selector (bitwise-and (random-byte! (title-state-rng state)) 6))
  (define stride (vector-ref (words state 'TitlePuzzleStrideChoices) (arithmetic-shift
                                                                      selector -1)))
  (puzzle-reset! (title-state-puzzle state) stride)
  (palette-install! (palette state) (words state 'TitlePuzzlePalette))
  (advance! state))

; cycle-puzzle! : title-state? -> void?
;   Advances puzzle palette cycling according to the wrapping master clock.
(define (cycle-puzzle! state)
  (palette-cycle-puzzle! (palette state) (title-state-master state)))

; reveal-puzzle! : title-state? -> void?
;   Reveals the next puzzle tiles while cycling colors, advancing the script when the card is
;   complete.
(define (reveal-puzzle! state)
  (cycle-puzzle! state)
  (when (puzzle-reveal! (title-state-puzzle state) (screen state) (title-state-bank state)
                        (title-state-layout state))
    (advance! state))
  (dirty! state))

; slide-puzzle! : title-state? -> void?
;   Moves the puzzle tiles one animation step and advances the script when the slide sequence
;   finishes.
(define (slide-puzzle! state)
  (cycle-puzzle! state)
  (when (puzzle-slide! (title-state-puzzle state) (screen state) (title-state-layout state))
    (advance! state))
  (dirty! state))

; split-puzzle! : title-state? -> void?
;   Animates the puzzle card splitting apart and advances the script when all passes finish.
(define (split-puzzle! state)
  (cycle-puzzle! state)
  (when (puzzle-split! (title-state-puzzle state) (screen state) (title-state-master state))
    (advance! state))
  (dirty! state))

;; The handler index is the position in the R66 table at $2B02.

; stages : (vectorof (-> title-state? void?))
;   Ordered callbacks for the particle opening, credits, fighter preview, puzzle and help sequence.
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

; stage-names : (vectorof string?)
;   Diagnostic labels corresponding to script callbacks and the final preview stage.
(define stage-names
  '#("Setup" "Particle setup" "Particle wipe" "Final points" "Point colors" "Fade to black"
             "Clear display" "Logo" "Upper credits" "Lower credits"
             "Logo yellow" "Logo cyan" "Logo colors" "Preview colors" "Fighter preview"
             "Red credits" "Hide credits" "Full credits" "Hold credits" "Fade credits"
             "Clear center" "Hold center" "Puzzle setup" "Reveal puzzle" "Slide tiles"
             "Puzzle colors" "Split setup" "Split card" "Clear card" "Help setup"
             "Controls panel" "Help colors" "Final preview"))

; title-stage-name : title-state? -> string?
;   Returns the diagnostic label for the currently active title stage.
(define (title-stage-name state) (vector-ref stage-names (title-state-stage state)))

; title-finished? : title-state? -> boolean?
;   Reports whether all 19 closing preview updates have completed.
(define (title-finished? state) (= (title-state-exit-visits state) 19))

; title-frame-revision : title-state? -> exact-nonnegative-integer?
;   Returns the display revision used to decide whether a cached title image is stale.
(define (title-frame-revision state) (title-state-revision state))

; title-frame-bytes : title-state? -> bytes?
;   Copies the planar title display into immutable bytes for capture or comparison.
(define (title-frame-bytes state) (bytes->immutable-bytes (screen state)))

; title-visible-words : title-state? -> (listof (integer-in 0 #xffff))
;   Returns the currently published Amiga palette words as a list.
(define (title-visible-words state) (vector->list (title-palette-visible (palette state))))

; title-vblank! : title-state? [#:frozen? boolean?] -> void?
;   Advances service clocks, publishes palette changes and visits the current script stage unless
;   frozen.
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

; title-preview-visit! : title-state? -> void?
;   Runs a due miniature-fighter update, captures and draws replica history, and counts closing
;   preview visits.
(define (title-preview-visit! state)
  (define next (title-state-next-preview-service state))
  (when (and next (>= (title-state-service-count state) next) (not (title-finished? state)))
    (set-title-state-next-preview-service! state
                                           (+ (title-state-service-count state)
                                              preview-interval-ticks))
    (define frame (title-state-preview-frame state))
    (define done? (title-state-script-finished? state))
    (define preview (title-state-preview state))
    (fighter-preview-step! preview (title-state-rng state) (title-state-master state) frame
                           (not done?))
    (when done? (set-title-state-exit-visits! state (add1 (title-state-exit-visits state))))
    (unless (title-finished? state)
      (define history (title-state-history state))
      (replicas-capture! history (preview-mask preview) frame)
      (replicas-draw! history (title-bank-replicas (title-state-bank state)) frame (screen state))
      (set-title-state-preview-frame! state (u16 (add1 frame)))
      (dirty! state))))

; title-step! : title-state? -> void?
;   Performs one 50 Hz title service, including the startup delay or a due preview update.
(define (title-step! state)
  (unless (title-finished? state)
    (title-vblank! state)
    (cond
      [(positive? (title-state-startup state))
       (define remaining (sub1 (title-state-startup state)))
       (set-title-state-startup! state remaining)
       (when (zero? remaining) (prepare-title! state))]
      [else (title-preview-visit! state)])))

; title-write-rgba! : title-state? bytes? -> void?
;   Converts the planar title screen and its raster-dependent colors into the caller's RGBA buffer.
(define (title-write-rgba! state pixels)
  (palette-write-rgba! (palette state) (screen state) pixels))

; title-snapshot : title-state? -> (hash/c symbol? jsexpr?)
;   Collects script, palette, puzzle and fighter state for deterministic diagnostics.
(define (title-snapshot state)
  (define p (palette state))
  (define puzzle (title-state-puzzle state))
  (hasheq 'stage (title-state-stage state) 'stage_name (title-stage-name state)
          'stage_tick (title-state-tick state) 'service (title-state-service-count state)
          'master_tick (title-state-master state) 'advance (title-state-advance? state)
          'script_finished (title-state-script-finished? state)
          'preview_ready (and (title-state-next-preview-service state) #t)
          'preview_frame (title-state-preview-frame state) 'exit_visits
          (title-state-exit-visits state)
          'tiles (puzzle-tiles puzzle) 'move_index (puzzle-move-index puzzle)
          'move_pixel (puzzle-move-pixels puzzle) 'split_passes (puzzle-split-passes puzzle)
          'split_ticks_left (puzzle-split-left puzzle)
          'help_words (title-palette-help-cursor p) 'help_cycles (title-palette-help-cycles p)
          'help_delay (title-palette-help-delay p) 'help_steps (title-palette-help-steps p)
          'palette_ram (vector->list (title-palette-current p)) 'palette (title-visible-words state)
          'raster_band (or (title-palette-wipe p) 'null) 'revision (title-frame-revision state)
          'fighters (fighter-preview-snapshot (title-state-preview state))))
