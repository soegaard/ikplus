#lang racket

;;; Application / Native Frame and Input Canvas

;; Creates the Racket GUI frame and selected raster or GPU canvas, wiring native events into
;; application services. make-game-window returns operations over private frame/canvas references;
;; open-game-window! acquires the native resources after callback wiring is complete.
;;
;; A shared canvas mixin handles keyboard, focus and mouse events for both rendering backends.
;; Held-key updates and fresh scene commands use the same application input dispatcher as controllers.
;; Mouse positions are converted from window coordinates through the centered viewport and backing
;; scale into logical scene pixels; setup, title and ball-inspection clicks then use those
;; coordinates.
;;
;; open-game-window! constructs the frame/canvas and connects paint, render-error, activation and
;; close callbacks. Frame close delegates to lifecycle cleanup, and focus changes feed the input
;; safety gates. Read-only queries expose the frame/canvas objects to startup and presentation
;; callbacks.

(require "../input/scene-actions.rkt")
(require racket/class
         racket/gui/base
         skia/gpu-gui
         "../christmas/activation.rkt"
         "../input/players.rkt"
         "../title/player-setup.rkt"
         "../title/player-setup-render.rkt"
         "../bonus/ball/world.rkt")
(require "../graphics/viewport.rkt"
         "../graphics/geometry.rkt")

(provide make-game-window
         (struct-out game-window))

