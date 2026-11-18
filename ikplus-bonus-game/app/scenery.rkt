#lang racket

;;; App / Scenery
;; Adapts scenery service contexts, previews and scene resets to the application.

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
;   Owns scenery state and callbacks for one application instance.
(define-unit scenery@
  (import configuration^ captures^ diagnostics^ presenter^ scenes^ trace^)
  (export scenery^)

  ; background-animation-control : syntax
  ;   Reads and writes background animation control through its owning component; introduces no
  ;   copied state.
  (define-state-link background-animation-control background-animation-control-ref
    background-animation-control-set!)

  ; bomb-practice : syntax
  ;   Reads and writes bomb practice through its owning component; introduces no copied state.
  (define-state-link bomb-practice bomb-practice-ref bomb-practice-set!)

  ; session : syntax
  ;   Reads and writes session through its owning component; introduces no copied state.
  (define-state-link session session-ref session-set!)

  ; trace-state : syntax
  ;   Reads and writes trace state through its owning component; introduces no copied state.
  (define-state-link trace-state trace-state-ref trace-state-set!)

  ; background-state : any/c
  ;   Holds background state for the operations in this module.
  (define background-state (make-background-world #:seed #x1988))

  ; ambient-state : any/c
  ;   Holds ambient state for the operations in this module.
  (define ambient-state (make-ambient-world #:seed #x1992))

  ; water-state : any/c
  ;   Holds water state for the operations in this module.
  (define water-state (make-water-world))

  ; foam-state : any/c
  ;   Holds foam state for the operations in this module.
  (define foam-state (make-foam-world #:seed #x18f44))

  ; scenery-state : any/c
  ;   Holds scenery state for the operations in this module.
  (define scenery-state (make-scenery-world background-state ambient-state))

  ; scenery? : any/c
  ;   Initializes scenery before this component begins servicing events.
  (define scenery? #t)

  ; background-animations? : any/c
  ;   Initializes background animations before this component begins servicing events.
  (define background-animations? #t)

  ; scenery-service-step! : [any/c] -> any/c
  ;   Applies scenery service step to the supplied mutable state.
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
  ;   Resets scenery in the component-owned state.
  (define (reset-scenery!)
    (set! background-state (make-background-world #:seed #x1988))
    (set! ambient-state (make-ambient-world #:seed #x1992))
    (set! water-state (make-water-world))
    (set! foam-state (make-foam-world #:seed #x18f44))
    (set! scenery-state (make-scenery-world background-state ambient-state)))

  ; set-background-animations! : boolean? -> any/c
  ;   Updates background animations in the supplied mutable state.
  (define (set-background-animations! enabled?)
    (set! background-animations? enabled?)
    (when background-animation-control
      (send background-animation-control set-value background-animations?))
    (refresh-labels!)
    (request-frame!))

  ; preview-worm! : -> any/c
  ;   Applies preview worm to the component-owned state.
  (define (preview-worm!)
    (background-force-worm! background-state)
    (refresh-labels!)
    (request-frame!))

  ; preview-retail-leaf-eater! : -> any/c
  ;   Applies preview retail leaf eater to the component-owned state.
  (define (preview-retail-leaf-eater!)
    (background-force-leaf-pile! background-state)
    (ambient-force-crawler! ambient-state 3)
    (set-background-animations! #t)
    (refresh-labels!)
    (request-frame!))

  ; background-state-ref : -> any/c
  ;   Reads the current background state from this component.
  (define (background-state-ref) background-state)

  ; background-state-set! : any/c -> void?
  ;   Replaces this component’s background state with the supplied value.
  (define (background-state-set! value) (set! background-state value))

  ; ambient-state-ref : -> any/c
  ;   Reads the current ambient state from this component.
  (define (ambient-state-ref) ambient-state)

  ; ambient-state-set! : any/c -> void?
  ;   Replaces this component’s ambient state with the supplied value.
  (define (ambient-state-set! value) (set! ambient-state value))

  ; water-state-ref : -> any/c
  ;   Reads the current water state from this component.
  (define (water-state-ref) water-state)

  ; water-state-set! : any/c -> void?
  ;   Replaces this component’s water state with the supplied value.
  (define (water-state-set! value) (set! water-state value))

  ; foam-state-ref : -> any/c
  ;   Reads the current foam state from this component.
  (define (foam-state-ref) foam-state)

  ; foam-state-set! : any/c -> void?
  ;   Replaces this component’s foam state with the supplied value.
  (define (foam-state-set! value) (set! foam-state value))

  ; scenery-state-ref : -> any/c
  ;   Reads the current scenery state from this component.
  (define (scenery-state-ref) scenery-state)

  ; scenery-state-set! : any/c -> void?
  ;   Replaces this component’s scenery state with the supplied value.
  (define (scenery-state-set! value) (set! scenery-state value))

  ; scenery?-ref : -> any/c
  ;   Reads the current scenery from this component.
  (define (scenery?-ref) scenery?)

  ; scenery?-set! : any/c -> void?
  ;   Replaces this component’s scenery with the supplied value.
  (define (scenery?-set! value) (set! scenery? value))

  ; background-animations?-ref : -> any/c
  ;   Reads the current background animations from this component.
  (define (background-animations?-ref) background-animations?)

  ; background-animations?-set! : any/c -> void?
  ;   Replaces this component’s background animations with the supplied value.
  (define (background-animations?-set! value) (set! background-animations? value)))
