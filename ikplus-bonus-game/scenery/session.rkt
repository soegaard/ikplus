#lang racket/base

;;; Scenery / Single-Event Production Scheduler

;; Selects and services the original courtyard events, keeping one production animation slot shared
;; between creatures, leaves, visitors and periscopes. Water and foam continue alongside that slot.
;;
;; scenery-world tracks event code 0..7, deferred initialization, location/art parameters, request
;; flags, random draw count and cycling crawler/visitor indices. service-context supplies the owner's
;; incremented master byte, game mode and score-border gate. Bonus modes and an active border block
;; new selection while requests remain pending. Request priority precedes random selection; even
;; failed timing gates consume the original preliminary random draw. Selecting and initializing an
;; event occur on separate services.
;;
;; make-scenery-world links background/ambient models and entropy. scenery-service! updates water,
;; foam, active events and crawler leaf erasure. scenery-request! latches supported requests;
;; scenery-force-preview! bypasses normal scene selection for diagnostics. scenery-cancel-event!
;; stops animation and hides retained leaves without random draws, and scenery-visible-grounded
;; supplies surviving presentation marks.

(require "ambient.rkt" "background.rkt"
         "water.rkt" "foam.rkt"
         "../game/service-context.rkt")

(provide make-scenery-world scenery-service! scenery-request! scenery-force-preview!
         scenery-cancel-event!
         scenery-visible-grounded
         (struct-out scenery-world))

