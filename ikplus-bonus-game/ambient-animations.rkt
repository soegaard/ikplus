#lang racket/base

;; IK+ Amiga type-1 bird, type-2 spider, type-3 tiny crawler, type-4 fish,
;; and type-6 Pac-Man cameo.
;; Production timing and selection are owned by scenery/session.rkt.
;; The capture/showcase driver below remains separate from that schedule.

(require racket/vector "scenery/bank.rkt")

(provide make-ambient-world
         ambient-step!
         ambient-step-active! ambient-start-basic! ambient-start-visitor!
         ambient-force-fish!
         ambient-force-spider!
         ambient-force-crawler!
         ambient-force-bird!
         ambient-force-pacman!
         ambient-current-view
         ambient-source-rect
         ambient-spider-thread
         make-ambient-showcase
         make-leaf-crawler-showcase
         make-bird-showcase
         make-pacman-showcase
         ambient-showcase-step!
         ambient-showcase-views
         (struct-out ambient-world)
         (struct-out ambient-view))

(struct ambient-world (tick seed event fish-tick) #:mutable #:transparent)
(struct ambient-event (kind location frame substep delay cycle direction x y
                           repeats descending? paint? source-timed?)
  #:mutable #:transparent)
(struct ambient-view (kind location frame cycle direction x y) #:transparent)
(struct ambient-showcase (fish-left fish-right spiders crawlers birds pacmans) #:transparent)

;; $199D4, $199E4, $199F4.
(define fish-start-x (scenery-table 'FishStartXPositions))
(define fish-start-y (scenery-table 'FishStartYPositions))
(define fish-repeat-flags (scenery-table 'FishRepeatCounts))

;; $19376/19396 entries 8..15, $1936E frame limits, $193B6 pixel bit.
(define spider-start-x (vector-copy (scenery-table 'SceneryCandidateX) 8 16))
(define spider-start-y (vector-copy (scenery-table 'SceneryCandidateY) 8 16))
(define spider-frame-limits (scenery-table 'SpiderPhaseLimits))
(define spider-color-bit '#(0 1 1 1 0 0 0 0))

;; $19376/19396 entries 16..23 and $199CC crawl end points.
(define crawler-start-x (vector-copy (scenery-table 'SceneryCandidateX) 16 24))
(define crawler-start-y (vector-copy (scenery-table 'SceneryCandidateY) 16 24))
(define crawler-end-x (scenery-table 'CrawlerAnimationEndX))
;; Number of complete twelve-pose cycles per location. Each moves six
;; physical screen pixels (3 half-width units).
(define crawler-cycles '#(20 6 6 15 4 11 14 4))
;; Packed atlas slot offsets, with twelve poses per cycle.
(define crawler-prefixes '#(0 240 312 384 564 612 744 912))

;; $19376/$19396/$193B6 [0:8], $193D6 and $193DE: type-1 bird.
;; The four 5-row raster silhouettes live at $1944A; the phase is X & 3.
(define bird-start-x (scenery-table 'BirdInitialX))
(define bird-start-y (scenery-table 'BirdInitialY))
(define bird-color-bit (vector-copy (scenery-table 'SceneryCandidateColor) 0 8))
(define bird-left (scenery-table 'BirdTravelDirections))
(define bird-end-x (scenery-table 'BirdEndXPositions))

;; $19E68..$19E86: the PAC code also forces this $19ED8 type-6 event.
;; It traverses one phase, then advances a four-phase sequence for next time.
;; Full-pixel X, eight rows, ten original mouth/source frames at $19E88.
(define pacman-dx '#(1 -1 -1 1))
(define pacman-start-x (scenery-table 'PacmanStartXPositions))
(define pacman-end-x (scenery-table 'PacmanEndXPositions))
(define pacman-start-y (scenery-table 'PacmanYPositions))
(define pacman-prefixes '#(0 810 1620 1930))

(define (make-ambient-world #:seed [seed #x1992])
  (ambient-world 0 seed #f 0))

(define (ambient-rand! state limit)
  (define next (bitwise-and #x7fffffff
                            (+ (* 1103515245 (ambient-world-seed state)) 12345)))
  (set-ambient-world-seed! state next)
  (remainder (arithmetic-shift next -16) limit))

(define (ambient-force-fish! state [location #f] [direction #f])
  (define loc (if location location (ambient-rand! state 16)))
  (define dir (if direction direction (ambient-rand! state 2)))
  ;; $19A6A uses a random high-bits test: most, but not all, locations
  ;; repeat their twenty-pose water jump.
  (define loops (if (zero? (ambient-rand! state 4))
                    1 (add1 (vector-ref fish-repeat-flags loc))))
  (set-ambient-world-event!
   state (ambient-event 'fish loc 0 0 (+ 3 (ambient-rand! state 2))
                        0 dir (vector-ref fish-start-x loc)
                        (vector-ref fish-start-y loc) loops #t #t #f)))

(define (ambient-force-spider! state [location #f])
  (define loc (if location location (ambient-rand! state 8)))
  (set-ambient-world-event!
   state (ambient-event 'spider loc 0 0 4 0 0
                        (vector-ref spider-start-x loc)
                        (vector-ref spider-start-y loc) 1 #t #t #f)))

(define (ambient-force-crawler! state [location #f])
  (define loc (if location location (ambient-rand! state 8)))
  (set-ambient-world-event!
   state (ambient-event 'crawler loc 0 0 4 0 0
                        (vector-ref crawler-start-x loc)
                        (vector-ref crawler-start-y loc) 1 #t #t #f)))

(define (ambient-force-bird! state [location #f] [variant #f])
  (define loc (if location location (ambient-rand! state 8)))
  (define wing (if variant variant (ambient-rand! state 4)))
  ;; Store the original 0/40/80/120 silhouette choice in `cycle`. There is
  ;; no repeating jump; the wing phase follows the low two X counter bits.
  (set-ambient-world-event!
   state (ambient-event 'bird loc 0 0 4 wing (vector-ref bird-left loc)
                        (vector-ref bird-start-x loc)
                        (vector-ref bird-start-y loc) 1 #t #t #f)))

(define (ambient-force-pacman! state [phase #f])
  (define loc (if phase phase (ambient-rand! state 4)))
  (set-ambient-world-event!
   state (ambient-event 'pacman loc 0 0 2 loc
                        (vector-ref pacman-dx loc)
                        (vector-ref pacman-start-x loc)
                        (vector-ref pacman-start-y loc) 1 #t #t #f)))

(define (ambient-start-basic! state kind location bank
                              #:fish-first [first 0] #:fish-second [second 0])
  (case kind
    [(bird) (ambient-force-bird! state location (quotient bank 40))]
    [(spider) (ambient-force-spider! state location)]
    [(crawler) (ambient-force-crawler! state location)]
    [(fish)
     (define site (bitwise-and second 15))
     (define repeats (if (zero? (bitwise-and second #xc0)) 0
                         (vector-ref fish-repeat-flags site)))
     (set-ambient-world-event!
      state (ambient-event 'fish site 0 (ambient-world-fish-tick state)
                           (+ 3 (bitwise-and first 1)) 0
                           (if (bitwise-bit-set? second 5) 1 0)
                           (vector-ref fish-start-x site) (vector-ref fish-start-y site)
                           (add1 repeats) #t #t #t))]
    [else (raise-argument-error 'ambient-start-basic! "basic scenery kind" kind)]))

(define (ambient-start-visitor! state path)
  (ambient-force-pacman! state path))

(define (advance-fish! state event)
  ;; $19A7A..$19B14: pose advances every three or four ticks. At pose six
  ;; the fish travels four half-width units; each repeat shifts another
  ;; eight half-width units in the same direction.
  (set-ambient-event-paint?! event #t)
  (set-ambient-event-substep! event (add1 (ambient-event-substep event)))
  (set-ambient-world-fish-tick! state (ambient-event-substep event))
  (when (>= (ambient-event-substep event) (ambient-event-delay event))
    (set-ambient-event-substep! event 0)
    (set-ambient-world-fish-tick! state 0)
    (set-ambient-event-frame! event (add1 (ambient-event-frame event)))
    (let ([sign (if (zero? (ambient-event-direction event)) -1 1)])
      (cond
        [(>= (ambient-event-frame event) 20)
         (when (ambient-event-source-timed? event)
           (set-ambient-event-paint?! event #f))
         (if (>= (add1 (ambient-event-cycle event)) (ambient-event-repeats event))
             (set-ambient-world-event! state #f)
             (begin
               (set-ambient-event-cycle! event (add1 (ambient-event-cycle event)))
               (set-ambient-event-frame! event 0)
               (set-ambient-event-x! event (+ (ambient-event-x event) (* 8 sign)))))]
        [(= (ambient-event-frame event) 6)
         (set-ambient-event-x! event (+ (ambient-event-x event) (* 4 sign)))]))))

(define (advance-spider! state event master water-phase)
  ;; $196A2..$19720: pose evolves every fourth retail tick and reverses
  ;; at the location-specific endpoint. Retail game-mode flags may pause or
  ;; reverse earlier; those bonus/gameplay decisions are not simulated here.
  (when (zero? (bitwise-and (ambient-world-tick state) 3))
    (if (and master (< (bitwise-and master #xc0) 64))
        (when (< water-phase 15)
          (set-ambient-event-descending?! event (not (ambient-event-descending? event))))
        (let ([next (+ (ambient-event-frame event)
                       (if (ambient-event-descending? event) 1 -1))])
          (cond
            [(negative? next) (set-ambient-world-event! state #f)]
            [else
             (set-ambient-event-frame! event next)
             (when (>= next (vector-ref spider-frame-limits
                                          (ambient-event-location event)))
               (set-ambient-event-descending?! event #f))])))))

(define (advance-crawler! state event)
  ;; $1992C..$19976: the 12-pose sprite advances once per four retail
  ;; ticks and the X counter advances +3 after a complete pose loop.
  (when (zero? (bitwise-and (ambient-world-tick state) 3))
    (define frame (add1 (ambient-event-frame event)))
    (if (= frame 12)
        (begin
          (set-ambient-event-cycle! event (add1 (ambient-event-cycle event)))
          (set-ambient-event-x! event (+ (ambient-event-x event) 3))
          (set-ambient-event-frame! event 0))
        (set-ambient-event-frame! event frame))
    (when (>= (ambient-event-x event)
              (vector-ref crawler-end-x (ambient-event-location event)))
      (set-ambient-world-event! state #f))))

(define (advance-bird! state event)
  ;; $193E6..$19448: only when master phase & 3 = 0, move one half-width
  ;; counter unit left or right. $193DE terminates before drawing endpoint.
  (when (zero? (bitwise-and (ambient-world-tick state) 3))
    (define next (+ (ambient-event-x event)
                    (if (zero? (ambient-event-direction event)) 1 -1)))
    (if (= next (vector-ref bird-end-x (ambient-event-location event)))
        (set-ambient-world-event! state #f)
        (begin
          (set-ambient-event-x! event next)
          (set-ambient-event-frame! event (bitwise-and next 3))))))

(define (advance-pacman! state event master)
  ;; $19F30..$19F9E: mouth index and X both advance on every other tick.
  ;; On reaching the phase endpoint, the retail routine ends this event;
  ;; $1891A selects the following phase on the next activation.
  (when (zero? (bitwise-and (or master (ambient-world-tick state)) 1))
    (define next (+ (ambient-event-x event)
                    (ambient-event-direction event)))
    (if (= next (vector-ref pacman-end-x (ambient-event-location event)))
        (set-ambient-world-event! state #f)
        (begin
          (set-ambient-event-x! event next)
          (set-ambient-event-frame!
           event (modulo (add1 (ambient-event-frame event)) 10))))))

(define (advance-active-event! state [master #f] [water-phase 16])
  (let ([event (ambient-world-event state)])
    (when event
      (case (ambient-event-kind event)
        [(pacman) (advance-pacman! state event master)]
        [(bird) (advance-bird! state event)]
        [(fish) (advance-fish! state event)]
        [(spider) (advance-spider! state event master water-phase)]
        [(crawler) (advance-crawler! state event)])))
  (void))

(define (ambient-step-active! state scenery-tick master water-phase)
  (set-ambient-world-tick! state scenery-tick)
  (advance-active-event! state master water-phase))

(define (ambient-step! state)
  (set-ambient-world-tick! state (add1 (ambient-world-tick state)))
  (when (not (ambient-world-event state))
    ;; The authentic retail dispatcher suppresses such scenes during the
    ;; bonus game. This standalone optional showcase deliberately schedules
    ;; an occasional event so the archived background art remains visible.
    (when (= (modulo (ambient-world-tick state) 157) 1)
      (case (ambient-rand! state 5)
        [(0) (ambient-force-fish! state)]
        [(1) (ambient-force-spider! state)]
        [(2) (ambient-force-crawler! state)]
        [(3) (ambient-force-bird! state)]
        [(4) (ambient-force-pacman! state)])))
  (advance-active-event! state))

(define (make-ambient-showcase)
  ;; All 48 original combinations are independent. Unlike the normal random
  ;; dispatcher, an expired showcase event stays expired and never respawns.
  (define (group kind count [direction 0])
    (for/vector ([location (in-range count)])
      (define state (make-ambient-world #:seed (+ #x1992 location direction)))
      (case kind
        [(fish)
         (ambient-force-fish! state location direction)
         ;; Capture the maximum retail repeat count at every water site.
         (set-ambient-event-repeats!
          (ambient-world-event state)
          (add1 (vector-ref fish-repeat-flags location)))
         (set-ambient-event-delay! (ambient-world-event state) 4)]
        [(spider) (ambient-force-spider! state location)]
        [(crawler) (ambient-force-crawler! state location)])
      state))
  (ambient-showcase (group 'fish 16 0)
                    (group 'fish 16 1)
                    (group 'spider 8)
                    (group 'crawler 8)
                    #() #()))

(define (make-leaf-crawler-showcase)
  ;; Retail crawler sites 3 and 6 cross the landed-leaf strip at Y=108.
  ;; Sites 4 and 7 run above it, providing two negative controls.
  (ambient-showcase
   #() #() #()
   (for/vector ([location (in-vector '#(3 6 4 7))])
     (define state (make-ambient-world #:seed (+ #x1992 location)))
     (ambient-force-crawler! state location)
     state)
   #() #()))

(define (make-bird-showcase)
  ;; Each original site is shown in each of the four mask variants, while
  ;; the existing four-panel fish/spider/crawler capture stays unchanged.
  (ambient-showcase
   #() #() #() #()
   (for/vector ([variant (in-range 4)])
     (for/vector ([location (in-range 8)])
       (define state (make-ambient-world #:seed (+ #x1944a (* variant 8) location)))
       (ambient-force-bird! state location variant)
       state))
   #()))

(define (make-pacman-showcase)
  ;; Independently replay each of the four retail runs at 50 Hz, each in
  ;; its own diagnostic panel; inactive panels remain blank after ending.
  (ambient-showcase
   #() #() #() #() #()
   (for/vector ([phase (in-range 4)])
     (define state (make-ambient-world #:seed (+ #x19ed8 phase)))
     (ambient-force-pacman! state phase)
     (vector state))))

(define (ambient-showcase-groups showcase)
  (append (list (ambient-showcase-fish-left showcase)
                (ambient-showcase-fish-right showcase)
                (ambient-showcase-spiders showcase)
                (ambient-showcase-crawlers showcase))
          (vector->list (ambient-showcase-birds showcase))
          (vector->list (ambient-showcase-pacmans showcase))))

(define (ambient-showcase-step! showcase)
  (for ([group (in-list (ambient-showcase-groups showcase))])
    (for ([state (in-vector group)])
      (set-ambient-world-tick! state (add1 (ambient-world-tick state)))
      (advance-active-event! state)))
  (void))

(define (ambient-showcase-views showcase panel)
  (define group
    (case panel
      [(fish-left) (ambient-showcase-fish-left showcase)]
      [(fish-right) (ambient-showcase-fish-right showcase)]
      [(spider) (ambient-showcase-spiders showcase)]
      [(crawler) (ambient-showcase-crawlers showcase)]
      [(leaf-0) (vector (vector-ref (ambient-showcase-crawlers showcase) 0))]
      [(leaf-1) (vector (vector-ref (ambient-showcase-crawlers showcase) 1))]
      [(leaf-2) (vector (vector-ref (ambient-showcase-crawlers showcase) 2))]
      [(leaf-3) (vector (vector-ref (ambient-showcase-crawlers showcase) 3))]
      [(bird-0) (vector-ref (ambient-showcase-birds showcase) 0)]
      [(bird-1) (vector-ref (ambient-showcase-birds showcase) 1)]
      [(bird-2) (vector-ref (ambient-showcase-birds showcase) 2)]
      [(bird-3) (vector-ref (ambient-showcase-birds showcase) 3)]
      [(pacman-0) (vector-ref (ambient-showcase-pacmans showcase) 0)]
      [(pacman-1) (vector-ref (ambient-showcase-pacmans showcase) 1)]
      [(pacman-2) (vector-ref (ambient-showcase-pacmans showcase) 2)]
      [(pacman-3) (vector-ref (ambient-showcase-pacmans showcase) 3)]
      [else (raise-argument-error 'ambient-showcase-views
                                  "a fish, spider, crawler, bird or Pac-Man panel"
                                  panel)]))
  (for/list ([state (in-vector group)]
             #:when (ambient-current-view state))
    (ambient-current-view state)))

(define (ambient-current-view state)
  (define event (ambient-world-event state))
  (and event (ambient-event-paint? event)
       (ambient-view (ambient-event-kind event)
                     (ambient-event-location event)
                     (if (eq? (ambient-event-kind event) 'bird)
                         (ambient-event-x event)  ; bird pose is half-width X
                         (ambient-event-frame event))
                     (ambient-event-cycle event)
                     (ambient-event-direction event)
                     (case (ambient-event-kind event)
                       [(spider) (- (* 2 (ambient-event-x event)) 16)]
                       [(pacman) (- (ambient-event-x event) 32)]
                       [else (- (* 2 (ambient-event-x event)) 32)])
                     (case (ambient-event-kind event)
                       [(spider) (+ (ambient-event-y event)
                                    (max 0 (- (ambient-event-frame event) 6)))]
                       [else (ambient-event-y event)]))))

(define (ambient-source-rect view)
  (define loc (ambient-view-location view))
  (define frame (ambient-view-frame view))
  (define cycle (ambient-view-cycle view))
  (case (ambient-view-kind view)
    [(pacman)
     (let* ([phase cycle]
            [step (abs (- (+ (ambient-view-x view) 32)
                          (vector-ref pacman-start-x phase)))]
            [slot (+ (vector-ref pacman-prefixes phase)
                     (* step 10) frame)])
       (list (* 16 (modulo slot 20)) (+ 3707 (* 8 (quotient slot 20))) 16 8))]
    [(bird)
     (let ([slot (+ (* 179 (+ (* 4 loc) cycle)) frame)])
       (list (* 16 (modulo slot 20)) (+ 2272 (* 5 (quotient slot 20))) 16 5))]
    [(fish)
     (let ([slot (+ (* 20 (+ (* 4 (+ (* 2 loc)
                                   (ambient-view-direction view))) cycle)) frame)])
       (list (* 16 (modulo slot 20)) (* 15 (quotient slot 20)) 16 15))]
    [(crawler)
     (let ([slot (+ (vector-ref crawler-prefixes loc) (* cycle 12) frame)])
       (list (* 16 (modulo slot 20)) (+ 1920 (* 5 (quotient slot 20))) 16 5))]
    [(spider)
     (let ([slot (+ (* loc 40) frame)])
       (list (* 16 (modulo slot 20)) (+ 2160 (* 7 (quotient slot 20))) 16 7))]))

(define (ambient-spider-thread view)
  ;; $19790..$19806 draws seven scanlines in place. After pose 6, the
  ;; seven-row spider descends one pixel per pose, leaving the previous top
  ;; centre pixel (mask $1000) behind: an anchored one-pixel silk thread.
  ;; Our atlas covers only the current seven rows, so recreate those retained
  ;; pixels separately. Result: (x start-y end-y-exclusive palette-index).
  (and (eq? (ambient-view-kind view) 'spider)
       (> (ambient-view-frame view) 6)
       (let ([location (ambient-view-location view)])
         (list (+ (ambient-view-x view) 3)
               (vector-ref spider-start-y location)
               (ambient-view-y view)
               (vector-ref spider-color-bit location)))))

(module+ test
  (require rackunit)
  (define (run-until-end! state limit)
    (for ([_ (in-range limit)] #:break (not (ambient-world-event state)))
      (ambient-step! state)))
  (define a (make-ambient-world #:seed 13))
  (define b (make-ambient-world #:seed 13))
  (for ([_ (in-range 1000)]) (ambient-step! a) (ambient-step! b))
  (check-equal? a b)
  (ambient-force-fish! a 12 1)
  (check-equal? (ambient-view-x (ambient-current-view a)) 108)
  (check-equal? (ambient-source-rect (ambient-current-view a)) '(0 1500 16 15))
  (run-until-end! a 1000)
  (check-false (ambient-world-event a))
  (ambient-force-spider! a 0)
  (check-equal? (ambient-view-y (ambient-current-view a)) 42)
  (run-until-end! a 400)
  (check-false (ambient-world-event a))
  (ambient-force-crawler! a 0)
  (check-equal? (ambient-view-x (ambient-current-view a)) 0)
  (run-until-end! a 1000)
  (check-false (ambient-world-event a))
  (check-equal? (vector->list crawler-cycles)
                '(20 6 6 15 4 11 14 4))
  (define showcase (make-ambient-showcase))
  (check-equal? (length (ambient-showcase-views showcase 'fish-left)) 16)
  (check-equal? (length (ambient-showcase-views showcase 'fish-right)) 16)
  (check-equal? (length (ambient-showcase-views showcase 'spider)) 8)
  (check-equal? (length (ambient-showcase-views showcase 'crawler)) 8)
  (define birds (make-bird-showcase))
  (for ([panel '(bird-0 bird-1 bird-2 bird-3)])
    (check-equal? (length (ambient-showcase-views birds panel)) 8))
  (define flying (car (ambient-showcase-views birds 'bird-2)))
  (check-equal? (list (ambient-view-x flying) (ambient-view-y flying)
                      (ambient-view-cycle flying))
                '(-32 20 2))
  (check-equal? (ambient-source-rect flying) '(288 2357 16 5))
  (for ([_ (in-range 40)]) (ambient-showcase-step! birds))
  (define moved (car (ambient-showcase-views birds 'bird-2)))
  (check-equal? (list (ambient-view-frame moved) (ambient-view-x moved))
                '(10 -12))
  (define pacs (make-pacman-showcase))
  (for ([panel '(pacman-0 pacman-1 pacman-2 pacman-3)])
    (check-equal? (length (ambient-showcase-views pacs panel)) 1))
  (define pac0 (car (ambient-showcase-views pacs 'pacman-0)))
  (check-equal? (list (ambient-view-x pac0) (ambient-view-y pac0)
                      (ambient-view-frame pac0))
                '(-16 108 0))
  (check-equal? (ambient-source-rect pac0) '(0 3707 16 8))
  (for ([_ (in-range 20)]) (ambient-showcase-step! pacs))
  (define pac20 (car (ambient-showcase-views pacs 'pacman-0)))
  (check-equal? (list (ambient-view-x pac20) (ambient-view-frame pac20))
                '(-6 0))
  ;; All four phases stop before the retail terminal X would be drawn.
  ;; The first screen pose is at the original X-32, and each step takes
  ;; exactly two 50-Hz updates (including the first terminal step).
  (for ([phase (in-range 4)])
    (define solo (make-ambient-world #:seed 19))
    (ambient-force-pacman! solo phase)
    (check-equal? (ambient-view-x (ambient-current-view solo))
                  (- (vector-ref pacman-start-x phase) 32))
    (define duration
      (* 2 (abs (- (vector-ref pacman-end-x phase)
                   (vector-ref pacman-start-x phase)))))
    (for ([_ (in-range (sub1 duration))]) (ambient-step! solo))
    (check-equal? (ambient-view-x (ambient-current-view solo))
                  (- (vector-ref pacman-end-x phase)
                     (vector-ref pacman-dx phase) 32))
    (ambient-step! solo)
    (check-false (ambient-world-event solo)))
  ;; The atlas must be pre-masked at these *cumulative* retail X positions.
  ;; $19AFE adds 4 half-width units at pose 6 and $19AC0 adds 8 at
  ;; the end of each completed jump; neither replaces the earlier shift.
  (define fish-test (make-ambient-showcase))
  (define (check-fish-position panel location expected-cycle expected-pose expected-x)
    (define view
      (for/first ([v (in-list (ambient-showcase-views fish-test panel))]
                  #:when (= (ambient-view-location v) location))
        v))
    (check-not-false view)
    (check-equal? (list (ambient-view-cycle view)
                        (ambient-view-frame view)
                        (ambient-view-x view))
                  (list expected-cycle expected-pose expected-x)))
  (check-fish-position 'fish-left 8 0 0 212)
  (check-fish-position 'fish-right 12 0 0 108)
  (for ([_ (in-range 88)]) (ambient-showcase-step! fish-test))
  (check-fish-position 'fish-left 8 1 2 188)
  (check-fish-position 'fish-right 12 1 2 132)
  (for ([_ (in-range (- 160 88))]) (ambient-showcase-step! fish-test))
  (check-fish-position 'fish-right 12 2 0 156)
  (for ([_ (in-range (- 264 160))]) (ambient-showcase-step! fish-test))
  (check-fish-position 'fish-right 12 3 6 188)
  (define initial-spider (car (ambient-showcase-views showcase 'spider)))
  (check-false (ambient-spider-thread initial-spider))
  (for ([_ (in-range 28)]) (ambient-showcase-step! showcase))
  (define lowered-spider (car (ambient-showcase-views showcase 'spider)))
  (check-equal? (ambient-spider-thread lowered-spider)
                (list (+ (ambient-view-x lowered-spider) 3)
                      42 43 0))
  ;; The 1024-tick capture covers every crawler's longest 960-tick path.
  (for ([_ (in-range (- 1024 28))]) (ambient-showcase-step! showcase))
  (for ([panel '(fish-left fish-right spider crawler)])
    (check-equal? (ambient-showcase-views showcase panel) '()))
  (for ([_ (in-range (- 1024 40))]) (ambient-showcase-step! birds))
  (for ([panel '(bird-0 bird-1 bird-2 bird-3)])
    (check-equal? (ambient-showcase-views birds panel) '()))
  (for ([_ (in-range 180)]) (ambient-showcase-step! pacs))
  (for ([panel '(pacman-0 pacman-1 pacman-2 pacman-3)])
    (check-equal? (ambient-showcase-views pacs panel) '()))
  (define leaf-eaters (make-leaf-crawler-showcase))
  (for ([panel '(leaf-0 leaf-1 leaf-2 leaf-3)]
        [site '(3 6 4 7)])
    (check-equal? (map ambient-view-location
                       (ambient-showcase-views leaf-eaters panel))
                  (list site)))
  (for ([_ (in-range 768)]) (ambient-showcase-step! leaf-eaters))
  (for ([panel '(leaf-0 leaf-1 leaf-2 leaf-3)])
    (check-equal? (ambient-showcase-views leaf-eaters panel) '())))
