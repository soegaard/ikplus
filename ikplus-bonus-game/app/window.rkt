#lang racket

;;; Application / Native Frame and Input Canvas

;; Creates the Racket GUI frame and selected raster or GPU canvas, wiring native events into
;; application services. The exported window@ unit implements window^ and owns the frame/view
;; references for one launch.
;;
;; A shared canvas mixin handles keyboard, focus and mouse events for both rendering backends.
;; Held-key updates and fresh scene commands use the same application input dispatcher as
;; controllers. Mouse positions are converted from window coordinates through the centered viewport
;; and backing scale into logical scene pixels; setup, title and ball-inspection clicks then use
;; those coordinates.
;;
;; open-game-window! constructs the frame/canvas and connects paint, render-error, activation and
;; close callbacks. Frame close delegates to lifecycle cleanup, and focus changes feed the input
;; safety gates. Getter/setter pairs expose the owned window objects to the linked units.

(require "../input/scene-actions.rkt")
(require racket/class
         racket/gui/base
         skia/gpu-gui
         "../christmas/activation.rkt"
         "../input/players.rkt"
         "../title/player-setup.rkt"
         "../title/player-setup-render.rkt"
         "../bonus/ball/world.rkt")
(require racket/unit
         "../graphics/viewport.rkt"
         "../graphics/geometry.rkt"
         "interfaces.rkt"
         "state-link.rkt")

(provide window@)

; window@ : unit?
;   Builds the native game frame and input canvas and connects their callbacks to application
;   services.
(define-unit window@
  (import configuration^ captures^ diagnostics^ input^ lifecycle^ pause^ presenter^ scenes^
          scores^ theme^)
  (export window^)

  ; christmas-activation : syntax
  ;   Shared access to the keyboard sequence matcher for the XMAS easter egg.
  (define-state-link christmas-activation christmas-activation-ref christmas-activation-set!)

  ; closed? : syntax
  ;   Shared access to the flag preventing callbacks from using resources after window shutdown.
  (define-state-link closed? closed?-ref closed?-set!)

  ; gpu? : syntax
  ;   Shared access to the flag selecting GPU presentation instead of raster presentation.
  (define-state-link gpu? gpu?-ref gpu?-set!)

  ; input : syntax
  ;   Shared access to the held keyboard controls and input-edge state for the local player.
  (define-state-link input input-ref input-set!)

  ; paused? : syntax
  ;   Shared access to the application freeze flag checked before simulation updates.
  (define-state-link paused? paused?-ref paused?-set!)

  ; recovery-slot : syntax
  ;   Shared access to the human fighter slot waiting for a replacement input device, or #f.
  (define-state-link recovery-slot recovery-slot-ref recovery-slot-set!)

  ; scene : syntax
  ;   Shared access to the active presentation selector, such as title, fight, bonus, bomb or
  ;   highscores.
  (define-state-link scene scene-ref scene-set!)

  ; score-closing? : syntax
  ;   Shared access to the flag holding window shutdown until the high-score store has finished
  ;   saving.
  (define-state-link score-closing? score-closing?-ref score-closing?-set!)

  ; selected-slot : syntax
  ;   Shared access to the ball slot inspected by the diagnostics overlay.
  (define-state-link selected-slot selected-slot-ref selected-slot-set!)

  ; setup : syntax
  ;   Shared access to the pre-match assignment screen for joining human players.
  (define-state-link setup setup-ref setup-set!)

  ; simulation : syntax
  ;   Shared access to the ball physics world belonging to the installed bonus session.
  (define-state-link simulation simulation-ref simulation-set!)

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
          (christmas-reset-prefix! christmas-activation)
          (cond [(attract-active?) (player-input-consume! input)]
                [(highscore-scene?) (player-input-consume! input) (ensure-controller-paused! #f)]
                [else (player-input-clear-keys! input)])))
      (define/override (on-char event)
        (define released? (eq? (send event get-key-code) 'release))
        (define raw (if released?
                        (send event get-key-release-code)
                        (send event get-key-code)))
        (define key (if (char? raw) (char-downcase raw) raw))
        (cond
          [released? (player-input-release-key! input key)]
          [(and (not (or closed? score-closing?)) (player-input-press-key! input key))
           (cond
             [(and (attract-active?) (not (player-input-focused? input)))
              (player-input-consume! input)]
             [(and (title-scene?) (not setup) (player-input-focused? input)
                   (scene-open?) (not initial-ambient) (not (capture-active?)))
              (case (christmas-key! christmas-activation key
                                    (current-inexact-monotonic-milliseconds)
                                    #:modified? (or (send event get-control-down)
                                                    (send event get-meta-down)
                                                    (send event get-alt-down)))
                [(pass) (keyboard-action! key)]
                [(toggle) (toggle-christmas!)])]
             [else (keyboard-action! key)])]))
      (define/override (on-event event)
        (when (and (not score-closing?) (send event button-down? 'left))
          (send this focus)
          (define-values (gx gy)
            (logical-mouse-coordinates this event
                                       (if (title-scene?) (title-content-height) scene-height)))
          (cond
            [(and paused? recovery-slot)
             (define slot (recovery-seat-at (missing-match-slots) gx gy))
             (when slot (select-recovery-slot! slot))]
            [(and (title-scene?) setup)
             (define slot (setup-clear-at gx gy))
             (when slot
               (replace-setup! (player-setup-clear setup slot))
               (consume-scene-input! 'player-setup-clear))]
            [(eq? (scene-click-action scene) 'play) (start-selected-game! 'keyboard)]
            [(eq? (scene-click-action scene) 'inspect)
             (define near
               (for/fold ([best #f]) ([slot (in-range 4)])
                 (define b (vector-ref (world-balls simulation) slot))
                 (if b
                     (let ([distance (+ (sqr (- gx (+ (ball-screen-x b) 8)))
                                        (sqr (- gy (+ (ball-screen-y b) 5))))])
                       (if (and (< distance (* 22 22))
                                (or (not best) (< distance (cdr best))))
                           (cons slot distance) best))
                     best)))
             (when near
               (set! selected-slot (car near))
               (refresh-labels!)
               (request-frame!))])))))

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
    (set! window (new window%
                      [label (window-title)]
                      [style (if (eq? (system-type 'os) 'macosx) '(fullscreen-button) '())]
                      [width 980] [height 660]))
    (set! view
          (if gpu?
              (new gpu-input-canvas%
                   [parent window] [backend backend] [render render-gpu]
                   [on-error render-error] [background 'black]
                   [min-width 320] [min-height 200])
              (new raster-input-canvas%
                   [parent window] [style '(no-autoclear)]
                   [min-width 320] [min-height 200]
                   [paint-callback paint-raster]))))

  ; window-ref : -> (or/c #f (is-a?/c frame%))
  ;   Returns the top-level game frame.
  (define (window-ref) window)

  ; window-set! : (or/c #f (is-a?/c frame%)) -> void?
  ;   Replaces the top-level game frame.
  (define (window-set! value) (set! window value))

  ; view-ref : -> (or/c #f (is-a?/c canvas%))
  ;   Returns the game canvas receiving input events and frame requests.
  (define (view-ref) view)

  ; view-set! : (or/c #f (is-a?/c canvas%)) -> void?
  ;   Replaces the game canvas receiving input events and frame requests.
  (define (view-set! value) (set! view value)))
