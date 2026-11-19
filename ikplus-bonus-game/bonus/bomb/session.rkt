#lang racket/base

;;; Bomb Bonus / Turn and Object Scheduler

;; Runs one bomb bonus turn from intro through play, success or hit hold, and final completion. It
;; coordinates the shared fighter interpreter, persistent bomb/fragment slots, contact publication,
;; effects and campaign awards.
;;
;; Ten slots reserve two parent bombs and four fragments for each parent. A slot combines fixed-point
;; projectile motion with the original waiting/burning/blast/fragment state, fuse counters and last
;; drawn geometry. Contacts use that latched drawing and the published fighter/kick masks before
;; movement. Foreground preparation and publication are separate, so pending poses and blasts cannot
;; affect contacts early. Spawning accelerates toward a quota of 32 parents; a hit stops births while
;; objects drain.
;;
;; make-bomb-session sets difficulty, participant, seed and optional reused slots. bomb-step!
;; performs one 50 Hz service and phase transition. bomb-take-awards! drains numbered BCD awards;
;; bomb-finished? includes result holds, and bomb-abort! clears pending work. Published geometry,
;; result and diagnostic accessors support rendering, campaign progression and deterministic tests.

(require "actor.rkt" "bank.rkt" "contact.rkt"
         "../../audio/protocol.rkt" "../../fight/bank.rkt" (only-in "../../game/number.rkt" s8)
         "../../fight/sound.rkt" (only-in "../../fight/state.rkt" fighter-flags fighter-hit
                                          fighter-hit-this-pass? fighter-recovery?)
         "../common/projectile.rkt" "../common/award.rkt"
         "../common/sound.rkt" "../../game/random.rkt")

(provide make-bomb-session bomb-session? bomb-session-bank bomb-session-fight-bank
         bomb-session-actor bomb-session-contacts bomb-session-slots bomb-session-sound
         bomb-session-tick bomb-session-master bomb-session-phase bomb-session-hold
         bomb-session-participant
         bomb-session-spawned bomb-session-active-count bomb-session-complete?
         bomb-session-hit? bomb-session-kicks bomb-session-points bomb-session-difficulty
         bomb-session-published-pose bomb-session-published-x bomb-session-published-facing
         bomb-session-revision bomb-session-blasts bomb-session-result
         bomb-session-rng-state bomb-diagnostics
         bomb-step! bomb-take-awards! bomb-finished? bomb-abort!
         (struct-out bomb-slot) (struct-out bomb-drawing) (struct-out bomb-blast)
         (struct-out bomb-turn-summary))

