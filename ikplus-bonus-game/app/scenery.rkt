#lang racket

;;; Application / Scenery Models and Service Adapter

;; Owns the courtyard animation models used across scenes and adapts each scene's service context to
;; their shared scheduler. The exported scenery@ unit supplies scenery^ with background, ambient,
;; water, foam and scheduler state plus visibility/animation settings.
;;
;; Normal gameplay passes the owner's incremented master byte, original mode and border gate through
;; service-context. Reference captures and forced previews have separate update paths so they can
;; inspect selected animations without normal random scheduling. The scenery-visible flag controls
;; drawing independently of whether animation is enabled.
;;
;; scenery-service-step! advances the appropriate models, reset-scenery! rebuilds their seeded
;; initial state, and set-background-animations! synchronizes the setting with
;; diagnostics/presentation. preview-worm! and preview-retail-leaf-eater! prepare reproducible
;; diagnostic scenes; model accessors supply the shared scenery painters.

(require racket/class
         "../game/service-context.rkt"
         "../diagnostics/event-trace.rkt"
         "../bonus/bomb/session.rkt"
         "../scenery/background.rkt"
         "../scenery/ambient.rkt"
         "../scenery/foam.rkt"
         "../scenery/water.rkt"
         "../scenery/session.rkt"
         "../bonus/ball/session.rkt")
(require racket/unit
         "interfaces.rkt"
         "state-link.rkt")

(provide scenery@)

