#lang racket

;;; Ball Bonus / Published Collision Planes

;; Reconstructs ball contact against separate fighter and shield coverage, following the original
;; $9376/$B97A painters and $1BDBA intersection routine. Coverage includes sprite mirroring and the
;; -32-pixel blitter adjustment. These planes reconstruct geometry from extracted art; they are not
;; emulator RAM captures, and mutable artwork, cleanup history and collision RAM remain unverified.
;;
;; Each plane is a 320-by-200 one-bit screen with 40 bytes per row. Ball masks are indexed by design
;; and phase. Aligned big-endian 32-bit intersections produce distinct fighter and shield bitfields;
;; shield coverage takes priority when both overlap. Cached target placements avoid repainting
;; unchanged masks.
;;
;; load-visible-collision-masks prepares the coverage bank. make-collision-targets and
;; update-collision-targets! maintain changing published geometry. snapshot-bonus-contacts classifies
;; contacts before movement; apply-retail-buffer-collisions! processes slots in descending order.
;; retail-collision-bits exposes the bitfields, while mask-contact? and apply-visible-collisions!
;; support geometric comparison and diagnostic callers.

(require json racket/runtime-path
         "world.rkt" "shield.rkt")

(provide load-visible-collision-masks
         mask-contact?
         apply-visible-collisions!
         apply-retail-buffer-collisions!
         retail-collision-bits
         make-collision-targets update-collision-targets!
         snapshot-bonus-contacts
         (struct-out collision-planes))

; saved-masks : path?
;   Packaged JSON coverage for visible ball, shield and fighter collision masks.
(define-runtime-path saved-masks "../../assets/provisional_collision_masks.json")