;; Slot records are persistent across turns; the parent and fragment writers
;; deliberately touch different fields.
(struct bomb-drawing (x y kind phase) #:transparent)
;; x : exact-integer?
;;   Left edge of the latched bomb or fragment image in logical screen pixels.
;; y : exact-integer?
;;   Top edge of the latched bomb or fragment image in logical screen pixels.
;; kind : exact-integer?
;;   Fragment design index, 0 through 3; intact bombs use fixed body artwork.
;; phase : exact-integer?
;;   Latched fragment spin frame, 0 through 7, used for drawing and contact sampling.
(struct bomb-blast (x pose) #:transparent)
;; x : exact-integer?
;;   Explosion body anchor in the fight compositor's two-pixel horizontal units.
;; pose : exact-integer?
;;   Explosion sprite ID from the nine-frame sequence starting at $49.
(struct bomb-slot (motion [state #:mutable] [fuse #:mutable] [wait #:mutable]
                          [cursor #:mutable] [kind #:mutable] [drawing #:mutable])
  #:transparent)
;; motion : ball?
;;   Shared projectile record holding fixed-point position, velocity, gravity, floor and active flags.
;; state : exact-integer?
;;   Original object state: 0 inactive, 1/3 waiting, 2/4 burning, 5 blast, 6 fragment.
;; fuse : exact-integer?
;;   Intact-bomb fuse frame or fragment spin phase, according to the slot state.
;; wait : exact-integer?
;;   Wrapping byte countdown for the pause before or during fuse burning.
;; cursor : exact-integer?
;;   Next foreground explosion frame; reaches nine when the parent blast retires.
;; kind : exact-integer?
;;   Fragment design index assigned at explosion; parent bomb rendering does not use it.
;; drawing : (or/c #f bomb-drawing?)
;;   Last positioned object image used for contact sampling, or #f when no image is present.
(struct bomb-turn-summary (slot outcome spawned kicks points completion?) #:transparent)
;; slot : exact-nonnegative-integer?
;;   Campaign fighter slot whose bomb turn has ended.
;; outcome : symbol?
;;   Completed turn outcome, either success or hit.
;; spawned : exact-nonnegative-integer?
;;   Number of parent bombs spawned during the completed turn.
;; kicks : exact-nonnegative-integer?
;;   Number of successful bomb kicks during the completed turn.
;; points : exact-nonnegative-integer?
;;   Decimal points earned during the turn, including a completion award if successful.
;; completion? : boolean?
;;   Whether the turn survived all 32 bombs and earned its completion award.
(struct bomb-session
  (bank fight-bank actor contacts slots sound random seed difficulty participant
        [tick #:mutable] [master #:mutable] [phase #:mutable] [hold #:mutable]
        [spawned #:mutable] [active-count #:mutable] [complete? #:mutable]
        [hit? #:mutable] [kicks #:mutable] [points #:mutable]
        [interval #:mutable] [countdown #:mutable] [wait-base #:mutable]
        [published-pose #:mutable] [published-x #:mutable] [published-facing #:mutable]
        [prepared-pose #:mutable] [prepared-x #:mutable] [prepared-facing #:mutable]
        [prepared-blasts #:mutable]
        [foreground-wait #:mutable] [blasts #:mutable] [revision #:mutable]
        [previous-pose #:mutable]
        [award-sequence #:mutable] [awards #:mutable] [result #:mutable])
  #:transparent)
;; bank : bomb-bank?
;;   Validated bomb artwork, fuse tables and spawn/fragment parameters.
;; fight-bank : fight-bank?
;;   Shared fighter poses, animation streams and sound-selection tables.
;; actor : bomb-actor?
;;   Participating fighter driven through the shared fight animation machinery.
;; contacts : bomb-contacts?
;;   Double-buffered body and kick coverage for published foreground geometry.
;; slots : (vectorof bomb-slot?)
;;   Ten persistent object slots: two parent bombs and four reserved fragments for each parent.
;; sound : bonus-sound-state?
;;   Pending sound requests, delayed cries and impact-suppression timers.
;; random : title-random?
;;   Deterministic random source shared by fighter animation, bomb placement and fragment velocities.
;; seed : exact-integer?
;;   Initial random seed retained for identifying or reproducing the turn.
;; difficulty : exact-integer?
;;   Index from 0 through 7 selecting the initial spawn interval.
;; participant : exact-integer?
;;   Campaign fighter slot controlling this turn and supplying its body colors.
;; tick : exact-integer?
;;   Number of 50 Hz services elapsed during this turn, stopping when finished.
;; master : exact-integer?
;;   Wrapping eight-bit 50 Hz clock used for fuse progression and fragment spin.
;; phase : symbol?
;;   Turn phase: intro, play, success, hit-hold or finished.
;; hold : exact-integer?
;;   Remaining 50 Hz services for the intro or result-screen delay.
;; spawned : exact-integer?
;;   Count of parent bombs created, capped at 32 for a complete turn.
;; active-count : exact-integer?
;;   Occupied object slots visited during the last object pass, before any new spawn.
;; complete? : boolean?
;;   Whether the spawning pass has reached its quota of 32 parent bombs.
;; hit? : boolean?
;;   Whether a fragment has hit the fighter; disables new input and further bomb spawning.
;; kicks : exact-integer?
;;   Successful intact-bomb contacts with the published kick mask.
;; points : exact-integer?
;;   Decimal score accumulated from kicks and the completion award.
;; interval : exact-integer?
;;   Current spacing between spawn attempts in object-service ticks; decreases as the turn progresses.
;; countdown : exact-integer?
;;   Wrapping byte countdown until the next spawn attempt.
;; wait-base : exact-integer?
;;   Initial fuse waiting period assigned to bombs; shortened as more bombs spawn.
;; published-pose : exact-integer?
;;   Fighter sprite ID currently visible and represented by the published contact masks.
;; published-x : exact-integer?
;;   Visible fighter's horizontal anchor in two-pixel units.
;; published-facing : exact-integer?
;;   Visible fighter's orientation, 0 normal or 1 mirrored.
;; prepared-pose : exact-integer?
;;   Fighter sprite ID prepared for the next foreground publication.
;; prepared-x : exact-integer?
;;   Next published fighter anchor in two-pixel units.
;; prepared-facing : exact-integer?
;;   Next published fighter orientation, 0 normal or 1 mirrored.
;; prepared-blasts : (listof bomb-blast?)
;;   Explosion images waiting for the next foreground publication.
;; foreground-wait : exact-integer?
;;   50 Hz services since the last foreground publication; threshold is four normally or five after a
;;   hit.
;; blasts : (listof bomb-blast?)
;;   Published explosion images consumed by the renderer.
;; revision : exact-integer?
;;   Frame-cache revision incremented by each unfinished turn service.
;; previous-pose : exact-integer?
;;   Last published fighter sprite ID used to detect pose changes that trigger sound.
;; award-sequence : exact-integer?
;;   Increasing ID assigned to each kick or completion score award.
;; awards : (listof bonus-award?)
;;   Undrained campaign awards stored newest first.
;; result : (or/c #f bomb-turn-summary?)
;;   Final turn summary, or #f before the success or hit hold begins.

; u8 : exact-integer? -> byte?
;   Wraps an integer to its low eight bits.
(define (u8 n) (bitwise-and n #xff))

; hi : exact-integer? -> byte?
;   Extracts bits 8 through 15 of an integer.
(define (hi n) (bitwise-and (arithmetic-shift n -8) #xff))

; lo : exact-integer? -> byte?
;   Extracts the low eight bits of an integer.
(define (lo n) (bitwise-and n #xff))

; put-hi : exact-integer? exact-integer? -> (integer-in 0 #xffff)
;   Replaces bits 8 through 15 with a wrapped byte while preserving the low byte.
(define (put-hi n value) (bitwise-ior (arithmetic-shift (u8 value) 8) (lo n)))

; active? : bomb-slot? -> boolean?
;   Reports whether the slot's projectile flags mark it as occupied.
(define (active? slot) (positive? (ball-flags (bomb-slot-motion slot))))

; slot-x : bomb-slot? -> exact-integer?
;   Converts a slot's fixed-point projectile X to logical screen pixels.
(define (slot-x slot) (ball-screen-x (bomb-slot-motion slot)))

; slot-y : bomb-slot? -> exact-integer?
;   Converts a slot's fixed-point projectile Y to logical screen pixels.
(define (slot-y slot) (ball-screen-y (bomb-slot-motion slot)))

; make-bomb-session : bomb-bank? fight-bank? [#:seed (integer-in 0 #xffffffff)] [#:difficulty
;     (integer-in 0 7)] [#:participant (integer-in 0 2)] [#:master byte?] [#:sound? boolean?] [#:slots
;     (or/c #f (vectorof bomb-slot?))] -> bomb-session?
;   Initializes a turn, optionally reusing persistent object slots, and publishes initial fighter
;   contact geometry.
(define (make-bomb-session bank fight-bank #:seed [seed #x1988]
                           #:difficulty [difficulty 0] #:participant [participant 0]
                           #:master [master 0] #:sound? [sound? #t]
                           #:slots [provided-slots #f])
  (unless (and (exact-integer? difficulty) (<= 0 difficulty 7))
    (raise-argument-error 'make-bomb-session "difficulty 0..7" difficulty))
  (define slots
    (or provided-slots
        (for/vector ([_ (in-range 10)])
          (bomb-slot (make-ball #:x 0 #:y 0 #:flags 0) 0 0 0 0 0 #f))))
  (when provided-slots
    (for ([slot (in-vector slots)])
      (define b (bomb-slot-motion slot))
      (set-ball-flags! b 0)
      (set-ball-x! b 0)
      (set-ball-vx! b 0)
      (set-ball-vy! b 0)
      (set-ball-y! b (lo (ball-y b)))
      (set-ball-gravity! b 0)
      (set-ball-sprite! b 0)
      (set-bomb-slot-drawing! slot #f)))
  (define random (make-title-random seed))
  (define actor (make-bomb-actor fight-bank participant seed #:random random))
  (define contacts (make-bomb-contacts))
  (bomb-actor-advance! actor)
  (bomb-contacts-prepare! contacts fight-bank bank actor)
  (bomb-contacts-publish! contacts)
  (define session
    (bomb-session bank fight-bank actor contacts slots
                  (make-sound-state #:enabled? sound?) random
                  seed difficulty participant 0 (u8 master) 'intro 150
                  0 0 #f #f 0 0
                  (bomb-u8 bank 'BombSpawnIntervalsByRound difficulty) 25 48
                  (bomb-actor-pose actor) (bomb-actor-x actor) (bomb-actor-facing actor)
                  (bomb-actor-pose actor) (bomb-actor-x actor) (bomb-actor-facing actor)
                  '() 0 '() 0 (bomb-actor-pose actor) 0 '() #f))
  ;; The first fighter image is published at entry. Prepare its successor in
  ;; the work mask so contact always uses the already-published silhouette.
  (prepare-foreground! session 15 #f)
  session)

; bomb-session-rng-state : bomb-session? -> (integer-in 0 #xffffffff)
;   Returns the random-source state for deterministic replay diagnostics.
(define (bomb-session-rng-state s) (random-state (bomb-session-random s)))

; bomb-diagnostics : bomb-session? -> (listof (or/c symbol? exact-integer? boolean?))
;   Collects turn clocks, spawn timing, outcomes, score and random state in a compact diagnostic list.
(define (bomb-diagnostics s)
  (list (bomb-session-phase s) (bomb-session-tick s) (bomb-session-master s)
        (bomb-session-spawned s) (bomb-session-active-count s)
        (bomb-session-interval s) (bomb-session-countdown s)
        (bomb-session-wait-base s) (bomb-session-hit? s)
        (bomb-session-complete? s) (bomb-session-kicks s)
        (bomb-session-points s) (bomb-session-rng-state s)))

; bomb-abort! : bomb-session? -> void?
;   Ends the turn immediately, discards pending awards and removes all active object drawings.
(define (bomb-abort! s)
  (set-bomb-session-phase! s 'finished)
  (set-bomb-session-awards! s '())
  (for ([slot (in-vector (bomb-session-slots s))])
    (set-ball-flags! (bomb-slot-motion slot) 0)
    (set-bomb-slot-drawing! slot #f)))

; bomb-take-awards! : bomb-session? -> (listof bonus-award?)
;   Returns pending campaign awards in chronological order and clears the queue.
(define (bomb-take-awards! s)
  (define awards (reverse (bomb-session-awards s)))
  (set-bomb-session-awards! s '())
  awards)

; bomb-finished? : bomb-session? -> boolean?
;   Reports whether all turn processing and result holds have ended.
(define (bomb-finished? s) (eq? (bomb-session-phase s) 'finished))

; award! : bomb-session? symbol? exact-nonnegative-integer? exact-nonnegative-integer? -> void?
;   Adds decimal points and queues the corresponding packed-BCD campaign award with a unique sequence
;   ID.
(define (award! s kind bcd points)
  (set-bomb-session-award-sequence! s (add1 (bomb-session-award-sequence s)))
  (set-bomb-session-awards! s
                            (cons (bonus-award (bomb-session-award-sequence s) kind bcd)
                                  (bomb-session-awards s)))
  (set-bomb-session-points! s (+ (bomb-session-points s) points)))

; retire! : bomb-slot? -> void?
;   Deactivates an object, clears its drawing and integer X byte, and returns its state to zero.
(define (retire! slot)
  (define b (bomb-slot-motion slot))
  (set-ball-flags! b 0)
  (set-ball-x! b (lo (ball-x b)))
  (set-bomb-slot-state! slot 0)
  (set-bomb-slot-drawing! slot #f))

; move! : bomb-session? (integer-in 0 9) bomb-slot? (or/c #f (-> symbol? (or/c #f byte?) (or/c #f
;     symbol?) (or/c #f symbol?) (or/c #f exact-nonnegative-integer?) exact-nonnegative-integer?
;     exact-nonnegative-integer? exact-nonnegative-integer? void?)) -> void?
;   Advances projectile motion, reports floor sounds, retires off-screen objects and latches surviving
;   placements.
(define (move! s index slot trace)
  (define b (bomb-slot-motion slot))
  (unless (ball-motion-step! b #:on-floor
                             (lambda (vy)
                               (set-ball-bounces! b (u8 (ball-bounces b)))
                               (sound-note-floor! (bomb-session-sound s) vy index #:trace trace)))
    (retire! slot))
  (when (active? slot)
    (set-bomb-slot-drawing!
     slot (bomb-drawing (slot-x slot) (slot-y slot)
                        (bomb-slot-kind slot) (bomb-slot-fuse slot)))))

; reserve-group-free? : (vectorof bomb-slot?) (integer-in 0 1) -> boolean?
;   Tests whether a parent slot and its four reserved fragment slots are all inactive.
(define (reserve-group-free? slots parent)
  (for/and ([index (in-list (if (zero? parent) '(0 2 3 4 5) '(1 6 7 8 9)))])
    (not (active? (vector-ref slots index)))))

; spawn! : bomb-session? boolean? -> void?
;   Counts down to a spawn attempt, selects a free parent group and initializes a bomb while
;   accelerating later spawns.
(define (spawn! s message?)
  (cond [(>= (bomb-session-spawned s) 32)
         (set-bomb-session-complete?! s #t)]
        [(not message?)
         (set-bomb-session-countdown! s (u8 (sub1 (bomb-session-countdown s))))
         (when (zero? (bomb-session-countdown s))
           (define interval (- (max (bomb-session-interval s) 16) 8))
           (set-bomb-session-interval! s interval)
           (set-bomb-session-countdown! s interval)
           (define parent
             (for/first ([index '(0 1)]
                         #:when (reserve-group-free? (bomb-session-slots s) index)) index))
           (when parent
             (define birth (bomb-session-spawned s))
             (define column
               (if (< birth 6)
                   (bomb-u8 (bomb-session-bank s) 'BombInitialSpawnColumns birth)
                   (+ 3 (bitwise-and (random-byte! (bomb-session-random s)) 15))))
             (define slot (vector-ref (bomb-session-slots s) parent))
             (define b (bomb-slot-motion slot))
             (set-ball-x! b (arithmetic-shift (+ (* column 8) 16) 8))
             (set-ball-y! b (arithmetic-shift 86 8))
             (set-ball-vx! b 0)
             (set-ball-vy! b 0)
             (set-ball-gravity! b 0)
             (set-ball-floor! b 86)
             (set-ball-flags! b 1)
             (set-ball-sprite! b 0)
             (set-ball-phase! b 0)
             (set-ball-bounces! b 0)
             (set-bomb-slot-state! slot 1)
             (set-bomb-slot-fuse! slot 0)
             (set-bomb-slot-wait! slot (bomb-session-wait-base s))
             (set-bomb-slot-cursor! slot 0)
             (set-bomb-slot-drawing! slot #f)
             (for ([index (in-list (if (zero? parent) '(2 3 4 5) '(6 7 8 9)))])
               (define fragment (vector-ref (bomb-session-slots s) index))
               (set-ball-flags! (bomb-slot-motion fragment) 0)
               (set-bomb-slot-drawing! fragment #f))
             (set-bomb-session-spawned! s (add1 birth))
             (cond [(= birth 26) (set-bomb-session-wait-base! s 0)]
                   [(> (bomb-session-wait-base s) 2)
                    (set-bomb-session-wait-base! s (- (bomb-session-wait-base s) 2))])))]))

; kick-old! : bomb-session? bomb-slot? (or/c #f (-> symbol? (or/c #f byte?) (or/c #f symbol?) (or/c #f
;     symbol?) (or/c #f exact-nonnegative-integer?) exact-nonnegative-integer?
;     exact-nonnegative-integer? exact-nonnegative-integer? void?)) -> void?
;   Tests the last drawn bomb against the published kick mask, launches it away from the fighter and
;   awards 100 points once.
(define (kick-old! s slot trace)
  (define drawing (bomb-slot-drawing slot))
  (define b (bomb-slot-motion slot))
  (when (and drawing (zero? (bitwise-and (ball-flags b) 2))
             (bomb-overlap? (bomb-contacts-kick (bomb-session-contacts s))
                            (bomb-body (bomb-session-bank s))
                            (bomb-drawing-x drawing) (bomb-drawing-y drawing) 10))
    (set-ball-flags! b #x13)
    (set-ball-gravity! b 48)
    (set-ball-vy! b -768)
    (set-ball-vx! b (if (zero? (bomb-actor-facing (bomb-session-actor s))) 256 -256))
    (set-bomb-session-kicks! s (add1 (bomb-session-kicks s)))
    (award! s 'kick #x01 100)))

; add-bytewise : exact-integer? exact-integer? -> (integer-in -32768 32767)
;   Adds high and low bytes independently without carrying between them, then interprets the result as
;   signed 16-bit.
(define (add-bytewise a b)
  (s16 (bitwise-ior (arithmetic-shift (u8 (+ (hi a) (hi b))) 8)
                    (u8 (+ (lo a) (lo b))))))

; explode! : bomb-session? (integer-in 0 1) -> void?
;   Converts a parent bomb into a blast and initializes three or four reserved fragments using the
;   original offset and velocity tables.
(define (explode! s parent-index)
  (define slots (bomb-session-slots s))
  (define parent (vector-ref slots parent-index))
  (define b (bomb-slot-motion parent))
  (define first-x (hi (ball-x b)))
  (define aligned-x (bitwise-and first-x #xf8))
  (define y (hi (ball-y b)))
  (define other (vector-ref slots (bitwise-xor parent-index 1)))
  (define pieces (if (active? other) 3 4))
  (define group (if (zero? parent-index) '(2 3 4 5) '(6 7 8 9)))
  (for ([ordinal (in-range pieces)] [index (in-list group)])
    (define slot (vector-ref slots index))
    (define fragment (bomb-slot-motion slot))
    (define x (+ (if (zero? ordinal) first-x aligned-x)
                 (bomb-u8 (bomb-session-bank s) 'BombFragmentXOffsets ordinal)))
    (define signed-y (bomb-u8 (bomb-session-bank s) 'BombFragmentYOffsets ordinal))
    (define x-index (* 2 (bitwise-and (arithmetic-shift (random-byte! (bomb-session-random
                                                                       s)) -1) 15)))
    (define vx-adjust
      (bomb-s16 (bomb-session-bank s) 'BombFragmentVelocityXAdjustments x-index))
    (define y-index (* 2 (bitwise-and (arithmetic-shift (random-byte! (bomb-session-random
                                                                       s)) -1) 15)))
    (set-ball-x! fragment (put-hi (ball-x fragment) x))
    (set-ball-y! fragment (put-hi (ball-y fragment) (+ y (if (>= signed-y 128) (- signed-y
                                                                                  256) signed-y))))
    (set-ball-vx! fragment (add-bytewise (ball-vx b) vx-adjust))
    (set-ball-vy! fragment (bomb-s16 (bomb-session-bank s) 'BombFragmentInitialVelocityY y-index))
    (set-ball-flags! fragment 1)
    (set-ball-gravity! fragment 24)
    (set-ball-floor! fragment 116)
    (set-bomb-slot-state! slot 6)
    (set-bomb-slot-kind! slot ordinal)
    (set-bomb-slot-fuse! slot 7))
  (set-ball-x! b (put-hi (ball-x b) aligned-x))
  (set-bomb-slot-state! parent 5)
  (set-bomb-slot-drawing! parent #f))

; wait-next! : bomb-slot? (integer-in 0 7) byte? -> void?
;   Decrements a fuse pause and enters the next object state when the byte reaches zero or wraps
;   negative.
(define (wait-next! slot next wait-base)
  (define n (u8 (sub1 (bomb-slot-wait slot))))
  (set-bomb-slot-wait! slot n)
  (when (or (zero? n) (>= n 128))
    (set-bomb-slot-state! slot next)
    (set-bomb-slot-wait! slot wait-base)))

; fragment-hit! : bomb-session? (integer-in 0 9) bomb-slot? (or/c #f (-> symbol? (or/c #f byte?) (or/c
;     #f symbol?) (or/c #f symbol?) (or/c #f exact-nonnegative-integer?) exact-nonnegative-integer?
;     exact-nonnegative-integer? exact-nonnegative-integer? void?)) -> void?
;   Tests the last drawn fragment against published body coverage and starts the first knockdown,
;   reversing the fragment's velocity.
(define (fragment-hit! s index slot trace)
  (define drawing (bomb-slot-drawing slot))
  (when (and drawing (not (bomb-session-hit? s))
             (bomb-overlap? (bomb-contacts-body (bomb-session-contacts s))
                            (bomb-fragment (bomb-session-bank s)
                                           (bomb-drawing-kind drawing)
                                           (bomb-drawing-phase drawing))
                            (bomb-drawing-x drawing) (bomb-drawing-y drawing) 9))
    (define b (bomb-slot-motion slot))
    (define choice (bitwise-xor (if (negative? (ball-vx b)) 1 0)
                                (bomb-actor-facing (bomb-session-actor s))))
    (set-bomb-session-hit?! s #t)
    (sound-note-bomb-hit! (bomb-session-sound s) index #:trace trace)
    (bomb-actor-hit! (bomb-session-actor s) (+ #x11 choice))
    (set-ball-vx! b (s16 (- (ball-vx b))))
    (set-ball-vy! b (s16 (- (ball-vy b))))))

; service-slot! : bomb-session? (integer-in 0 9) bomb-slot? (or/c #f (-> symbol? (or/c #f byte?) (or/c
;     #f symbol?) (or/c #f symbol?) (or/c #f exact-nonnegative-integer?) exact-nonnegative-integer?
;     exact-nonnegative-integer? exact-nonnegative-integer? void?)) -> void?
;   Advances one bomb's waiting/burning states or one fragment's contact, motion and spin.
(define (service-slot! s index slot trace)
  (define state (bitwise-and (bomb-slot-state slot) 7))
  (define b (bomb-slot-motion slot))
  (case state
    [(1 2 3 4)
     (kick-old! s slot trace)
     (case state
       [(1) (wait-next! slot 2 (bomb-session-wait-base s))]
       [(2 4)
        (when (zero? (bitwise-and (bomb-session-master s) 3))
          (set-bomb-slot-fuse! slot (u8 (add1 (bomb-slot-fuse slot))))
          (cond [(and (= state 2) (>= (s8 (bomb-slot-fuse slot)) 26))
                 (if (zero? (bomb-slot-wait slot))
                     (explode! s index)
                     (set-bomb-slot-state! slot 3))]
                [(and (= state 4) (> (s8 (bomb-slot-fuse slot)) 35))
                 (explode! s index)]))]
       [(3) (wait-next! slot 4 (bomb-session-wait-base s))])
     (when (active? slot)
       (unless (= (bomb-slot-state slot) 5) (move! s index slot trace)))]
    [(6)
     (fragment-hit! s index slot trace)
     (when (active? slot)
       (move! s index slot trace)
       (when (active? slot)
         (define step (bomb-u8 (bomb-session-bank s) 'BombFragmentSpinSteps
                               (+ (* 4 (bitwise-and index 3))
                                  (bitwise-and (bomb-session-master s) 3))))
         (set-bomb-slot-fuse! slot
                              (bitwise-and (+ (bomb-slot-fuse slot)
                                              (if (= step #xff) -1 step)) 7))
         (set-bomb-slot-drawing!
          slot (bomb-drawing (slot-x slot) (slot-y slot)
                             (bomb-slot-kind slot) (bomb-slot-fuse slot)))))]))

; service-objects! : bomb-session? (or/c #f (-> symbol? (or/c #f byte?) (or/c #f symbol?) (or/c #f
;     symbol?) (or/c #f exact-nonnegative-integer?) exact-nonnegative-integer?
;     exact-nonnegative-integer? exact-nonnegative-integer? void?)) -> void?
;   Visits active objects in slot order, records their count and attempts spawning until the fighter
;   is hit.
(define (service-objects! s trace)
  (define active 0)
  (for ([slot (in-vector (bomb-session-slots s))] [index (in-naturals)])
    (when (active? slot)
      (set! active (add1 active))
      (service-slot! s index slot trace)))
  (set-bomb-session-active-count! s active)
  (unless (bomb-session-hit? s) (spawn! s #f)))

; prepare-foreground! : bomb-session? (integer-in 0 31) (or/c #f (-> symbol? (or/c #f byte?) (or/c #f
;     symbol?) (or/c #f symbol?) (or/c #f exact-nonnegative-integer?) exact-nonnegative-integer?
;     exact-nonnegative-integer? exact-nonnegative-integer? void?)) -> void?
;   Prepares the next fighter pose, contact masks and explosion images without publishing them yet.
(define (prepare-foreground! s code trace)
  (define actor (bomb-session-actor s))
  (unless (bomb-session-hit? s) (bomb-actor-input! actor code))
  ;; $C730: keep the final reaction pose while the remaining objects drain.
  (unless (and (bomb-session-hit? s)
               (fighter-recovery? (bomb-actor-fighter actor)))
    (bomb-actor-advance! actor))
  (bomb-contacts-prepare! (bomb-session-contacts s) (bomb-session-fight-bank s)
                          (bomb-session-bank s) actor)
  (set-bomb-session-prepared-pose! s (bomb-actor-pose actor))
  (set-bomb-session-prepared-x! s (bomb-actor-x actor))
  (set-bomb-session-prepared-facing! s (bomb-actor-facing actor))
  (define blasts
    (for/list ([index '(0 1)]
               #:do [(define slot (vector-ref (bomb-session-slots s) index))]
               #:when (and (active? slot) (= (bomb-slot-state slot) 5)))
      (define cursor (bomb-slot-cursor slot))
      (define x (- (hi (ball-x (bomb-slot-motion slot))) 8))
      (when (zero? cursor)
        (sound-request! (bomb-session-sound s) 'foreground #x10
                        #:source 'blast #:slot index #:trace trace))
      (set-bomb-slot-cursor! slot (add1 cursor))
      (if (or (>= cursor 9) (< x 16) (> x 151))
          (begin (retire! slot) #f)
          (bomb-blast x (+ #x49 cursor)))))
  (set-bomb-session-prepared-blasts! s (filter values blasts)))

; publish-foreground! : bomb-session? (or/c #f (-> symbol? (or/c #f byte?) (or/c #f symbol?) (or/c #f
;     symbol?) (or/c #f exact-nonnegative-integer?) exact-nonnegative-integer?
;     exact-nonnegative-integer? exact-nonnegative-integer? void?)) -> void?
;   Publishes prepared fighter and blast geometry, swaps collision masks and queues sounds for newly
;   visible poses.
(define (publish-foreground! s trace)
  (bomb-contacts-publish! (bomb-session-contacts s))
  (set-bomb-session-published-pose! s (bomb-session-prepared-pose s))
  (set-bomb-session-published-x! s (bomb-session-prepared-x s))
  (set-bomb-session-published-facing! s (bomb-session-prepared-facing s))
  (set-bomb-session-blasts! s (bomb-session-prepared-blasts s))
  (define pose (bomb-session-published-pose s))
  (unless (= pose (bomb-session-previous-pose s))
    (set-bomb-session-previous-pose! s pose)
    (define f (bomb-actor-fighter (bomb-session-actor s)))
    (define-values (id delay delayed-id)
      (pose-sound-selection (bomb-session-fight-bank s) pose
                            (fighter-flags f) (fighter-hit f)
                            (fighter-hit-this-pass? f)))
    (when delay
      (sound-queue-delayed! (bomb-session-sound s) delayed-id
                            #:ticks delay #:trace trace))
    (when id
      (sound-request! (bomb-session-sound s) 'foreground id
                      #:source 'pose #:slot (bomb-session-participant s)
                      #:trace trace)))
  (when (bomb-session-hit? s)
    (sound-note-reaction-pose! (bomb-session-sound s) pose #:trace trace)))

; finish! : bomb-session? (or/c 'success 'hit) -> void?
;   Captures a final turn summary and starts the success or hit result hold.
(define (finish! s outcome)
  (set-bomb-session-result!
   s (bomb-turn-summary (bomb-session-participant s) outcome
                        (bomb-session-spawned s) (bomb-session-kicks s)
                        (bomb-session-points s) (eq? outcome 'success)))
  (set-bomb-session-phase! s (if (eq? outcome 'success) 'success 'hit-hold))
  (set-bomb-session-hold! s (if (eq? outcome 'success) 100 75)))

;; ServiceBombBonusFrame returns only after publication. Callers must inspect
;; holds/outcomes before preparing the next frame, which can retire a blast.

; foreground-ready? : bomb-session? -> boolean?
;   Counts services until the next foreground publication, using four ticks normally and five after a
;   hit.
(define (foreground-ready? s)
  (set-bomb-session-foreground-wait! s (add1 (bomb-session-foreground-wait s)))
  (and (>= (bomb-session-foreground-wait s) (if (bomb-session-hit? s) 5 4))
       (begin (set-bomb-session-foreground-wait! s 0) #t)))

; advance-hold! : bomb-session? -> void?
;   Decrements the intro/result delay without letting it become negative.
(define (advance-hold! s)
  (set-bomb-session-hold! s (max 0 (sub1 (bomb-session-hold s)))))

; bomb-step! : bomb-session? (integer-in 0 31) [#:trace (or/c #f (-> symbol? (or/c #f byte?) (or/c #f
;     symbol?) (or/c #f symbol?) (or/c #f exact-nonnegative-integer?) exact-nonnegative-integer?
;     exact-nonnegative-integer? exact-nonnegative-integer? void?))] -> (or/c #f effect-intent?)
;   Performs one 50 Hz turn service, including sound promotion, object motion, foreground publication
;   and phase transitions.
(define (bomb-step! s code #:trace [trace #f])
  (unless (bomb-finished? s)
    (set-bomb-session-tick! s (add1 (bomb-session-tick s)))
    (set-bomb-session-master! s (u8 (add1 (bomb-session-master s)))))
  (define promoted (and (not (bomb-finished? s))
                        (sound-promote! (bomb-session-sound s) #:trace trace)))
  (unless (bomb-finished? s)
    (sound-advance-services! (bomb-session-sound s) #:trace trace)
    (case (bomb-session-phase s)
      [(intro)
       (advance-hold! s)
       (when (foreground-ready? s)
         (publish-foreground! s trace)
         (when (zero? (bomb-session-hold s))
           (set-bomb-session-phase! s 'play))
         (prepare-foreground! s code trace))]
      [(play)
       (service-objects! s trace)
       (when (foreground-ready? s)
         (publish-foreground! s trace)
         (when (zero? (bomb-session-active-count s))
           (cond [(bomb-session-hit? s) (finish! s 'hit)]
                 [(bomb-session-complete? s)
                  (award! s 'completion #x50 5000)
                  (finish! s 'success)]))
         (when (memq (bomb-session-phase s) '(play success))
           (prepare-foreground! s code trace)))]
      [(success)
       ;; Like intro, the success message runs ServiceBombBonusFrame, so
       ;; fighter controls remain active until the hold's final publication.
       (advance-hold! s)
       (when (foreground-ready? s)
         (publish-foreground! s trace)
         (if (zero? (bomb-session-hold s))
             (set-bomb-session-phase! s 'finished)
             (prepare-foreground! s code trace)))]
      [(hit-hold)
       (advance-hold! s)
       (when (zero? (bomb-session-hold s))
         (set-bomb-session-phase! s 'finished))])
    (set-bomb-session-revision! s (add1 (bomb-session-revision s))))
  (and promoted
       (struct-copy effect-intent
         (sound-program promoted (bomb-session-spawned s)
                        (bomb-session-tick s) (bomb-session-master s))
         [period 358])))

;; Boundary fixtures can set up the last blast without skipping its real
;; retirement, publication or result handling. These setters are test-only.
(module+ test-support
  (provide set-bomb-session-phase! set-bomb-session-spawned!
           set-bomb-session-complete?! set-bomb-session-foreground-wait!
           set-bomb-session-hit?! set-bomb-session-blasts!
           set-bomb-session-revision!))