(struct game-window (open-game-window! view-ref window-ref) #:transparent)
;; open-game-window! : (-> void?)
;;   Creates the top-level frame and its selected GPU or raster canvas, wiring rendering, input and
;;   error callbacks.
;; view-ref : (-> (or/c #f (is-a?/c canvas%)))
;;   Returns the game canvas receiving input events and frame requests.
;; window-ref : (-> (or/c #f (is-a?/c frame%)))
;;   Returns the top-level game frame.

; make-game-window : #:backend (or/c 'auto 'metal 'opengl 'direct3d) #:initial-ambient (or/c #f 'fish
;     'spider 'crawler 'leaf-eater 'bird 'pacman) #:attract-active? (-> boolean?) #:capture-active?
;     (-> (or/c #f (vectorof (or/c #f captured-periscope-frame? captured-ambient-frame?)) (is-a?/c
;     timer%))) #:christmas-activation-ref (-> christmas-activation?) #:close-window! (-> void?)
;     #:closed?-ref (-> boolean?) #:consume-scene-input! (->* () (symbol?) void?)
;     #:ensure-controller-paused! (-> boolean? void?) #:gpu?-ref (-> boolean?) #:highscore-scene? (->
;     boolean?) #:input-ref (-> player-input?) #:keyboard-action! (-> (or/c char? symbol?) (or/c
;     boolean? void?)) #:missing-match-slots (-> (listof (integer-in 0 2))) #:note-game-activation!
;     (-> boolean? void?) #:paint-raster (-> (is-a?/c canvas%) (is-a?/c dc<%>) void?) #:paused?-ref
;     (-> boolean?) #:recovery-slot-ref (-> (or/c #f (integer-in 0 2))) #:render-error (-> any/c
;     void?) #:render-gpu (-> gpu-frame? void?) #:replace-setup! (-> (or/c #f player-setup?) void?)
;     #:scene-open? (-> boolean?) #:scene-ref (-> (or/c 'title 'fight 'bonus 'bomb 'highscores))
;     #:score-closing?-ref (-> boolean?) #:select-ball! (-> (integer-in 0 3) void?)
;     #:select-recovery-slot! (-> (integer-in 0 2) void?) #:setup-ref (-> (or/c #f player-setup?))
;     #:simulation-ref (-> (or/c #f world?)) #:start-selected-game! (-> (or/c 'keyboard
;     exact-positive-integer?) void?) #:title-content-height (-> exact-positive-integer?)
;     #:title-scene? (-> boolean?) #:toggle-christmas! (-> void?) #:window-title (-> string?) ->
;     game-window?
;   Builds the native game frame and input canvas and connects their callbacks to application
;   Builds frame/canvas operations; open-game-window! creates the native window on demand.
(define (make-game-window #:backend backend
                          #:initial-ambient initial-ambient
                          #:attract-active? attract-active?
                          #:capture-active? capture-active?
                          #:christmas-activation-ref christmas-activation-ref
                          #:close-window! close-window!
                          #:closed?-ref closed?-ref
                          #:consume-scene-input! consume-scene-input!
                          #:ensure-controller-paused! ensure-controller-paused!
                          #:gpu?-ref gpu?-ref
                          #:highscore-scene? highscore-scene?
                          #:input-ref input-ref
                          #:keyboard-action! keyboard-action!
                          #:missing-match-slots missing-match-slots
                          #:note-game-activation! note-game-activation!
                          #:paint-raster paint-raster
                          #:paused?-ref paused?-ref
                          #:recovery-slot-ref recovery-slot-ref
                          #:render-error render-error
                          #:render-gpu render-gpu
                          #:replace-setup! replace-setup!
                          #:scene-open? scene-open?
                          #:scene-ref scene-ref
                          #:score-closing?-ref score-closing?-ref
                          #:select-ball! select-ball!
                          #:select-recovery-slot! select-recovery-slot!
                          #:setup-ref setup-ref
                          #:simulation-ref simulation-ref
                          #:start-selected-game! start-selected-game!
                          #:title-content-height title-content-height
                          #:title-scene? title-scene?
                          #:toggle-christmas! toggle-christmas!
                          #:window-title window-title)

  ; view : (or/c #f (is-a?/c canvas%))
  ;   The game canvas receiving input events and frame requests.
  (define view #f)

  ; window : (or/c #f (is-a?/c frame%))
  ;   The top-level game frame.
  (define window #f)

  ; window% : (subclass?/c frame%)
  ;   Game frame subclass forwarding focus changes to input handling and close requests to resource
  ;   cleanup.
  (define window%
    (class frame%
      (super-new)
      (define/override (on-activate active?)
        (super on-activate active?)
        (note-game-activation! active?))
      (define/augment (on-close) (close-window!))))

  ; logical-mouse-coordinates : (is-a?/c canvas%) (is-a?/c mouse-event%) exact-positive-integer? ->
  ;     (values real? real?)
  ;   Removes viewport offsets and scale to convert window mouse coordinates into native scene
  ;   coordinates.
  (define (logical-mouse-coordinates widget event content-height)
    (define-values (width height) (send widget get-client-size))
    (define-values (scale ox oy) (viewport width height content-height))
    (values (/ (- (send event get-x) ox) scale) (/ (- (send event get-y) oy) scale)))

  ; input-canvas-mixin : (subclass?/c canvas%) -> (subclass?/c canvas%)
  ;   Keyboard and controller dispatch the same actions, from separate inputs.
  (define (input-canvas-mixin base%)
    ;; Keyboard and controller dispatch the same actions, from separate inputs.
    (class base%
      (super-new)
      (define/override (on-focus focused?)
        (unless focused?
          (christmas-reset-prefix! (christmas-activation-ref))
          (cond
            [(attract-active?) (player-input-consume! (input-ref))]
            [(highscore-scene?)
             (player-input-consume! (input-ref))
             (ensure-controller-paused! #f)]
            [else (player-input-clear-keys! (input-ref))])))
      (define/override (on-char event)
        (define released? (eq? (send event get-key-code) 'release))
        (define raw
          (if released?
              (send event get-key-release-code)
              (send event get-key-code)))
        (define key
          (if (char? raw)
              (char-downcase raw)
              raw))
        (cond
          [released? (player-input-release-key! (input-ref) key)]
          [(and (not (or (closed?-ref) (score-closing?-ref)))
                (player-input-press-key! (input-ref) key))
           (cond
             [(and (attract-active?) (not (player-input-focused? (input-ref))))
              (player-input-consume! (input-ref))]
             [(and (title-scene?)
                   (not (setup-ref))
                   (player-input-focused? (input-ref))
                   (scene-open?)
                   (not initial-ambient)
                   (not (capture-active?)))
              (case (christmas-key! (christmas-activation-ref)
                                    key
                                    (current-inexact-monotonic-milliseconds)
                                    #:modified? (or (send event get-control-down)
                                                    (send event get-meta-down)
                                                    (send event get-alt-down)))
                [(pass) (keyboard-action! key)]
                [(toggle) (toggle-christmas!)])]
             [else (keyboard-action! key)])]))
      (define/override (on-event event)
        (when (and (not (score-closing?-ref)) (send event button-down? 'left))
          (send this focus)
          (define-values (gx gy)
            (logical-mouse-coordinates this
                                       event
                                       (if (title-scene?)
                                           (title-content-height)
                                           scene-height)))
          (cond
            [(and (paused?-ref) (recovery-slot-ref))
             (define slot (recovery-seat-at (missing-match-slots) gx gy))
             (when slot
               (select-recovery-slot! slot))]
            [(and (title-scene?) (setup-ref))
             (define slot (setup-clear-at gx gy))
             (when slot
               (replace-setup! (player-setup-clear (setup-ref) slot))
               (consume-scene-input! 'player-setup-clear))]
            [(eq? (scene-click-action (scene-ref)) 'play) (start-selected-game! 'keyboard)]
            [(eq? (scene-click-action (scene-ref)) 'inspect)
             (define near
               (for/fold ([best #f]) ([slot (in-range 4)])
                 (define b (vector-ref (world-balls (simulation-ref)) slot))
                 (if b
                     (let ([distance (+ (sqr (- gx (+ (ball-screen-x b) 8)))
                                        (sqr (- gy (+ (ball-screen-y b) 5))))])
                       (if (and (< distance (* 22 22)) (or (not best) (< distance (cdr best))))
                           (cons slot distance)
                           best))
                     best)))
             (when near
               (select-ball! (car near)))])))))

  ; raster-input-canvas% : (subclass?/c canvas%)
  ;   Raster canvas with the game's keyboard, focus and mouse event handling mixed in.
  (define raster-input-canvas% (input-canvas-mixin canvas%))

  ; gpu-input-canvas% : (subclass?/c gpu-canvas%)
  ;   GPU canvas with the same game input handling as the raster canvas.
  (define gpu-input-canvas% (input-canvas-mixin gpu-canvas%))

  ; open-game-window! : -> void?
  ;   Creates the top-level frame and its selected GPU or raster canvas, wiring rendering, input and
  ;   error callbacks.
  (define (open-game-window!)
    (set! window
          (new window%
               [label (window-title)]
               [style
                (if (eq? (system-type 'os) 'macosx)
                    '(fullscreen-button)
                    '())]
               [width 980]
               [height 660]))
    (set! view
          (if (gpu?-ref)
              (new gpu-input-canvas%
                   [parent window]
                   [backend backend]
                   [render render-gpu]
                   [on-error render-error]
                   [background 'black]
                   [min-width 320]
                   [min-height 200])
              (new raster-input-canvas%
                   [parent window]
                   [style '(no-autoclear)]
                   [min-width 320]
                   [min-height 200]
                   [paint-callback paint-raster]))))

  ; window-ref : -> (or/c #f (is-a?/c frame%))
  ;   Returns the top-level game frame.
  (define (window-ref)
    window)

  ; view-ref : -> (or/c #f (is-a?/c canvas%))
  ;   Returns the game canvas receiving input events and frame requests.
  (define (view-ref)
    view)

  (game-window open-game-window! view-ref window-ref))