(struct coverage (width height rows) #:transparent)
;; width : exact-nonnegative-integer?
;;   Mask width in pixels.
;; height : exact-nonnegative-integer?
;;   Mask height in pixels.
;; rows : (vectorof exact-nonnegative-integer?)
;;   One integer bit mask per row, with the leftmost pixel in bit width - 1.
(struct collision-planes (fighter shield) #:transparent)
;; fighter : bytes?
;;   320 by 200 fighter-coverage bitplane, with 40 bytes per scanline.
;; shield : bytes?
;;   320 by 200 shield-coverage bitplane, with 40 bytes per scanline.
(struct masks (balls shields fighters planes) #:transparent)
;; balls : (vectorof (vectorof coverage?))
;;   Ball coverage indexed by design, then animation phase.
;; shields : (vectorof coverage?)
;;   Shield coverage indexed by left-side, front and right-side view.
;; fighters : (hash/c exact-integer? coverage?)
;;   Fighter pose number mapped to its coverage mask.
;; planes : (vectorof collision-planes?)
;;   Precomputed fighter/shield bitplanes indexed by shield state.
(struct collision-targets (planes [fighter #:mutable] [shield #:mutable]))
;; planes : collision-planes?
;;   Mutable bitplanes reused when the fighter or shield placement changes.
;; fighter : (or/c #f fighter-placement?)
;;   Last fighter placement drawn into the bitplanes; #f before drawing or when absent.
;; shield : (or/c #f shield-placement?)
;;   Last shield placement drawn into the bitplanes; #f before drawing or when absent.

; screen-width : exact-integer?
;   Width in pixels of the logical game display and its collision planes.
(define screen-width 320)

; screen-height : exact-integer?
;   Height in pixels of the logical game display and its collision planes.
(define screen-height 200)

; bitplane-row-bytes : exact-integer?
;   Byte stride for a 320-pixel row in a one-bit collision plane.
(define bitplane-row-bytes 40)

; empty-planes : -> collision-planes?
;   Allocates separate, cleared one-bit screen buffers for fighter and shield coverage.
(define (empty-planes)
  (collision-planes (make-bytes (* screen-height bitplane-row-bytes))
                    (make-bytes (* screen-height bitplane-row-bytes))))

; make-collision-targets : -> collision-targets?
;   Allocates empty collision planes with no cached fighter or shield placement.
(define (make-collision-targets)
  (collision-targets (empty-planes) #f #f))

;; A native 320x200 bitplane contains 8,000 bytes. The leftmost pixel of each
;; byte is bit 7, matching the 68000's big-endian longword intersections.

; mark-coverage! : bytes? coverage? exact-integer? exact-integer? [#:mirror? boolean?] -> void?
;   A native 320x200 bitplane contains 8,000 bytes.
(define (mark-coverage! plane shape left top #:mirror? [mirror? #f])
  (for* ([y (in-range (coverage-height shape))]
         [x (in-range (coverage-width shape))]
         #:when (opaque-at? shape x y mirror?))
    (define pixel-x (+ left x))
    (define pixel-y (+ top y))
    (when (and (<= 0 pixel-x) (< pixel-x screen-width)
               (<= 0 pixel-y) (< pixel-y screen-height))
      (define offset (+ (* bitplane-row-bytes pixel-y)
                        (quotient pixel-x 8)))
      (bytes-set! plane offset
                  (bitwise-ior (bytes-ref plane offset)
                               (arithmetic-shift #x80 (- (remainder pixel-x 8))))))))

; refresh-targets! : collision-targets? (vectorof coverage?) (hash/c exact-nonnegative-integer?
;     coverage?) (or/c #f fighter-placement?) (or/c #f shield-placement?) -> collision-planes?
;   Repaints each collision plane whose fighter or shield placement differs from the cached placement.
(define (refresh-targets! targets shields fighters fighter shield)
  (define planes (collision-targets-planes targets))
  (unless (equal? fighter (collision-targets-fighter targets))
    (define plane (collision-planes-fighter planes))
    (bytes-fill! plane 0)
    (when fighter
      (mark-coverage! plane (hash-ref fighters (fighter-placement-pose fighter))
                      (fighter-placement-x fighter) (fighter-placement-y fighter)
                      #:mirror? (fighter-placement-mirrored? fighter)))
    (set-collision-targets-fighter! targets fighter))
  (unless (equal? shield (collision-targets-shield targets))
    (define plane (collision-planes-shield planes))
    (bytes-fill! plane 0)
    (when shield
      (mark-coverage! plane (vector-ref shields (shield-placement-view shield))
                      (shield-placement-x shield) (shield-placement-y shield)))
    (set-collision-targets-shield! targets shield))
  planes)

; update-collision-targets! : collision-targets? masks? (or/c #f fighter-placement?) (or/c #f
;     shield-placement?) -> void?
;   Refreshes the fighter and shield collision planes from the supplied visible placements.
(define (update-collision-targets! targets collisions fighter shield)
  (refresh-targets! targets (masks-shields collisions) (masks-fighters collisions)
                    fighter shield)
  (void))

; make-planes : (vectorof coverage?) (hash/c exact-nonnegative-integer? coverage?) (integer-in 0 6) ->
;     collision-planes?
;   Builds immutable fighter and shield collision planes for one shield-state table entry.
(define (make-planes shields fighters state)
  (define held (shield state))
  (define planes
    (refresh-targets! (make-collision-targets) shields fighters
                      (held-fighter-placement held) (held-shield-placement held)))
  (collision-planes (bytes->immutable-bytes (collision-planes-fighter planes))
                    (bytes->immutable-bytes (collision-planes-shield planes))))

; read-coverage : (hash/c symbol? (or/c exact-positive-integer? (listof exact-nonnegative-integer?)))
;     -> coverage?
;   Decodes a JSON mask's dimensions and row bitsets into a coverage record.
(define (read-coverage h)
  (coverage (hash-ref h 'width) (hash-ref h 'height)
            (list->vector (hash-ref h 'rows))))

; load-visible-collision-masks : [path-string?] -> masks?
;   Loads ball, shield and fighter coverage and precomputes collision planes for every held-shield
;   state.
(define (load-visible-collision-masks [path saved-masks])
  (define doc (call-with-input-file path read-json))
  (define balls
    (list->vector
     (for/list ([design (in-list (hash-ref doc 'ball))])
       (list->vector (map read-coverage design)))))
  (define shields
    (vector (read-coverage (hash-ref (hash-ref doc 'shields) 'side_left))
            (read-coverage (hash-ref (hash-ref doc 'shields) 'front_small_logo))
            (read-coverage (hash-ref (hash-ref doc 'shields) 'side_right))))
  (define fighters
    (for/hash ([(name spec) (in-hash (hash-ref doc 'fighters))])
      (values (string->number (substring (symbol->string name) 8))
              (read-coverage spec))))
  (masks balls shields fighters
         (for/vector ([state (in-range shield-table-state-count)])
           (make-planes shields fighters state))))

; opaque-at? : coverage? exact-integer? exact-integer? [boolean?] -> boolean?
;   Tests a local mask pixel, returning #f outside its bounds and optionally reflecting it
;   horizontally.
(define (opaque-at? shape x y [mirrored? #f])
  (and (<= 0 x) (< x (coverage-width shape))
       (<= 0 y) (< y (coverage-height shape))
       (bitwise-bit-set? (vector-ref (coverage-rows shape) y)
                         (if mirrored? x (- (coverage-width shape) 1 x)))))

; mask-contact? : coverage? exact-integer? exact-integer? coverage? exact-integer? exact-integer?
;     [#:mirror-b? boolean?] -> boolean?
;   Tests whether two positioned coverage masks share an opaque screen pixel.
(define (mask-contact? a ax ay b bx by #:mirror-b? [mirror-b? #f])
  (for/or ([y (in-range (max ay by)
                        (min (+ ay (coverage-height a))
                             (+ by (coverage-height b))))])
    (for/or ([x (in-range (max ax bx)
                          (min (+ ax (coverage-width a))
                               (+ bx (coverage-width b))))])
      (and (opaque-at? a (- x ax) (- y ay))
           (opaque-at? b (- x bx) (- y by) mirror-b?)))))

;; Four native bitplane bytes form one big-endian 32-bit collision word.
;; Horizontal clipping is included for direct tests. The retail [119,270)
;; eligibility gate guarantees an in-bounds aligned 32-pixel read in play.

; plane-word : bytes? exact-integer? exact-integer? -> (integer-in 0 #xffffffff)
;   Four native bitplane bytes form one big-endian 32-bit collision word.
(define (plane-word plane y aligned-x)
  (for/fold ([word 0]) ([part (in-range 4)])
    (define pixel-x (+ aligned-x (* 8 part)))
    (define octet
      (if (and (<= 0 y) (< y screen-height)
               (<= 0 pixel-x) (< pixel-x screen-width))
          (bytes-ref plane (+ (* y bitplane-row-bytes)
                              (quotient pixel-x 8)))
          0))
    (bitwise-ior (arithmetic-shift word 8) octet)))

;; Returns the actual D0 (fighter) and D1 (shield) intersection bitfields.
;; $1BDBA: MASK = ROR32(OR(source plane words) << 16, blitter-X & 15).
;; Its aligned destination is 16*floor(blitter-X/16)-32 screen pixels.
;; The original loops over twelve rows, even though the provisional visible
;; atlas supplies only eleven. Its unknown twelfth row is currently zero.

; buffer-intersection-bits : coverage? exact-integer? exact-integer? collision-planes? -> (values
;     (integer-in 0 #xffffffff) (integer-in 0 #xffffffff))
;   Returns the actual D0 (fighter) and D1 (shield) intersection bitfields.
(define (buffer-intersection-bits projectile blitter-x top scene)
  (define aligned-x (- (* 16 (quotient blitter-x 16)) 32))
  (define shift (bitwise-and blitter-x 15))
  (for/fold ([fighter-bits 0] [shield-bits 0])
            ([row (in-range 12)])
    (define mask16
      (if (< row (coverage-height projectile))
          (vector-ref (coverage-rows projectile) row)
          0))
    (define mask32 (arithmetic-shift (arithmetic-shift mask16 16) (- shift)))
    (define y (+ top row))
    (values (bitwise-ior fighter-bits
                         (bitwise-and mask32
                                      (plane-word (collision-planes-fighter scene)
                                                  y aligned-x)))
            (bitwise-ior shield-bits
                         (bitwise-and mask32
                                      (plane-word (collision-planes-shield scene)
                                                  y aligned-x))))))

; contact-bits : ball? masks? collision-planes? -> (values (integer-in 0 #xffffffff) (integer-in 0
;     #xffffffff))
;   $C3B0 checks the X assembled for the blitter, before -32 correction.
(define (contact-bits b collisions planes)
  ;; $C3B0 checks the X assembled for the blitter, before -32 correction.
  (define blitter-x (ball-blitter-x b))
  (if (or (< blitter-x #x77) (>= blitter-x #x10e))
      (values 0 0)
      (buffer-intersection-bits
       (vector-ref (vector-ref (masks-balls collisions) (ball-sprite b))
                   (ball-phase b))
       blitter-x (ball-screen-y b)
       planes)))

; retail-collision-bits : ball? shield? masks? -> (values (integer-in 0 #xffffffff) (integer-in 0
;     #xffffffff))
;   Samples fighter and shield contact bits using the defender's precomputed shield-state planes.
(define (retail-collision-bits b defender collisions)
  (contact-bits b collisions (vector-ref (masks-planes collisions) (shield-state defender))))

; snapshot-bonus-contacts : world? masks? (or/c shield? collision-targets?) [#:player-hit? boolean?]
;     -> (vectorof (or/c #f 'shield 'player))
;   Classifies each eligible ball's contact before movement, giving shield coverage priority over the
;   fighter.
(define (snapshot-bonus-contacts world collisions targets #:player-hit? [player-hit? #t])
  (define planes
    (if (shield? targets)
        (vector-ref (masks-planes collisions) (shield-state targets))
        (collision-targets-planes targets)))
  (for/vector ([b (in-vector (world-balls world))])
    (and b (not (bitwise-bit-set? (ball-flags b) 1))
         (let-values ([(fighter-bits shield-bits)
                       (contact-bits b collisions planes)])
           (cond [(not (zero? shield-bits)) 'shield]
                 [(and player-hit? (not (zero? fighter-bits))) 'player]
                 [else #f])))))

; apply-retail-buffer-collisions! : world? shield? masks? [#:player-hit? boolean?] -> (listof (list/c
;     (or/c 'shield 'player) (integer-in 0 3)))
;   Visits balls in descending slot order, applies shield deflections or body hits and returns the
;   resulting events.
(define (apply-retail-buffer-collisions! world defender collisions
                                         #:player-hit? [player-hit? #t])
  (define events '())
  (for ([slot (in-range 3 -1 -1)])
    (define b (vector-ref (world-balls world) slot))
    (when (and b
               (zero? (bitwise-and (ball-flags b) #x02)))
      (define-values (fighter-bits shield-bits)
        (retail-collision-bits b defender collisions))
      (cond
        [(not (zero? shield-bits))
         (world-deflect! world slot)
         (set! events (cons (list 'shield slot) events))]
        [(and player-hit? (not (zero? fighter-bits)))
         (world-player-hit! world slot)
         (set! events (cons (list 'player slot) events))])))
  (reverse events))

;; Returns events as an ordered list '(shield SLOT) or '(player SLOT).
;; Original $C3B0..$C3BC gates unadjusted X in [119,270);
;; $BAE2 bypasses tests for
;; deflected ($13) projectiles; $BAEA handles shield D1 before fighter D0.

; apply-visible-collisions! : world? shield? masks? [#:player-hit? boolean?] -> (listof (list/c (or/c
;     'shield 'player) (integer-in 0 3)))
;   Returns events as an ordered list '(shield SLOT) or '(player SLOT).
(define (apply-visible-collisions! world shield collisions
                                   #:player-hit? [player-hit? #t])
  (define events '())
  (for ([slot (in-range 3 -1 -1)])
    (define b (vector-ref (world-balls world) slot))
    (when (and b
               (zero? (bitwise-and (ball-flags b) #x02)))
      (define x (ball-screen-x b))
      (define gate-x (ball-blitter-x b))
      (define y (ball-screen-y b))
      (when (and (>= gate-x 119) (< gate-x 270))
        (define ball-mask
          (vector-ref (vector-ref (masks-balls collisions) (ball-sprite b))
                      (ball-phase b)))
        (define shield-mask
          (vector-ref (masks-shields collisions) (shield-view-index shield)))
        (define fighter-mask
          (hash-ref (masks-fighters collisions) (shield-fighter-frame shield)))
        (cond
          [(mask-contact? ball-mask x y shield-mask
                          (shield-screen-x shield) (shield-screen-y shield))
           (world-deflect! world slot)
           (set! events (cons (list 'shield slot) events))]
          [(and player-hit?
                (mask-contact? ball-mask x y fighter-mask
                               (shield-fighter-screen-x shield)
                               (shield-fighter-screen-y shield)
                               #:mirror-b? (shield-fighter-mirrored? shield)))
           (world-player-hit! world slot)
           (set! events (cons (list 'player slot) events))]))))
  (reverse events))
