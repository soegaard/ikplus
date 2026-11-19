#lang racket

;;; Application / Christmas Activation and Presentation

;; Connects the XMAS key sequence and launch preference to seasonal models, drawing assets and the
;; music source. The exported theme@ unit supplies theme^ and owns the activation matcher, decorative
;; clock/state and lazily created Christmas renderer.
;;
;; Theme state is separate from gameplay random streams and physics. visible-christmas suppresses
;; seasonal drawing during reference captures and forced scenery previews, keeping their pixels
;; comparable with the original assets. Title height includes additional music-credit rows only when
;; the seasonal presentation requires them.
;;
;; toggle-christmas! loads artwork on demand, changes the theme and audio playlist and refreshes
;; tracing/presentation. christmas-tick exposes decorative time from the snapshot, and
;; title-content-height selects the presentation extent. State/resource accessors connect input,
;; service, rendering and shutdown to the same theme owner.

(require "../christmas/activation.rkt"
         "../christmas/render.rkt"
         "../christmas/state.rkt"
         "../audio/effects-engine.rkt")
(require racket/unit
         "../graphics/geometry.rkt"
         "interfaces.rkt"
         "state-link.rkt")

(provide theme@)

; theme@ : unit?
;   Manages Christmas activation, decorative resources and the shared weather clock.
(define-unit theme@
  (import configuration^ audio^ captures^ diagnostics^ presenter^ trace^)
  (export theme^)

  ; effects : syntax
  ;   Shared access to the audio engine that sends music and sound-effect commands to its worker.
  (define-state-link effects effects-ref effects-set!)

  ; sounds? : syntax
  ;   Shared access to the flag enabling audible sound effects.
  (define-state-link sounds? sounds?-ref sounds?-set!)

  ; christmas : christmas-state?
  ;   The Christmas-mode activation state and decorative animation clock.
  (define christmas (make-christmas-state initial-christmas?))

  ; christmas-activation : christmas-activation?
  ;   The keyboard sequence matcher for the XMAS easter egg.
  (define christmas-activation (make-christmas-activation))

  ; christmas-art : (or/c #f christmas-renderer?)
  ;   The optional cached snow, Santa-hat, tree-light and bauble drawing resources.
  (define christmas-art (and initial-christmas? (make-christmas-renderer)))

  ; visible-christmas : -> (or/c #f christmas-renderer?)
  ;   Returns seasonal drawing resources only when the mode is enabled and no capture/forced-ambient
  ;   preview suppresses them.
  (define (visible-christmas)
    (and (christmas-state-enabled? christmas) (not initial-ambient)
         (not (capture-active?)) christmas-art))

  ; title-content-height : -> exact-positive-integer?
  ;   Selects the title height with or without the extra Christmas music-credit rows.
  (define (title-content-height)
    (if (visible-christmas) christmas-title-height title-height))

  ; christmas-tick : -> exact-nonnegative-integer?
  ;   Reads the current decorative weather time from a theme snapshot.
  (define (christmas-tick)
    (christmas-view-weather-tick (christmas-snapshot christmas)))

  ; toggle-christmas! : -> void?
  ;   Lazily loads seasonal artwork, toggles the theme and music source, and refreshes tracing and
  ;   presentation.
  (define (toggle-christmas!)
    (define enable? (not (christmas-state-enabled? christmas)))
    (with-handlers ([exn:fail? (lambda (e) (eprintf "IK+ Christmas artwork: ~a\n"
                                                    (exn-message e)))])
      (when (and enable? (not christmas-art))
        (set! christmas-art (make-christmas-renderer)))
      (christmas-set-enabled! christmas enable?)
      (effects-set-christmas! effects enable?)
      (trace-input! 'christmas-toggle (list enable? sounds?))
      (refresh-labels!)
      (request-frame!)))

  ; christmas-ref : -> christmas-state?
  ;   Returns the Christmas-mode activation state and decorative animation clock.
  (define (christmas-ref) christmas)

  ; christmas-set! : christmas-state? -> void?
  ;   Replaces the Christmas-mode activation state and decorative animation clock.
  (define (christmas-set! value) (set! christmas value))

  ; christmas-activation-ref : -> christmas-activation?
  ;   Returns the keyboard sequence matcher for the XMAS easter egg.
  (define (christmas-activation-ref) christmas-activation)

  ; christmas-activation-set! : christmas-activation? -> void?
  ;   Replaces the keyboard sequence matcher for the XMAS easter egg.
  (define (christmas-activation-set! value) (set! christmas-activation value))

  ; christmas-art-ref : -> (or/c #f christmas-renderer?)
  ;   Returns the optional cached snow, Santa-hat, tree-light and bauble drawing resources.
  (define (christmas-art-ref) christmas-art)

  ; christmas-art-set! : (or/c #f christmas-renderer?) -> void?
  ;   Replaces the optional cached snow, Santa-hat, tree-light and bauble drawing resources.
  (define (christmas-art-set! value) (set! christmas-art value)))
