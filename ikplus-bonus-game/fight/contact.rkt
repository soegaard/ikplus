#lang racket/base

;;; Fight / Contact
;; Resolve fighter contact and attacks.

(require racket/vector "animation.rkt" "bank.rkt" "../game/number.rkt" "score.rkt" "state.rkt")

(provide (struct-out fight-contact) check-contacts! resolve-contact)

(struct fight-contact (attacker target attack-index shape lane geometry delta width
                                class score award recovery descriptor)
  #:transparent)
;; attacker : exact-integer?
;;   Attacker retained by the fight contact record.
;; target : exact-integer?
;;   Target retained by the fight contact record.
;; attack-index : exact-integer?
;;   Attack index retained by the fight contact record.
;; shape : exact-integer?
;;   Shape retained by the fight contact record.
;; lane : exact-integer?
;;   Lane retained by the fight contact record.
;; geometry : exact-integer?
;;   Geometry retained by the fight contact record.
;; delta : exact-integer?
;;   Delta retained by the fight contact record.
;; width : exact-integer?
;;   Width in the coordinate system of this record’s producer.
;; class : exact-integer?
;;   Class retained by the fight contact record.
;; score : exact-integer?
;;   Score retained by the fight contact record.
;; award : exact-integer?
;;   Award retained by the fight contact record.
;; recovery : exact-integer?
;;   Recovery retained by the fight contact record.
;; descriptor : exact-integer?
;;   Descriptor retained by the fight contact record.

; contact-byte : any/c any/c [exact-integer?] -> any/c
;   Returns contact byte for the supplied state or lookup arguments.
(define (contact-byte state address [index 0])
  (bank-u8 (fight-state-bank state) 'contact (+ address index)))

; attack-index : any/c any/c -> any/c
;   Returns attack index for the supplied state or lookup arguments.
(define (attack-index state pose)
  (for/first ([i (in-range 9 -1 -1)] #:when (= (contact-byte state #x74b0 i) pose)) i))

; anchor : any/c any/c -> any/c
;   Returns anchor for the supplied state or lookup arguments.
(define (anchor fighter offset)
  (u8 (+ (fighter-x fighter) (if (zero? (fighter-facing fighter)) offset (- 40 offset)))))

; resolve-contact : any/c any/c any/c any/c -> any/c
;   Returns resolve contact for the supplied state or lookup arguments.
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

; commit! : any/c any/c any/c any/c -> void?
;   Applies commit to the supplied mutable state.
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

; check-contacts! : any/c -> void?
;   Checks contacts in the supplied mutable state.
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
