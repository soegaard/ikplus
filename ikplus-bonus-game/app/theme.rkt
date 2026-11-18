#lang racket

;;; App / Theme
;; Coordinates XMAS activation, seasonal assets and title/scene presentation.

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
;   Owns theme state and callbacks for one application instance.
(define-unit theme@
  (import configuration^ audio^ captures^ diagnostics^ presenter^ trace^)
  (export theme^)

  ; effects : syntax
  ;   Reads and writes effects through its owning component; introduces no copied state.
  (define-state-link effects effects-ref effects-set!)

  ; sounds? : syntax
  ;   Reads and writes sounds through its owning component; introduces no copied state.
  (define-state-link sounds? sounds?-ref sounds?-set!)

  ; christmas : any/c
  ;   Holds christmas for the operations in this module.
  (define christmas (make-christmas-state initial-christmas?))

  ; christmas-activation : any/c
  ;   Holds christmas activation for the operations in this module.
  (define christmas-activation (make-christmas-activation))

  ; christmas-art : any/c
  ;   Holds christmas art for the operations in this module.
  (define christmas-art (and initial-christmas? (make-christmas-renderer)))

  ; visible-christmas : -> any/c
  ;   Returns visible christmas for the supplied state or lookup arguments.
  (define (visible-christmas)
    (and (christmas-state-enabled? christmas) (not initial-ambient)
         (not (capture-active?)) christmas-art))

  ; title-content-height : -> any/c
  ;   Returns title content height for the supplied state or lookup arguments.
  (define (title-content-height)
    (if (visible-christmas) christmas-title-height title-height))

  ; christmas-tick : -> any/c
  ;   Returns christmas tick for the supplied state or lookup arguments.
  (define (christmas-tick)
    (christmas-view-weather-tick (christmas-snapshot christmas)))

  ; toggle-christmas! : -> any/c
  ;   Toggles christmas in the component-owned state.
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

  ; christmas-ref : -> any/c
  ;   Reads the current christmas from this component.
  (define (christmas-ref) christmas)

  ; christmas-set! : any/c -> void?
  ;   Replaces this component’s christmas with the supplied value.
  (define (christmas-set! value) (set! christmas value))

  ; christmas-activation-ref : -> any/c
  ;   Reads the current christmas activation from this component.
  (define (christmas-activation-ref) christmas-activation)

  ; christmas-activation-set! : any/c -> void?
  ;   Replaces this component’s christmas activation with the supplied value.
  (define (christmas-activation-set! value) (set! christmas-activation value))

  ; christmas-art-ref : -> any/c
  ;   Reads the current christmas art from this component.
  (define (christmas-art-ref) christmas-art)

  ; christmas-art-set! : any/c -> void?
  ;   Replaces this component’s christmas art with the supplied value.
  (define (christmas-art-set! value) (set! christmas-art value)))