;; One event owns the production animation slot. The old animation modules
;; remain as isolated capture/showcase drivers and supply their art views.
(struct scenery-world (background ambient tick seed supplied draws event initialized?
                                  location bank crawler-cursor visitor-path requests hidden-leaves
                                  blocked-reported?)
  #:mutable #:transparent)
;; background : background-world?
;;   Leaf and periscope animations driven by the shared scenery scheduler.
;; ambient : ambient-world?
;;   Creature and Pac-Man animations driven by the shared scenery scheduler.
;; tick : exact-integer?
;;   Eight-bit scenery service counter; wraps after 255 and gates new random events.
;; seed : exact-integer?
;;   Private random-generator state used only when no external random source is supplied.
;; supplied : (or/c #f (-> exact-integer?))
;;   Optional procedure returning random values from the game's shared entropy stream.
;; draws : exact-integer?
;;   Number of random draws consumed, including draws discarded by the original timing gates.
;; event : exact-integer?
;;   Active event code: 0 idle, 1 bird, 2 spider, 3 crawler, 4 fish, 5 leaf, 6 visitor, 7 periscope.
;; initialized? : boolean?
;;   #t after the selected event's animation has been created; selection and initialization occur on
;;   separate updates.
;; location : exact-integer?
;;   Starting-site index passed to the selected basic creature animation.
;; bank : exact-integer?
;;   Bird-art offset in multiples of forty, selected from the original random byte.
;; crawler-cursor : exact-integer?
;;   Next crawler site, cycling through indices 0 through 7.
;; visitor-path : exact-integer?
;;   Next Pac-Man path, cycling through indices 0 through 3 after completed traversals.
;; requests : (vectorof boolean?)
;;   Pending request flags in visitor, periscope, fish, bird order.
;; hidden-leaves : (hash/c grounded-leaf? boolean?)
;;   Weak identity set of landed leaves hidden after an event cancellation.
;; blocked-reported? : boolean?
;;   Suppresses repeated trace messages while a pending request remains blocked by the scene.

;; $19C74: the low four bits of a random byte select one of these sixteen bytes.
;; Values are event IDs: 5 leaf, 6 Pac-Man visitor, 7 periscope. Repeated IDs weight
;; the choice (13 leaf, 1 visitor, 2 periscope); selection gates still apply separately.
;; The original bytes and their provenance remain in assets/scenery/manifest.json
;; for offline validation. The runtime uses only this immutable vector.

; extended : (vectorof (integer-in 5 7))
;   Sixteen event IDs from $19C74, indexed by the random byte's low nibble.
(define extended '#(5 5 5 5 5 5 5 5 6 5 5 5 7 7 5 5))

; make-scenery-world : background-world? ambient-world? [#:seed exact-integer?] [#:random-source (or/c
;     #f (-> exact-integer?))] -> scenery-world?
;   Links the creature and background models to a new idle scheduler with empty request flags.
(define (make-scenery-world background ambient #:seed [seed #x1988]
                            #:random-source [supplied #f])
  (scenery-world background ambient 0 seed supplied 0 0 #f 0 0 0 0
                 (make-vector 4 #f) (make-weak-hasheq) #f))

; scenery-visible-grounded : scenery-world? -> (listof grounded-leaf?)
;   Returns landed leaves except those hidden when scenery was cancelled.
(define (scenery-visible-grounded s)
  (filter (lambda (leaf) (not (hash-ref (scenery-world-hidden-leaves s) leaf #f)))
          (background-world-grounded (scenery-world-background s))))

; draw! : scenery-world? -> byte?
;   Consumes and counts one random byte, using the external source when present.
(define (draw! s)
  (set-scenery-world-draws! s (add1 (scenery-world-draws s)))
  (define supplied (scenery-world-supplied s))
  (if supplied
      (bitwise-and (supplied) #xff)
      (let ([next (bitwise-and #x7fffffff
                               (+ (* 1103515245 (scenery-world-seed s)) 12345))])
        (set-scenery-world-seed! s next)
        (bitwise-and #xff (arithmetic-shift next -16)))))

; request-index : (or/c 'visitor 'periscope 'fish 'bird) -> (integer-in 0 3)
;   Maps a request kind to its flag slot, rejecting unsupported kinds.
(define (request-index kind)
  (case kind [(visitor) 0] [(periscope) 1] [(fish) 2] [(bird) 3]
    [else (raise-argument-error 'scenery-request! "visitor, periscope, fish, or bird" kind)]))

; requested? : scenery-world? (or/c 'visitor 'periscope 'fish 'bird) -> boolean?
;   Reports whether the named scenery request is pending.
(define (requested? s kind) (vector-ref (scenery-world-requests s) (request-index kind)))

; clear-request! : scenery-world? (or/c 'visitor 'periscope 'fish 'bird) -> void?
;   Clears the flag for the named scenery request.
(define (clear-request! s kind)
  (vector-set! (scenery-world-requests s) (request-index kind) #f))

; scenery-request! : scenery-world? (or/c 'visitor 'periscope 'fish 'bird) -> void?
;   Latches a request for a visitor, periscope, fish or bird until the scheduler can handle it.
(define (scenery-request! s kind)
  (vector-set! (scenery-world-requests s) (request-index kind) #t))

; scenery-force-preview! : scenery-world? (or/c 'bird 'spider 'crawler 'fish 'visitor) -> void?
;   Diagnostics can display one event even in ball practice (mode 5).
(define (scenery-force-preview! s kind)
  ;; Diagnostics can display one event even in ball practice (mode 5).
  ;; This is an explicit preview, not an ordinary gated scheduler request.
  (set-ambient-world-event! (scenery-world-ambient s) #f)
  (set-background-world-flying! (scenery-world-background s) '())
  (set-background-world-periscope! (scenery-world-background s) #f)
  (case kind
    [(bird) (basic! s (bitwise-and (draw! s) 7))]
    [(spider) (basic! s (+ 8 (bitwise-and (draw! s) 7)))]
    [(crawler) (basic! s (+ 16 (bitwise-and (draw! s) 7)))]
    [(fish) (basic! s #x18)]
    [(visitor) (select! s 6)]
    [else (raise-argument-error 'scenery-force-preview!
                                "bird, spider, crawler, fish, or visitor" kind)]))

; select! : scenery-world? (integer-in 0 7) [exact-nonnegative-integer?] [exact-nonnegative-integer?]
;     -> void?
;   Records an event code, site and art bank, deferring animation initialization to the next service.
(define (select! s event [location 0] [bank 0])
  (set-scenery-world-event! s event)
  (set-scenery-world-location! s location)
  (set-scenery-world-bank! s bank)
  (set-scenery-world-initialized?! s #f))

; basic! : scenery-world? byte? -> void?
;   Decodes a basic creature choice, cycles crawler sites and draws the bird-art bank.
(define (basic! s choice)
  (define group (arithmetic-shift (bitwise-and choice #x1f) -3))
  (define location (bitwise-and choice 7))
  (when (= group 2)
    (set! location (bitwise-and (scenery-world-crawler-cursor s) 7))
    (set-scenery-world-crawler-cursor! s (bitwise-and 7 (add1 (scenery-world-crawler-cursor s)))))
  (define sample (draw! s))
  (define bank (if (bitwise-bit-set? sample 6) 0 (* 40 (bitwise-and sample 3))))
  (select! s (add1 group) location bank))

; select-next! : scenery-world? service-context? -> void?
;   Honors pending requests before the retail random selection gates; bonus modes and the score border
;   block new events.
(define (select-next! s context)
  (cond
    [(or (memv (service-context-mode context) '(5 7))
         (service-context-border-enabled? context)) (void)]
    [(requested? s 'visitor) (clear-request! s 'visitor) (select! s 6)]
    [(requested? s 'periscope) (clear-request! s 'periscope) (select! s 7)]
    [(requested? s 'fish) (basic! s #x18)]
    [(requested? s 'bird) (basic! s (bitwise-and (draw! s) 7))]
    [else
     (draw! s) ; Source consumes this byte even when the tick gate fails.
     (when (zero? (bitwise-and (scenery-world-tick s) #xfd))
       (define decision (draw! s))
       (if (< decision #x80)
           (basic! s (bitwise-and decision #x1f))
           (select! s (vector-ref extended (bitwise-and (draw! s) 15)))))]))

; initialize! : scenery-world? -> void?
;   Creates the selected animation and consumes its required random parameters once.
(define (initialize! s)
  (define event (scenery-world-event s))
  (define bg (scenery-world-background s))
  (define ambient (scenery-world-ambient s))
  (case event
    [(1) (ambient-start-basic! ambient 'bird (scenery-world-location s) (scenery-world-bank s))]
    [(2) (ambient-start-basic! ambient 'spider (scenery-world-location s) (scenery-world-bank s))]
    [(3) (ambient-start-basic! ambient 'crawler (scenery-world-location s) (scenery-world-bank s))]
    [(4)
     (clear-request! s 'fish)
     (ambient-start-basic! ambient 'fish (scenery-world-location s) (scenery-world-bank s)
                           #:fish-first (draw! s) #:fish-second (draw! s))]
    [(5) (background-start-leaf! bg (bitwise-and (arithmetic-shift (draw! s) -1) 15))]
    [(6) (ambient-start-visitor! ambient (scenery-world-visitor-path s))]
    [(7)
     (define script (bitwise-and (draw! s) 7))
     (define position (arithmetic-shift (bitwise-and (draw! s) #xe) -1))
     (background-start-periscope! bg script position)])
  (set-scenery-world-initialized?! s #t))

; advance! : scenery-world? byte? water-world? -> void?
;   Initializes if necessary, advances the selected animation and releases the scenery slot on
;   completion.
(define (advance! s master water)
  (unless (scenery-world-initialized? s) (initialize! s))
  (define event (scenery-world-event s))
  (define tick (scenery-world-tick s))
  (define bg (scenery-world-background s))
  (define ambient (scenery-world-ambient s))
  (case event
    [(1 2 3 4 6)
     (ambient-step-active! ambient tick master (vector-ref (water-world-phases water) 17))
     (unless (ambient-world-event ambient)
       (when (= event 1) (clear-request! s 'bird))
       (when (= event 6)
         (set-scenery-world-visitor-path! s (bitwise-and 3 (add1 (scenery-world-visitor-path s)))))
       (set-scenery-world-event! s 0))]
    [(5 7)
     (background-step-active! bg tick master (lambda () (draw! s)))
     (when (if (= event 5)
               (null? (background-world-flying bg))
               (not (background-periscope-frame bg)))
       (set-scenery-world-event! s 0))]))

; scenery-service! : scenery-world? service-context? water-world? foam-world? [#:trace (or/c #f (->
;     symbol? (listof exact-nonnegative-integer?) any/c))] -> void?
;   Updates water, foam and the scenery slot, erases crawler trails and optionally reports scheduler
;   transitions.
(define (scenery-service! s context water foam #:trace [trace #f])
  (define before-event (scenery-world-event s))
  (define before-initialized? (scenery-world-initialized? s))
  (define blocked?
    (and (zero? before-event)
         (or (memv (service-context-mode context) '(5 7))
             (service-context-border-enabled? context))
         (for/or ([request (in-vector (scenery-world-requests s))]) request)))
  (define previous (ambient-current-view (scenery-world-ambient s)))
  (when (and (= (scenery-world-event s) 3) previous
             (eq? (ambient-view-kind previous) 'crawler))
    (background-erase-crawler-trail! (scenery-world-background s)
                                     (ambient-view-x previous) (ambient-view-y previous)))
  (water-step! water (service-context-master context))
  (foam-step! foam water (service-context-master context))
  (set-scenery-world-tick! s (bitwise-and #xff (add1 (scenery-world-tick s))))
  (if (zero? (scenery-world-event s))
      (select-next! s context)
      (advance! s (service-context-master context) water))
  (define report-blocked? (and blocked? (not (scenery-world-blocked-reported? s))))
  (set-scenery-world-blocked-reported?! s (and blocked? #t))
  (when trace
    (define event (scenery-world-event s))
    (define detail (list (scenery-world-tick s) (service-context-master context)
                         (service-context-mode context) event (scenery-world-draws s)))
    (cond [report-blocked? (trace 'scenery-blocked detail)]
          [(and (zero? before-event) (positive? event)) (trace 'scenery-selected detail)]
          [(and (positive? before-event) (zero? event)) (trace 'scenery-completed detail)]
          [(and (positive? before-event) (not before-initialized?)
                (scenery-world-initialized? s)) (trace 'scenery-initialized detail)]))
  (void))

; scenery-cancel-event! : scenery-world? -> void?
;   Stops the active creature, leaf or periscope and hides already-landed leaves without consuming
;   random draws.
(define (scenery-cancel-event! s)
  (for ([leaf (in-list (background-world-grounded (scenery-world-background s)))])
    (hash-set! (scenery-world-hidden-leaves s) leaf #t))
  (set-scenery-world-event! s 0)
  (set-scenery-world-initialized?! s #f)
  (set-ambient-world-event! (scenery-world-ambient s) #f)
  (set-background-world-flying! (scenery-world-background s) '())
  (set-background-world-periscope! (scenery-world-background s) #f))
