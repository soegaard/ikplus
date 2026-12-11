#lang racket/base

;;; Fight / Attack Contact Resolution

;; Resolves attacks between the three fighters using the original pose and collision tables. A
;; contact is a model event: this module decides its score and reaction, while the session's
;; publication order controls when that reaction is shown.
;;
;; fight-contact records the attacker and target slots, attack/shape indices, first overlapping
;; vertical lane, coarse horizontal geometry, packed-BCD score and reaction descriptor. Coordinates
;; and reach use two-pixel units with byte wrapping. Eligible attack poses are searched in reverse
;; table order, then up to six enabled lanes are tested against the target's collision shape.
;;
;; resolve-contact performs one candidate test and returns a fight-contact or #f. check-contacts!
;; scans the original directed pair order, applies accepted hits and follows the post-hit skip table.
;; Committing a hit updates points, score latches, recovery and impact/award markers and emits the
;; diagnostic contact event.

(require racket/vector "animation.rkt" "bank.rkt" "../game/number.rkt" "score.rkt" "state.rkt")

(provide (struct-out fight-contact) check-contacts! resolve-contact)

(struct fight-contact (attacker target attack-index shape lane geometry delta width
                                class score award recovery descriptor)
  #:transparent)
;; attacker : exact-integer?
;;   Fighter slot whose attack produced this contact.
;; target : exact-integer?
;;   Fighter slot receiving the hit and its recovery animation.
;; attack-index : exact-integer?
;;   Entry in the original ten-pose attack table.
;; shape : exact-integer?
;;   Target collision-shape index after special pose/attack substitutions.
;; lane : exact-integer?
;;   First matching vertical contact lane among the six lanes tested by the original routine.
;; geometry : exact-integer?
;;   Orientation and relative-side code returned by pair-geometry.
;; delta : exact-integer?
;;   Byte-wrapped separation used for the overlap test, in coarse horizontal units.
;; width : exact-integer?
;;   Allowed attack reach in two-pixel horizontal units.
;; class : exact-integer?
;;   Hit class, 2 for facing fighters or 1 otherwise; also the awarded round-point count.
;; score : exact-integer?
;;   Packed-BCD hundreds selected from the attack's score table.
;; award : exact-integer?
;;   Score-marker sprite ID selected for the struck fighter.
;; recovery : exact-integer?
;;   Hit-delay ticks selected for this attack and facing relation.
;; descriptor : exact-integer?
;;   Reaction move in the low seven bits, with bit 7 requesting an impact burst.

; contact-byte : fight-state? exact-nonnegative-integer? [exact-nonnegative-integer?] -> byte?
;   Reads a byte from an original contact table by Amiga address and optional index.
(define (contact-byte state address [index 0])
  (bank-u8 (fight-state-bank state) 'contact (+ address index)))

; attack-index : fight-state? byte? -> (or/c #f (integer-in 0 9))
;   Searches the attack-pose table from index nine downward, returning #f for a nonattacking pose.
(define (attack-index state pose)
  (for/first ([i (in-range 9 -1 -1)] #:when (= (contact-byte state #x74b0 i) pose)) i))

; anchor : fighter? byte? -> byte?
;   Converts a pose-relative offset to a byte-wrapped world anchor using the fighter's facing.
(define (anchor fighter offset)
  (u8 (+ (fighter-x fighter) (if (zero? (fighter-facing fighter)) offset (- 40 offset)))))

; resolve-contact : fight-state? fighter? fighter? (integer-in 0 9) -> (or/c #f fight-contact?)
;   Tests enabled attack lanes against the target shape and returns the first overlap's score and
;   reaction data, or #f.
(define (resolve-contact state a t index)
  (define raw (contact-byte state #x7544 (fighter-pose t)))
  (and
   (not (negative? (s8 raw)))
   (let ()
     (define-values (geometry q) (pair-geometry a t))
     (define pair (bitwise-and geometry 3))
     (define shape (cond [(and (= raw #x17) (= index 2)) #x23]
                         [(and (= raw #x13) (memv geometry '(0 7))) 0]
                         [else raw]))
     (define width (contact-byte state #x74cf index))
     (define mask (contact-byte state #x74c5 index))
     (define ax (anchor a (contact-byte state #x74bb index)))
     (for/or ([lane (in-range 6)] #:when (flag? mask (contact-byte state #x7515 lane)))
       (define offset (contact-byte state #x758d (u8 (+ (* 6 shape) lane))))
       (and
        (not (negative? (s8 offset)))
        (let* ([tx (anchor t offset)]
               [delta (u8 (case pair
                            [(0) (+ (- ax tx) width)]
                            [(1) (- ax tx)]
                            [(2) (- tx ax)]
                            [(3) (+ (- tx ax) width)]))]
               [two? (fighters-facing? geometry)])
          (and (<= 0 (s8 delta) width)
               (fight-contact
                (fighter-slot a) (fighter-slot t) index shape lane geometry delta width
                (if two? 2 1)
                (contact-byte state (if two? #x74d9 #x74e3) index)
                (contact-byte state (if two? #x74ed #x74f7) index)
                (contact-byte state (if two? #x7501 #x750b) index)
                (contact-byte state #x751c (+ (* 4 index) pair))))))))))

; commit! : fight-state? fighter? fighter? fight-contact? -> void?
;   Applies a resolved hit: awards points, starts recovery and knockdown, sets feedback markers and
;   emits a contact event.
(define (commit! state a t hit)
  (define slot (fighter-slot a))
  (define descriptor (fight-contact-descriptor hit))
  (define reaction (bitwise-and descriptor 127))
  (set-fight-state-pending-score! state (fight-contact-score hit))
  (set-fighter-award-id! t (fight-contact-award hit))
  (set-fighter-hit-ticks! t (fight-contact-recovery hit))
  (set-fighter-award-ticks! t (u8 (- (fight-contact-recovery hit) 25)))
  (set-fighter-hit! t (fight-contact-class hit))
  (set-fight-state-pending-points! state (fight-contact-class hit))
  (set-fighter-award-slot! t slot)
  (set-fighter-award-x! t (u8 (+ (fighter-x t) 12)))
  (set-fighter-award-y! t (+ #x79 (* 4 (fighter-slot t))))
  (set-fighter-wait-ticks!
   t (bank-u8 (fight-state-bank state) 'pairs
              (+ #x78cc (fight-round-difficulty (fight-state-round state)))))
  (set-fight-state-score-latch! state 0)
  (when (< slot 2) (set-fight-state-foreground! state slot))
  (set-fighter-hit-this-pass?! a #t)
  (award-score! state a)
  (award-points! state a)
  (set-fighter-burst?! t (flag? descriptor #x80))
  (set-fighter-burst-x! t (u8 (+ (fighter-x t) (if (zero? (fighter-facing t)) 4 22))))
  (set-fighter-request! t reaction)
  (force-move! state t reaction)
  (set-fight-state-last-contact! state hit)
  (define sink (fight-state-event-sink state))
  (when sink (sink 'contact hit)))

; check-contacts! : fight-state? -> void?
;   Scans the original ordered fighter pairs, resolves eligible attacks and skips pairs according to
;   the original post-hit table.
(define (check-contacts! state)
  (define fighters (fight-state-fighters state))
  (define holds (vector-map fighter-hold fighters))
  (define bank (fight-state-bank state))
  (define r (fight-state-round state))
  (for ([f (in-vector fighters)]) (set-fighter-hit-this-pass?! f #f))
  (let scan ([cursor 5])
    (when (>= cursor 0)
      (define a-slot (bank-u8 bank 'pairs (+ #x78c0 cursor)))
      (define a (fighter-at state a-slot))
      (define t (fighter-at state (bank-u8 bank 'pairs (+ #x78c6 cursor))))
      (define i (attack-index state (fighter-pose a)))
      (when (and i (negative? (s8 (fight-round-first-attack r))))
        (set-fight-round-first-attack! r a-slot))
      (define hit
        (and i (< (s8 (vector-ref holds a-slot)) 2) (zero? (fighter-hit t))
             (resolve-contact state a t i)))
      (when hit (commit! state a t hit))
      (scan (sub1 (if hit (bank-u8 bank 'pairs (+ #x78ba cursor)) cursor))))))
