#lang racket

;;; Application / Christmas Activation and Presentation

;; Connects the XMAS key sequence and launch preference to seasonal models, drawing assets and the
;; music source. make-theme-controller creates private activation-matcher and decorative state, and
;; returns operations that manage the lazily created Christmas renderer.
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
(require "../graphics/geometry.rkt")

(provide make-theme-controller
         (struct-out theme-controller))

(struct theme-controller
        (christmas-activation-ref christmas-art-ref
                                  christmas-ref
                                  christmas-tick
                                  title-content-height
                                  toggle-christmas!
                                  visible-christmas)
  #:transparent)
;; christmas-activation-ref : (-> christmas-activation?)
;;   Returns the keyboard sequence matcher for the XMAS easter egg.
;; christmas-art-ref : (-> (or/c #f christmas-renderer?))
;;   Returns the optional cached snow, Santa-hat, tree-light and bauble drawing resources.
;; christmas-ref : (-> christmas-state?)
;;   Returns the Christmas-mode activation state and decorative animation clock.
;; christmas-tick : (-> exact-nonnegative-integer?)
;;   Reads the current decorative weather time from a theme snapshot.
;; title-content-height : (-> exact-positive-integer?)
;;   Selects the title height with or without the extra Christmas music-credit rows.
;; toggle-christmas! : (-> void?)
;;   Lazily loads seasonal artwork, toggles the theme and music source, and refreshes tracing and
;;   presentation.
;; visible-christmas : (-> (or/c #f christmas-renderer?))
;;   Returns seasonal drawing resources only when the mode is enabled and no capture/forced-ambient
;;   preview suppresses them.

; make-theme-controller : #:initial-ambient (or/c #f 'fish 'spider 'crawler 'leaf-eater 'bird 'pacman)
;     #:initial-christmas? boolean? #:capture-active? (-> (or/c #f (vectorof (or/c #f
;     captured-periscope-frame? captured-ambient-frame?)) (is-a?/c timer%))) #:effects-ref (->
;     effects-engine?) #:refresh-labels! (-> void?) #:request-frame! (-> void?) #:sounds?-ref (->
;     boolean?) #:trace-input! (->* (symbol? any/c) ((or/c #f real?) (or/c #f real?) #:code (or/c #f
;     (integer-in 0 31)) #:codes (or/c #f (vectorof (integer-in 0 31))) #:slot (or/c #f (integer-in 0
;     2)) #:device (or/c #f exact-positive-integer?)) void?) -> theme-controller?
;   Creates seasonal state and activation handling; decorative art is loaded when requested.
(define (make-theme-controller #:initial-ambient initial-ambient
                               #:initial-christmas? initial-christmas?
                               #:capture-active? capture-active?
                               #:effects-ref effects-ref
                               #:refresh-labels! refresh-labels!
                               #:request-frame! request-frame!
                               #:sounds?-ref sounds?-ref
                               #:trace-input! trace-input!)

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
    (and (christmas-state-enabled? christmas)
         (not initial-ambient)
         (not (capture-active?))
         christmas-art))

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
    (with-handlers ([exn:fail? (lambda (e) (eprintf "IK+ Christmas artwork: ~a\n" (exn-message e)))])
      (when (and enable? (not christmas-art))
        (set! christmas-art (make-christmas-renderer)))
      (christmas-set-enabled! christmas enable?)
      (effects-set-christmas! (effects-ref) enable?)
      (trace-input! 'christmas-toggle (list enable? (sounds?-ref)))
      (refresh-labels!)
      (request-frame!)))

  ; christmas-ref : -> christmas-state?
  ;   Returns the Christmas-mode activation state and decorative animation clock.
  (define (christmas-ref)
    christmas)

  ; christmas-activation-ref : -> christmas-activation?
  ;   Returns the keyboard sequence matcher for the XMAS easter egg.
  (define (christmas-activation-ref)
    christmas-activation)

  ; christmas-art-ref : -> (or/c #f christmas-renderer?)
  ;   Returns the optional cached snow, Santa-hat, tree-light and bauble drawing resources.
  (define (christmas-art-ref)
    christmas-art)

  (theme-controller christmas-activation-ref
                    christmas-art-ref
                    christmas-ref
                    christmas-tick
                    title-content-height
                    toggle-christmas!
                    visible-christmas))
