#lang racket/base

;;; Fight / Score
;; Score/point awards and belt rank/color/name conversion.

(require "bank.rkt" "../game/number.rkt" "state.rkt")

(provide award-score! award-points! belt-rank belt-color belt-name)

; award-score! : any/c any/c -> void?
;   Applies award score to the supplied mutable state.
(define (award-score! state f)
  (when (zero? (fight-state-score-latch state))
    (define pending (fight-state-pending-score state))
    (define total (fighter-total-score f))
    (set-fight-state-score-latch! state pending)
    (set-fighter-round-score! f (bcd+ (fighter-round-score f) pending 4))
    (set-fighter-total-score!
     f (+ (arithmetic-shift (bcd+ (arithmetic-shift total -8) pending 4) 8)
          (bitwise-and total 255)))))

; award-points! : any/c any/c -> any/c
;   Applies award points to the supplied mutable state.
(define (award-points! state f)
  (define points (u8 (+ (fighter-points f) (fight-state-pending-points state))))
  (set-fighter-points! f (if (>= (s8 points) 7) 7 points)))

; belt-rank : any/c any/c -> any/c
;   Returns belt rank for the supplied state or lookup arguments.
(define (belt-rank bank total)
  (define prefix (s16 (arithmetic-shift total -8)))
  (let search ([rank 0])
    (if (and (< rank 23) (>= prefix (bank-u16 bank 'belts (+ #xa9e4 (* rank 2)))))
        (search (add1 rank)) rank)))

; belt-color : any/c any/c -> any/c
;   Returns belt color for the supplied state or lookup arguments.
(define (belt-color bank f)
  (define slot (fighter-slot f))
  (if (zero? (fighter-human f))
      (if (zero? slot) #xc00 #xe6e)
      ;; The blue human uses the white player's rank colour sequence.
      (bank-u16 bank 'belts (+ #xaad2 (if (= slot 1) 48 0)
                               (* 2 (belt-rank bank (fighter-total-score f)))))))

; belt-name : any/c any/c -> bytes?
;   Returns belt name for the supplied state or lookup arguments.
(define (belt-name bank total)
  (define offset (+ (- #xaa12 #xa9e4) (* 8 (belt-rank bank total))))
  (subbytes (bank-bytes bank 'belts) offset (+ offset 8)))
