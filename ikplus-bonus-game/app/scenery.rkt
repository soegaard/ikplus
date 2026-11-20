#lang racket

;;; Application / Scenery Models and Service Adapter

;; Owns the courtyard animation models used across scenes and adapts each scene's service context to
;; their shared scheduler. make-scenery-controller returns operations over background, ambient, water,
;; foam and scheduler state, with independent visibility and animation settings.
;;
;; Normal gameplay passes the owner's incremented master byte, original mode and border gate through
;; service-context. Reference captures and forced previews have separate update paths so they can
;; inspect selected animations without normal random scheduling. The scenery-visible flag controls
;; drawing independently of whether animation is enabled.
;;
;; scenery-service-step! advances the appropriate models, reset-scenery! rebuilds their seeded initial
;; state, and set-background-animations! synchronizes the setting with diagnostics/presentation.
;; preview-worm! and preview-retail-leaf-eater! prepare reproducible diagnostic scenes; model
;; accessors supply the shared scenery painters.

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

(provide make-scenery-controller
         (struct-out scenery-controller))

(struct scenery-controller
        (toggle-scenery! ambient-state-ref
                         background-animations?-ref
                         background-state-ref
                         foam-state-ref
                         preview-retail-leaf-eater!
                         preview-worm!
                         reset-scenery!
                         scenery-service-step!
                         scenery-state-ref
                         scenery?-ref
                         scenery?-set!
                         set-background-animations!
                         water-state-ref)
  #:transparent)
;; toggle-scenery! : (-> void?)
;;   Toggles the courtyard background and requests a new frame without changing animation state.
;; ambient-state-ref : (-> ambient-world?)
;;   Returns the active bird, fish, spider, crawler or Pac-Man animation.
;; background-animations?-ref : (-> boolean?)
;;   Returns the flag enabling scenery animation updates.
;; background-state-ref : (-> background-world?)
;;   Returns the falling leaves, grounded leaves and periscope animation.
;; foam-state-ref : (-> foam-world?)
;;   Returns the eight foam streams whose masks produce shoreline patches.
;; preview-retail-leaf-eater! : (-> void?)
;;   Places a leaf pile and starts crawler site 3 with background animation enabled.
;; preview-worm! : (-> void?)
;;   Forces the diagnostic worm animation and refreshes the displayed scene.
;; reset-scenery! : (-> void?)
;;   Recreates leaves, creatures, water, foam and their shared scheduler from the default seeds.
;; scenery-service-step! : (->* () ((or/c #f service-context?)) void?)
;;   Adapts the active scene's master counter to scenery service, using separate update paths for
;;   captures and forced previews.
;; scenery-state-ref : (-> scenery-world?)
;;   Returns the scheduler selecting and advancing one original scenery event at a time.
;; scenery?-ref : (-> boolean?)
;;   Returns the flag enabling the courtyard background image.
;; scenery?-set! : (-> boolean? void?)
;;   Replaces the flag enabling the courtyard background image.
;; set-background-animations! : (-> boolean? void?)
;;   Changes the scenery-animation flag and synchronizes its diagnostics checkbox and frame.
;; water-state-ref : (-> water-world?)
;;   Returns the row phases and wave deltas used by the sun reflection and shoreline.

; make-scenery-controller : #:initial-ambient (or/c #f 'fish 'spider 'crawler 'leaf-eater 'bird
;     'pacman) #:background-animation-control-ref (-> (or/c #f (is-a?/c check-box%)))
;     #:bomb-practice-ref (-> (or/c #f bomb-session?)) #:bomb-scene? (-> boolean?) #:bonus-scene? (->
;     boolean?) #:capture-active? (-> (or/c #f (vectorof (or/c #f captured-periscope-frame?
;     captured-ambient-frame?)) (is-a?/c timer%))) #:practice-bomb? (-> boolean?) #:practice-bonus?
;     (-> boolean?) #:refresh-labels! (-> void?) #:request-frame! (-> void?) #:session-ref (-> (or/c
;     #f bonus-session?)) #:trace-state-ref (-> (or/c #f tracer?)) -> scenery-controller?
;   Creates independently seeded scenery models and their service, visibility and preview operations.
(define (make-scenery-controller #:initial-ambient initial-ambient
                                 #:background-animation-control-ref background-animation-control-ref
                                 #:bomb-practice-ref bomb-practice-ref
                                 #:bomb-scene? bomb-scene?
                                 #:bonus-scene? bonus-scene?
                                 #:capture-active? capture-active?
                                 #:practice-bomb? practice-bomb?
                                 #:practice-bonus? practice-bonus?
                                 #:refresh-labels! refresh-labels!
                                 #:request-frame! request-frame!
                                 #:session-ref session-ref
                                 #:trace-state-ref trace-state-ref)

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
    (define mode
      (cond
        [(bomb-scene?) 7]
        [(bonus-scene?) 5]
        [else 1]))
    (define master
      (bitwise-and #xff
                   (add1 (cond
                           [(practice-bomb?) (bomb-session-master (bomb-practice-ref))]
                           [(practice-bonus?) (bonus-session-tick (session-ref))]
                           [else (scenery-world-tick scenery-state)]))))
    (define actual (or context (service-context master mode #f)))
    (if (or (capture-active?) initial-ambient)
        (begin
          (water-step! water-state (service-context-master actual))
          (foam-step! foam-state water-state (service-context-master actual))
          (when initial-ambient
            (if (eq? initial-ambient 'leaf-eater)
                (background-step! background-state)
                (ambient-step-active! ambient-state
                                      (add1 (ambient-world-tick ambient-state))
                                      (service-context-master actual)
                                      (vector-ref (water-world-phases water-state) 17)))))
        (scenery-service! scenery-state
                          actual
                          water-state
                          foam-state
                          #:trace (and (trace-state-ref)
                                       (lambda (kind detail)
                                         (define at (current-inexact-milliseconds))
                                         (trace-gui-span! (trace-state-ref) kind at at detail))))))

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
    (when (background-animation-control-ref)
      (send (background-animation-control-ref) set-value background-animations?))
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
  (define (background-state-ref)
    background-state)

  ; ambient-state-ref : -> ambient-world?
  ;   Returns the active bird, fish, spider, crawler or Pac-Man animation.
  (define (ambient-state-ref)
    ambient-state)

  ; water-state-ref : -> water-world?
  ;   Returns the row phases and wave deltas used by the sun reflection and shoreline.
  (define (water-state-ref)
    water-state)

  ; foam-state-ref : -> foam-world?
  ;   Returns the eight foam streams whose masks produce shoreline patches.
  (define (foam-state-ref)
    foam-state)

  ; scenery-state-ref : -> scenery-world?
  ;   Returns the scheduler selecting and advancing one original scenery event at a time.
  (define (scenery-state-ref)
    scenery-state)

  ; scenery?-ref : -> boolean?
  ;   Returns the flag enabling the courtyard background image.
  (define (scenery?-ref)
    scenery?)

  ; scenery?-set! : boolean? -> void?
  ;   Replaces the flag enabling the courtyard background image.
  (define (scenery?-set! value)
    (set! scenery? value))

  ; background-animations?-ref : -> boolean?
  ;   Returns the flag enabling scenery animation updates.
  (define (background-animations?-ref)
    background-animations?)

  ; toggle-scenery! : -> void?
  ;   Toggles the courtyard background and requests a new frame without changing animation state.
  (define (toggle-scenery!)
    (set! scenery? (not scenery?))
    (request-frame!))

  (scenery-controller toggle-scenery!
                      ambient-state-ref
                      background-animations?-ref
                      background-state-ref
                      foam-state-ref
                      preview-retail-leaf-eater!
                      preview-worm!
                      reset-scenery!
                      scenery-service-step!
                      scenery-state-ref
                      scenery?-ref
                      scenery?-set!
                      set-background-animations!
                      water-state-ref))
