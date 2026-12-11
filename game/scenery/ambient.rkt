#lang racket/base

;;; Scenery / Creature and Visitor Animations

;; Implements bird, spider, crawler, fish and Pac-Man motion/pose sequences. Production event choice
;; and timing belong to scenery/session.rkt; standalone clocks and showcase constructors support
;; repeatable diagnostic captures.
;;
;; An ambient-world holds one mutable event and the retained fish timer. Embedded tables describe
;; original sites, directions, endpoints and repeats. Most creatures use half-width X before
;; conversion to screen pixels; Pac-Man uses full-pixel X. An immutable ambient-view exposes the
;; visible pose/site and atlas position. Some atlases contain position-specific masked artwork, so
;; frame selection can depend on travel progress as well as animation phase. Original timing includes
;; four-tick creature gates and blank visits between repeated fish jumps.
;;
;; ambient-start-basic!/visitor! install scheduler-selected events and ambient-step-active! advances
;; them. ambient-current-view, ambient-source-rect and ambient-spider-thread supply drawing data.
;; Force/showcase functions and ambient-step! provide isolated previews; showcase views can be
;; recorded while their independent models continue stepping.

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
;; tick : exact-integer?
;;   Scenery update counter used to gate four-tick bird, spider and crawler animation.
;; seed : exact-integer?
;;   Private pseudorandom generator state for standalone captures; production selection comes from the
;;   scenery session.
;; event : (or/c #f ambient-event?)
;;   The single active creature or visitor, or #f while the scenery slot is empty.
;; fish-tick : exact-integer?
;;   Fish pose timer carried across production fish appearances.
(struct ambient-event (kind location frame substep delay cycle direction x y
                            repeats descending? paint? source-timed?)
  #:mutable #:transparent)
;; kind : symbol?
;;   Selects the fish, spider, crawler, bird or pacman update and atlas layout.
;; location : exact-integer?
;;   Index of the creature's starting site; for Pac-Man, selects one of four traversal paths.
;; frame : exact-integer?
;;   Current animation pose; for spiders, also determines how far below the starting point they hang.
;; substep : exact-integer?
;;   Updates accumulated toward the next fish pose; reset when delay is reached.
;; delay : exact-integer?
;;   Number of updates per fish pose, normally three or four; other creature updaters use tick parity
;;   instead.
;; cycle : exact-integer?
;;   Completed fish jumps or crawler cycles; for birds, the art variant, and for Pac-Man, the path
;;   index.
;; direction : exact-integer?
;;   Fish: 0 left, 1 right. Bird: 0 right, 1 left. Pac-Man: signed one-pixel horizontal step.
;; x : exact-integer?
;;   Original horizontal coordinate: half-width units for creatures, full pixels for Pac-Man;
;;   converted by ambient-current-view.
;; y : exact-integer?
;;   Starting screen row; spiders add their descent offset when producing a view.
;; repeats : exact-integer?
;;   Total fish jumps before removal, including the first jump; unused by other creature updaters.
;; descending? : boolean?
;;   #t while a spider increases its descent frame; #f makes it climb toward removal.
;; paint? : boolean?
;;   Allows a render view; cleared for the blank update between source-timed fish jumps.
;; source-timed? : boolean?
;;   Enables the original fish timing, including the blank update between repeated jumps.
(struct ambient-view (kind location frame cycle direction x y) #:transparent)
;; kind : symbol?
;;   Selects the atlas layout and any extra rendering, such as a spider's thread.
;; location : exact-integer?
;;   Original scenery site or Pac-Man path index used to select atlas slots.
;; frame : exact-integer?
;;   Atlas pose index; birds instead carry their half-width X coordinate to select position-specific
;;   art.
;; cycle : exact-integer?
;;   Fish jump or crawler cycle index; birds use this for their art variant and Pac-Man for its path.
;; direction : exact-integer?
;;   Fish travel direction used to select the mirrored atlas bank; other kinds retain their event's
;;   direction.
;; x : exact-integer?
;;   Left edge of the sprite in physical screen pixels after the original blitter offset is removed.
;; y : exact-integer?
;;   Top screen row of the sprite, including the spider's descent when applicable.
(struct ambient-showcase (fish-left fish-right spiders crawlers birds pacmans) #:transparent)
;; fish-left : (vectorof ambient-world?)
;;   One independent animation for each of the sixteen fish sites, all travelling left.
;; fish-right : (vectorof ambient-world?)
;;   One independent animation for each of the sixteen fish sites, all travelling right.
;; spiders : (vectorof ambient-world?)
;;   One independent animation for each of the eight spider sites.
;; crawlers : (vectorof ambient-world?)
;;   Independent crawler animations, normally all eight sites or the four leaf-eating sites.
;; birds : (vectorof (vectorof ambient-world?))
;;   Bird capture groups indexed first by art variant, then by starting site.
;; pacmans : (vectorof (vectorof ambient-world?))
;;   Four capture groups, each containing the single animation for one Pac-Man path.

;;; Retail Creature Tables
;; These immutable vectors hold the consumed entries from assets/scenery/manifest.json.
;; The JSON remains an offline extraction reference; it is not loaded by the game.
;; Addresses are Amiga runtime addresses in the retail image loaded at $600.
;; Parallel vectors use the same zero-based site index: 0..15 for fish and 0..7
;; for birds, spiders and crawlers. Creature X is in two-pixel units before the
;; shared -32-pixel blitter adjustment; Y is a screen row. Pac-Man uses full-pixel X.
;;
;; The original candidate arrays at $19376/$19396/$193B6 contain adjacent groups
;; of eight. Only the slices consumed by each creature are embedded below.

; fish-start-x : (vectorof byte?)
;   Sixteen half-width X coordinates from the bytes at $199D4, in fish-site order.
(define fish-start-x '#(20 20 32 36 48 64 84 112 122 132 144 164 70 104 128 36))

; fish-start-y : (vectorof byte?)
;   Sixteen starting screen rows from $199E4, paired with fish-start-x.
(define fish-start-y '#(74 85 78 90 84 80 81 79 80 85 76 78 82 82 88 91))

;; A successful random repeat test adds one to this count for the initial jump;
;; otherwise the fish makes just one jump. Zero therefore still permits one jump.

; fish-repeat-flags : (vectorof (integer-in 0 3))
;   Sixteen extra-jump counts from the bytes at $199F4, indexed by fish site.
(define fish-repeat-flags '#(0 0 1 1 1 2 1 2 1 2 1 0 3 2 2 1))

; spider-start-x : (vectorof byte?)
;   Eight half-width X coordinates from $19376 candidate entries 8..15 ($1937E).
(define spider-start-x '#(60 132 149 162 114 90 98 80))

; spider-start-y : (vectorof byte?)
;   Eight thread attachment rows from $19396 candidate entries 8..15 ($1939E).
(define spider-start-y '#(42 42 67 62 58 58 57 43))

; spider-frame-limits : (vectorof byte?)
;   Eight descent-frame limits at $1936E; reaching a site's limit starts the return climb.
(define spider-frame-limits '#(35 39 19 29 19 19 19 19))

; spider-color-bit : (vectorof (integer-in 0 1))
;   Bitplane used for each site's vertical thread pixels.
(define spider-color-bit '#(0 1 1 1 0 0 0 0))

; crawler-start-x : (vectorof byte?)
;   Eight half-width X coordinates from $19376 candidate entries 16..23 ($19386).
(define crawler-start-x '#(16 76 96 115 164 79 115 164))

; crawler-start-y : (vectorof byte?)
;   Eight screen rows from $19396 candidate entries 16..23 ($193A6).
(define crawler-start-y '#(108 50 50 108 100 108 108 98))

; crawler-end-x : (vectorof byte?)
;   Eight half-width X removal thresholds from the bytes at $199CC, in crawler-site order.
(define crawler-end-x '#(75 92 112 160 174 112 155 174))
;; Number of complete twelve-pose cycles per location. Each moves six
;; physical screen pixels (3 half-width units).

; crawler-cycles : (vectorof exact-positive-integer?)
;   Number of twelve-pose cycles needed to traverse each crawler path.
(define crawler-cycles '#(20 6 6 15 4 11 14 4))
;; Packed atlas slot offsets, with twelve poses per cycle.

; crawler-prefixes : (vectorof exact-nonnegative-integer?)
;   First atlas slot for each crawler path's position-specific frames.
(define crawler-prefixes '#(0 240 312 384 564 612 744 912))

;; $19376/$19396/$193B6 [0:8], $193D6 and $193DE: type-1 bird.
;; The four 5-row raster silhouettes live at $1944A; the phase is X & 3.

; bird-start-x : (vectorof byte?)
;   Eight half-width X coordinates at $19376, the first candidate group.
(define bird-start-x '#(0 174 174 0 0 0 174 174))

; bird-start-y : (vectorof byte?)
;   Eight screen rows at $19396, paired with bird-start-x.
(define bird-start-y '#(20 18 69 32 37 68 61 47))

; bird-color-bit : (vectorof (integer-in 0 1))
;   Eight bitplane selectors at $193B6; their effect is baked into the position-specific bird atlas.
(define bird-color-bit '#(0 1 0 1 1 1 1 0))

; bird-left : (vectorof (integer-in 0 1))
;   Eight direction bytes at $193D6: 1 moves left and 0 moves right.
(define bird-left '#(0 1 1 0 0 0 1 1))

; bird-end-x : (vectorof byte?)
;   Eight half-width X removal thresholds at $193DE, paired with each bird's start and direction.
(define bird-end-x '#(178 4 4 178 178 178 4 4))

;; $19E68..$19E86: the PAC code also forces this $19ED8 type-6 event.
;; It traverses one phase, then advances a four-phase sequence for next time.
;; Full-pixel X, eight rows, ten original mouth/source frames at $19E88.

; pacman-dx : (vectorof (or/c -1 1))
;   Four signed word steps at $19E68, in pixels per update; original $FFFF is decoded as -1.
(define pacman-dx '#(1 -1 -1 1))

; pacman-start-x : (vectorof exact-nonnegative-integer?)
;   Four word X coordinates at $19E70, in pixels before the -32-pixel blitter adjustment.
(define pacman-start-x '#(16 96 352 306))

; pacman-end-x : (vectorof exact-nonnegative-integer?)
;   Four word X endpoints at $19E78, in the same coordinate system as pacman-start-x.
(define pacman-end-x '#(96 16 322 352))

; pacman-start-y : (vectorof exact-nonnegative-integer?)
;   Four word screen-row coordinates at $19E80, paired with the four Pac-Man paths.
(define pacman-start-y '#(108 108 100 100))

; pacman-prefixes : (vectorof exact-nonnegative-integer?)
;   First atlas slot for each path's position-specific mouth frames.
(define pacman-prefixes '#(0 810 1620 1930))

; make-ambient-world : [#:seed exact-integer?] -> ambient-world?
;   Creates an empty scenery slot with zeroed animation counters and a private random seed.
(define (make-ambient-world #:seed [seed #x1992])
  (ambient-world 0 seed #f 0))

; ambient-rand! : ambient-world? exact-positive-integer? -> exact-nonnegative-integer?
;   Advances the standalone generator and returns a value from zero up to, but excluding, limit.
(define (ambient-rand! state limit)
  (define next (bitwise-and #x7fffffff
                            (+ (* 1103515245 (ambient-world-seed state)) 12345)))
  (set-ambient-world-seed! state next)
  (remainder (arithmetic-shift next -16) limit))

; ambient-force-fish! : ambient-world? [(or/c #f (integer-in 0 15))] [(or/c #f (integer-in 0 1))] ->
;     void?
;   Replaces the active event with a fish jump, randomizing omitted site and direction and choosing
;   its repeat count.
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

; ambient-force-spider! : ambient-world? [(or/c #f (integer-in 0 7))] -> void?
;   Replaces the active event with a descending spider at the given or randomly chosen site.
(define (ambient-force-spider! state [location #f])
  (define loc (if location location (ambient-rand! state 8)))
  (set-ambient-world-event!
   state (ambient-event 'spider loc 0 0 4 0 0
                        (vector-ref spider-start-x loc)
                        (vector-ref spider-start-y loc) 1 #t #t #f)))

; ambient-force-crawler! : ambient-world? [(or/c #f (integer-in 0 7))] -> void?
;   Replaces the active event with the first crawler pose at the given or randomly chosen site.
(define (ambient-force-crawler! state [location #f])
  (define loc (if location location (ambient-rand! state 8)))
  (set-ambient-world-event!
   state (ambient-event 'crawler loc 0 0 4 0 0
                        (vector-ref crawler-start-x loc)
                        (vector-ref crawler-start-y loc) 1 #t #t #f)))

; ambient-force-bird! : ambient-world? [(or/c #f (integer-in 0 7))] [(or/c #f (integer-in 0 3))] ->
;     void?
;   Starts a bird traversal using the site's direction and the given or randomly chosen art variant.
(define (ambient-force-bird! state [location #f] [variant #f])
  (define loc (if location location (ambient-rand! state 8)))
  (define wing (if variant variant (ambient-rand! state 4)))
  ;; Store the original 0/40/80/120 silhouette choice in `cycle`. There is
  ;; no repeating jump; the wing phase follows the low two X counter bits.
  (set-ambient-world-event!
   state (ambient-event 'bird loc 0 0 4 wing (vector-ref bird-left loc)
                        (vector-ref bird-start-x loc)
                        (vector-ref bird-start-y loc) 1 #t #t #f)))

; ambient-force-pacman! : ambient-world? [(or/c #f (integer-in 0 3))] -> void?
;   Starts one of four Pac-Man traversals, choosing the path randomly when omitted.
(define (ambient-force-pacman! state [phase #f])
  (define loc (if phase phase (ambient-rand! state 4)))
  (set-ambient-world-event!
   state (ambient-event 'pacman loc 0 0 2 loc
                        (vector-ref pacman-dx loc)
                        (vector-ref pacman-start-x loc)
                        (vector-ref pacman-start-y loc) 1 #t #t #f)))

; ambient-start-basic! : ambient-world? (or/c 'bird 'spider 'crawler 'fish) (integer-in 0 7) (or/c 0
;     40 80 120) [#:fish-first byte?] [#:fish-second byte?] -> void?
;   Starts the session-selected creature; fish timing, repeats and direction use the supplied retail
;   random draws.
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

; ambient-start-visitor! : ambient-world? (integer-in 0 3) -> void?
;   Starts the session-selected Pac-Man path.
(define (ambient-start-visitor! state path)
  (ambient-force-pacman! state path))

; advance-fish! : ambient-world? ambient-event? -> void?
;   $19A7A..$19B14: pose advances every three or four ticks.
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

; advance-spider! : ambient-world? ambient-event? (or/c #f exact-nonnegative-integer?) (integer-in 0
;     31) -> void?
;   $196A2..$19720: pose evolves every fourth retail tick and reverses at the location-specific
;   endpoint.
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

; advance-crawler! : ambient-world? ambient-event? -> void?
;   $1992C..$19976: the 12-pose sprite advances once per four retail ticks and the X counter
;   advances +3 after a complete pose loop.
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

; advance-bird! : ambient-world? ambient-event? -> void?
;   $193E6..$19448: only when master phase & 3 = 0, move one half-width counter unit left or right.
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

; advance-pacman! : ambient-world? ambient-event? (or/c #f exact-nonnegative-integer?) -> void?
;   $19F30..$19F9E: mouth index and X both advance on every other tick.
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

; advance-active-event! : ambient-world? [(or/c #f exact-nonnegative-integer?)] [(integer-in 0 31)] ->
;     void?
;   Dispatches one update to the active creature's motion routine, doing nothing when the slot is
;   empty.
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

; ambient-step-active! : ambient-world? exact-nonnegative-integer? byte? (integer-in 0 31) -> void?
;   Uses the session's scenery tick to advance an existing event without spawning another.
(define (ambient-step-active! state scenery-tick master water-phase)
  (set-ambient-world-tick! state scenery-tick)
  (advance-active-event! state master water-phase))

; ambient-step! : ambient-world? -> void?
;   Advances the standalone capture clock, periodically choosing a creature when its slot is empty.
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

; make-ambient-showcase : -> ambient-showcase?
;   All 48 original combinations are independent.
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

; make-leaf-crawler-showcase : -> ambient-showcase?
;   Retail crawler sites 3 and 6 cross the landed-leaf strip at Y=108.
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

; make-bird-showcase : -> ambient-showcase?
;   Each original site is shown in each of the four mask variants, while the existing four-panel
;   fish/spider/crawler capture stays unchanged.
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

; make-pacman-showcase : -> ambient-showcase?
;   Independently replay each of the four retail runs at 50 Hz, each in its own diagnostic panel;
;   inactive panels remain blank after ending.
(define (make-pacman-showcase)
  ;; Independently replay each of the four retail runs at 50 Hz, each in
  ;; its own diagnostic panel; inactive panels remain blank after ending.
  (ambient-showcase
   #() #() #() #() #()
   (for/vector ([phase (in-range 4)])
     (define state (make-ambient-world #:seed (+ #x19ed8 phase)))
     (ambient-force-pacman! state phase)
     (vector state))))

; ambient-showcase-groups : ambient-showcase? -> (listof (vectorof ambient-world?))
;   Flattens the capture panels into a list of vectors of independent animations.
(define (ambient-showcase-groups showcase)
  (append (list (ambient-showcase-fish-left showcase)
                (ambient-showcase-fish-right showcase)
                (ambient-showcase-spiders showcase)
                (ambient-showcase-crawlers showcase))
          (vector->list (ambient-showcase-birds showcase))
          (vector->list (ambient-showcase-pacmans showcase))))

; ambient-showcase-step! : ambient-showcase? -> void?
;   Advances every showcase animation once without replacing completed events.
(define (ambient-showcase-step! showcase)
  (for ([group (in-list (ambient-showcase-groups showcase))])
    (for ([state (in-vector group)])
      (set-ambient-world-tick! state (add1 (ambient-world-tick state)))
      (advance-active-event! state)))
  (void))

; ambient-showcase-views : ambient-showcase? symbol? -> (listof ambient-view?)
;   Returns the still-visible creatures for the named capture panel.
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

; ambient-current-view : ambient-world? -> (or/c #f ambient-view?)
;   Converts the active event to screen coordinates, or returns #f for an empty slot or blank fish
;   update.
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

; ambient-source-rect : ambient-view? -> (list/c exact-nonnegative-integer? exact-nonnegative-integer?
;     exact-positive-integer? exact-positive-integer?)
;   Computes the atlas rectangle from the creature's site, pose, direction and traversal progress.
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

; ambient-spider-thread : ambient-view? -> (or/c #f (list/c exact-integer? exact-integer?
;     exact-integer? (integer-in 0 1)))
;   $19790..$19806 draws seven scanlines in place.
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

  ; run-until-end! : ambient-world? exact-nonnegative-integer? -> void?
  ;   Advances a standalone animation until its active event ends or the update limit is reached.
  (define (run-until-end! state limit)
    (for ([_ (in-range limit)] #:break (not (ambient-world-event state)))
      (ambient-step! state)))

  ; a : ambient-world?
  ;   Seed-13 animation used to check deterministic scheduling and explicit fish, spider and crawler
  ;   lifetimes.
  (define a (make-ambient-world #:seed 13))

  ; b : ambient-world?
  ;   Second seed-13 animation used to compare the state after 1,000 identical updates.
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

  ; showcase : ambient-showcase?
  ;   All fish, spider and crawler sites, used to check panel counts and eventual completion.
  (define showcase (make-ambient-showcase))
  (check-equal? (length (ambient-showcase-views showcase 'fish-left)) 16)
  (check-equal? (length (ambient-showcase-views showcase 'fish-right)) 16)
  (check-equal? (length (ambient-showcase-views showcase 'spider)) 8)
  (check-equal? (length (ambient-showcase-views showcase 'crawler)) 8)

  ; birds : ambient-showcase?
  ;   All bird variants and sites, used to check atlas coordinates, motion and removal.
  (define birds (make-bird-showcase))
  (for ([panel '(bird-0 bird-1 bird-2 bird-3)])
    (check-equal? (length (ambient-showcase-views birds panel)) 8))

  ; flying : ambient-view?
  ;   Initial view of the first bird in variant 2, before any showcase updates.
  (define flying (car (ambient-showcase-views birds 'bird-2)))
  (check-equal? (list (ambient-view-x flying) (ambient-view-y flying)
                      (ambient-view-cycle flying))
                '(-32 20 2))
  (check-equal? (ambient-source-rect flying) '(288 2357 16 5))
  (for ([_ (in-range 40)]) (ambient-showcase-step! birds))

  ; moved : ambient-view?
  ;   The same bird after forty updates, used to verify its ten half-width steps.
  (define moved (car (ambient-showcase-views birds 'bird-2)))
  (check-equal? (list (ambient-view-frame moved) (ambient-view-x moved))
                '(10 -12))

  ; pacs : ambient-showcase?
  ;   Four independent Pac-Man paths used to check their capture panels and completion.
  (define pacs (make-pacman-showcase))
  (for ([panel '(pacman-0 pacman-1 pacman-2 pacman-3)])
    (check-equal? (length (ambient-showcase-views pacs panel)) 1))

  ; pac0 : ambient-view?
  ;   First path's initial view, used to verify its screen and atlas coordinates.
  (define pac0 (car (ambient-showcase-views pacs 'pacman-0)))
  (check-equal? (list (ambient-view-x pac0) (ambient-view-y pac0)
                      (ambient-view-frame pac0))
                '(-16 108 0))
  (check-equal? (ambient-source-rect pac0) '(0 3707 16 8))
  (for ([_ (in-range 20)]) (ambient-showcase-step! pacs))

  ; pac20 : ambient-view?
  ;   First path after twenty updates, used to verify ten pixels of travel and mouth-cycle wrap.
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

  ; fish-test : ambient-showcase?
  ;   Fresh fish showcase used to verify repeated jumps and their accumulated horizontal offsets.
  (define fish-test (make-ambient-showcase))

  ; check-fish-position : symbol? exact-nonnegative-integer? exact-nonnegative-integer?
  ;     exact-nonnegative-integer? exact-integer? -> void?
  ;   All four phases stop before the retail terminal X would be drawn.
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

  ; initial-spider : ambient-view?
  ;   First spider before descent, when no vertical thread should be visible.
  (define initial-spider (car (ambient-showcase-views showcase 'spider)))
  (check-false (ambient-spider-thread initial-spider))
  (for ([_ (in-range 28)]) (ambient-showcase-step! showcase))

  ; lowered-spider : ambient-view?
  ;   First spider after twenty-eight updates, when its one-pixel thread should be visible.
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

  ; leaf-eaters : ambient-showcase?
  ;   The four leaf-eating crawler sites, used to verify panel ordering and completion.
  (define leaf-eaters (make-leaf-crawler-showcase))
  (for ([panel '(leaf-0 leaf-1 leaf-2 leaf-3)]
        [site '(3 6 4 7)])
    (check-equal? (map ambient-view-location
                       (ambient-showcase-views leaf-eaters panel))
                  (list site)))
  (for ([_ (in-range 768)]) (ambient-showcase-step! leaf-eaters))
  (for ([panel '(leaf-0 leaf-1 leaf-2 leaf-3)])
    (check-equal? (ambient-showcase-views leaf-eaters panel) '())))