; scenery@ : unit?
;   Owns courtyard animation models and services the shared scenery-event scheduler.
(define-unit scenery@
  (import configuration^ captures^ diagnostics^ presenter^ scenes^ trace^)
  (export scenery^)

  ; background-animation-control : syntax
  ;   Shared access to the diagnostics checkbox enabling animated scenery.
  (define-state-link background-animation-control background-animation-control-ref
    background-animation-control-set!)

  ; bomb-practice : syntax
  ;   Shared access to the standalone bomb session used outside campaign progression.
  (define-state-link bomb-practice bomb-practice-ref bomb-practice-set!)

  ; session : syntax
  ;   Shared access to the installed ball bonus session, from practice or campaign progression.
  (define-state-link session session-ref session-set!)

  ; trace-state : syntax
  ;   Shared access to the active GUI event-timing recorder.
  (define-state-link trace-state trace-state-ref trace-state-set!)

  ; background-state : background-world?
  ;   The falling leaves, grounded leaves and periscope animation.
  (define background-state (make-background-world #:seed #x1988))

  ; ambient-state : ambient-world?
  ;   The active bird, fish, spider, crawler or Pac-Man animation.
  (define ambient-state (make-ambient-world #:seed #x1992))

  ; water-state : water-world?
  ;   The row phases and wave deltas used by the sun reflection and shoreline.
  (define water-state (make-water-world))

  ; foam-state : foam-world?
  ;   The eight foam streams whose masks produce shoreline patches.
  (define foam-state (make-foam-world #:seed #x18f44))

  ; scenery-state : scenery-world?
  ;   The scheduler selecting and advancing one original scenery event at a time.
  (define scenery-state (make-scenery-world background-state ambient-state))

  ; scenery? : boolean?
  ;   The flag enabling the courtyard background image.
  (define scenery? #t)

  ; background-animations? : boolean?
  ;   The flag enabling scenery animation updates.
  (define background-animations? #t)

  ; scenery-service-step! : [(or/c #f service-context?)] -> void?
  ;   Adapts the active scene's master counter to scenery service, using separate update paths for
  ;   captures and forced previews.
  (define (scenery-service-step! [context #f])
    (define mode (cond [(bomb-scene?) 7] [(bonus-scene?) 5] [else 1]))
    (define master
      (bitwise-and #xff
                   (add1 (cond [(practice-bomb?) (bomb-session-master bomb-practice)]
                               [(practice-bonus?) (bonus-session-tick session)]
                               [else (scenery-world-tick scenery-state)]))))
    (define actual (or context (service-context master mode #f)))
    (if (or (capture-active?) initial-ambient)
        (begin (water-step! water-state (service-context-master actual))
               (foam-step! foam-state water-state (service-context-master actual))
               (when initial-ambient
                 (if (eq? initial-ambient 'leaf-eater)
                     (background-step! background-state)
                     (ambient-step-active! ambient-state
                                           (add1 (ambient-world-tick ambient-state))
                                           (service-context-master actual)
                                           (vector-ref (water-world-phases water-state) 17)))))
        (scenery-service! scenery-state actual water-state foam-state
                          #:trace (and trace-state
                                       (lambda (kind detail)
                                         (define at (current-inexact-milliseconds))
                                         (trace-gui-span! trace-state kind at at detail))))))

  ; reset-scenery! : -> void?
  ;   Recreates leaves, creatures, water, foam and their shared scheduler from the default seeds.
  (define (reset-scenery!)
    (set! background-state (make-background-world #:seed #x1988))
    (set! ambient-state (make-ambient-world #:seed #x1992))
    (set! water-state (make-water-world))
    (set! foam-state (make-foam-world #:seed #x18f44))
    (set! scenery-state (make-scenery-world background-state ambient-state)))

  ; set-background-animations! : boolean? -> void?
  ;   Changes the scenery-animation flag and synchronizes its diagnostics checkbox and frame.
  (define (set-background-animations! enabled?)
    (set! background-animations? enabled?)
    (when background-animation-control
      (send background-animation-control set-value background-animations?))
    (refresh-labels!)
    (request-frame!))

  ; preview-worm! : -> void?
  ;   Forces the diagnostic worm animation and refreshes the displayed scene.
  (define (preview-worm!)
    (background-force-worm! background-state)
    (refresh-labels!)
    (request-frame!))

  ; preview-retail-leaf-eater! : -> void?
  ;   Places a leaf pile and starts crawler site 3 with background animation enabled.
  (define (preview-retail-leaf-eater!)
    (background-force-leaf-pile! background-state)
    (ambient-force-crawler! ambient-state 3)
    (set-background-animations! #t)
    (refresh-labels!)
    (request-frame!))

  ; background-state-ref : -> background-world?
  ;   Returns the falling leaves, grounded leaves and periscope animation.
  (define (background-state-ref) background-state)

  ; background-state-set! : background-world? -> void?
  ;   Replaces the falling leaves, grounded leaves and periscope animation.
  (define (background-state-set! value) (set! background-state value))

  ; ambient-state-ref : -> ambient-world?
  ;   Returns the active bird, fish, spider, crawler or Pac-Man animation.
  (define (ambient-state-ref) ambient-state)

  ; ambient-state-set! : ambient-world? -> void?
  ;   Replaces the active bird, fish, spider, crawler or Pac-Man animation.
  (define (ambient-state-set! value) (set! ambient-state value))

  ; water-state-ref : -> water-world?
  ;   Returns the row phases and wave deltas used by the sun reflection and shoreline.
  (define (water-state-ref) water-state)

  ; water-state-set! : water-world? -> void?
  ;   Replaces the row phases and wave deltas used by the sun reflection and shoreline.
  (define (water-state-set! value) (set! water-state value))

  ; foam-state-ref : -> foam-world?
  ;   Returns the eight foam streams whose masks produce shoreline patches.
  (define (foam-state-ref) foam-state)

  ; foam-state-set! : foam-world? -> void?
  ;   Replaces the eight foam streams whose masks produce shoreline patches.
  (define (foam-state-set! value) (set! foam-state value))

  ; scenery-state-ref : -> scenery-world?
  ;   Returns the scheduler selecting and advancing one original scenery event at a time.
  (define (scenery-state-ref) scenery-state)

  ; scenery-state-set! : scenery-world? -> void?
  ;   Replaces the scheduler selecting and advancing one original scenery event at a time.
  (define (scenery-state-set! value) (set! scenery-state value))

  ; scenery?-ref : -> boolean?
  ;   Returns the flag enabling the courtyard background image.
  (define (scenery?-ref) scenery?)

  ; scenery?-set! : boolean? -> void?
  ;   Replaces the flag enabling the courtyard background image.
  (define (scenery?-set! value) (set! scenery? value))

  ; background-animations?-ref : -> boolean?
  ;   Returns the flag enabling scenery animation updates.
  (define (background-animations?-ref) background-animations?)

  ; background-animations?-set! : boolean? -> void?
  ;   Replaces the flag enabling scenery animation updates.
  (define (background-animations?-set! value) (set! background-animations? value)))
