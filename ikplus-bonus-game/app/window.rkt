#lang racket

;;; App / Window
;; Creates the native game window and connects its keyboard, focus and close callbacks.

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
;   Owns window state and callbacks for one application instance.
(define-unit window@
  (import configuration^ captures^ diagnostics^ input^ lifecycle^ pause^ presenter^ scenes^
          scores^ theme^)
  (export window^)

  ; christmas-activation : syntax
  ;   Reads and writes christmas activation through its owning component; introduces no copied
  ;   state.
  (define-state-link christmas-activation christmas-activation-ref christmas-activation-set!)

  ; closed? : syntax
  ;   Reads and writes closed through its owning component; introduces no copied state.
  (define-state-link closed? closed?-ref closed?-set!)

  ; gpu? : syntax
  ;   Reads and writes gpu through its owning component; introduces no copied state.
  (define-state-link gpu? gpu?-ref gpu?-set!)

  ; input : syntax
  ;   Reads and writes input through its owning component; introduces no copied state.
  (define-state-link input input-ref input-set!)

  ; paused? : syntax
  ;   Reads and writes paused through its owning component; introduces no copied state.
  (define-state-link paused? paused?-ref paused?-set!)

  ; recovery-slot : syntax
  ;   Reads and writes recovery slot through its owning component; introduces no copied state.
  (define-state-link recovery-slot recovery-slot-ref recovery-slot-set!)

  ; scene : syntax
  ;   Reads and writes scene through its owning component; introduces no copied state.
  (define-state-link scene scene-ref scene-set!)

  ; score-closing? : syntax
  ;   Reads and writes score closing through its owning component; introduces no copied state.
  (define-state-link score-closing? score-closing?-ref score-closing?-set!)

  ; selected-slot : syntax
  ;   Reads and writes selected slot through its owning component; introduces no copied state.
  (define-state-link selected-slot selected-slot-ref selected-slot-set!)

  ; setup : syntax
  ;   Reads and writes setup through its owning component; introduces no copied state.
  (define-state-link setup setup-ref setup-set!)

  ; simulation : syntax
  ;   Reads and writes simulation through its owning component; introduces no copied state.
  (define-state-link simulation simulation-ref simulation-set!)

  ; view : any/c
  ;   Initializes view before this component begins servicing events.
  (define view #f)

  ; window : any/c
  ;   Initializes window before this component begins servicing events.
  (define window #f)

  ; window% : any/c
  ;   Holds window% for the operations in this module.
  (define window%
    (class frame%
      (super-new)
      (define/override (on-activate active?)
        (super on-activate active?)
        (note-game-activation! active?))
      (define/augment (on-close) (close-window!))))

  ; logical-mouse-coordinates : any/c any/c any/c -> (values number? number?)
  ;   Returns logical mouse coordinates for the supplied state or lookup arguments.
  (define (logical-mouse-coordinates widget event content-height)
    (define-values (width height) (send widget get-client-size))
    (define-values (scale ox oy) (viewport width height content-height))
    (values (/ (- (send event get-x) ox) scale) (/ (- (send event get-y) oy) scale)))

  ; input-canvas-mixin : any/c -> any/c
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

  ; raster-input-canvas% : any/c
  ;   Holds raster input canvas% for the operations in this module.
  (define raster-input-canvas% (input-canvas-mixin canvas%))

  ; gpu-input-canvas% : any/c
  ;   Holds gpu input canvas% for the operations in this module.
  (define gpu-input-canvas% (input-canvas-mixin gpu-canvas%))

  ; open-game-window! : -> void?
  ;   Applies open game window to the component-owned state.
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

  ; window-ref : -> any/c
  ;   Reads the current window from this component.
  (define (window-ref) window)

  ; window-set! : any/c -> void?
  ;   Replaces this component’s window with the supplied value.
  (define (window-set! value) (set! window value))

  ; view-ref : -> any/c
  ;   Reads the current view from this component.
  (define (view-ref) view)

  ; view-set! : any/c -> void?
  ;   Replaces this component’s view with the supplied value.
  (define (view-set! value) (set! view value)))
