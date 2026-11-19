#lang racket/base

;;; Fight / Computer Opponent Decisions

;; Chooses targets and move requests for computer fighters during the fight scene. This is the
;; original table-driven policy: it reacts to the other fighters' current state instead of searching
;; possible future fights. Animation and contact resolution remain in animation.rkt and contact.rkt.
;;
;; The input is a mutable fight-state containing three fighter records, round difficulty and a
;; deterministic random source. Fighter slots 0, 1 and 2 mean white, red and blue. Move IDs and
;; probability thresholds are bytes read from the addressed segments in bank.rkt. pair-geometry in
;; state.rkt supplies an orientation code 0..7 and a distance bucket: the absolute signed-byte
;; separation of facing-adjusted anchors divided by four. The anchors themselves use two-pixel
;; horizontal units.
;;
;; Target selection uses signed round-point comparisons for zero or two humans, and the original
;; target-bias lookup for other human counts, with one fallback if the chosen fighter is already hit.
;; Move selection first respects the animation's interruptible flag. It then tries a probabilistic
;; response to a nearby threat or an initiative-driven approach/attack; a sufficiently long idle
;; period forces a proactive choice. Signed sentinel bytes, aliased table entries and the order of
;; random draws matter to replay fidelity.
;;
;; configure-ai! installs the round's repeating response, initiative and target-bias settings.
;; select-opponent returns a target slot. choose-ai-move returns a move byte or #f when no new
;; decision is accepted; it may consume random draws. update-ai! applies that decision only to a
;; computer fighter through select-request!, then clears the temporary request.

(require "animation.rkt" "bank.rkt" "../game/number.rkt" "random.rkt" "state.rkt")

(provide configure-ai! select-opponent choose-ai-move update-ai!)

; ai-byte : fight-state? exact-nonnegative-integer? [exact-nonnegative-integer?] -> byte?
;   Reads an original AI-table byte at an Amiga address plus an optional index.
(define (ai-byte state address [index 0])
  (bank-u8 (fight-state-bank state) 'ai (+ address index)))

; configure-ai! : fight-state? -> void?
;   Selects response, initiative and target-bias settings from the round's repeating eight-entry
;   tables.
(define (configure-ai! state)
  (define r (fight-state-round state))
  (define bank (fight-state-bank state))
  (define index (bitwise-and (fight-round-number r) 7))
  (define response (bank-u8 bank 'controls (+ #x6eec index)))
  (define initiative (bank-u8 bank 'controls (+ #x6ef4 index)))
  (define default (fight-round-difficulty r))
  (set-fight-round-response! r (if (zero? response) default response))
  (set-fight-round-initiative! r (if (zero? initiative) default initiative))
  (set-fight-round-target-bias! r (bank-u8 bank 'controls (+ #x6efc index))))

; select-opponent : fight-state? (integer-in 0 2) -> (integer-in 0 2)
;   Chooses an opponent using human count, scores, target bias and whether the preferred target is
;   already hit.
(define (select-opponent state slot)
  (define r (fight-state-round state))
  (define bank (fight-state-bank state))
  (define (opponent table index) (bank-u8 bank 'controls (+ table index)))
  (define (hit? index) (positive? (fighter-hit (fighter-at state index))))
  (cond
    [(memv (fight-round-human-count r) '(0 2))
     (define first (opponent #x6e5e slot))
     (define other (opponent #x6e61 slot))
     (define target
       (if (< (s8 (fighter-points (fighter-at state first)))
              (s8 (fighter-points (fighter-at state other))))
           other first))
     (if (hit? target) (opponent #x6e5e target) target)]
    [else
     (define offset (u8 (+ slot (* 3 (fighter-human (fighter-at state 1)))
                           (fight-round-target-bias r))))
     (define target (bank-u8 bank 'ai-targets (+ #x6fde offset)))
     (if (hit? target) (bank-u8 bank 'ai-targets (+ #x6fe4 offset)) target)]))

; proactive-move : fight-state? fighter? (integer-in 0 7) exact-nonnegative-integer? -> byte?
;   Chooses an approach or attack from original tables using distance, orientation, difficulty and
;   target hit state.
(define (proactive-move state target geometry q)
  (define rng (fight-state-random state))
  (cond
    [(positive? (fighter-hit target))
     (ai-byte state #x72f6 (bounded-choice! rng 12))]
    [(positive? (ai-byte state #x72ba geometry))
     (define index (bounded-choice! rng 12))
     (cond [(< q 8) (ai-byte state #x730f index)]
           [(< q 12) #x0e]
           [else (ai-byte state #x7303 index)])]
    [(>= q 10) (ai-byte state #x731b (bounded-choice! rng 12))]
    [else
     (define count (ai-byte state #x72b4 (fight-round-difficulty (fight-state-round state))))
     (ai-byte state #x7367 (+ (ai-byte state #x73d3 q) (bounded-choice! rng count)))]))

; response-move : fight-state? byte? byte? byte? (integer-in 0 7) -> (or/c #f byte?)
;   Tries the original probabilistic counter-move tables using response level, incoming move class and
;   orientation.
(define (response-move state level move class geometry)
  (define rng (fight-state-random state))
  (define folded (if (< geometry 4) geometry (- 7 geometry)))
  (define (try threshold-address mask)
    (define draw (random-byte! rng))
    (and (or (negative? (s8 level)) (>= draw (ai-byte state threshold-address level)))
         (ai-byte state #x7327 (u8 (+ (* 8 (+ (* 2 folded) class))
                                      (bitwise-and draw mask))))))
  (or (and (memv move '(2 5 6)) (try #x72a2 3))
      (try #x72a8 7)))

; choose-ai-move : fight-state? fighter? -> (or/c #f byte?)
;   Selects a counterattack or proactive move when the fighter's current animation permits a new
;   decision.
(define (choose-ai-move state f)
  (define r (fight-state-round state))
  (define target (fighter-at state (select-opponent state (fighter-slot f))))
  (define-values (geometry q) (pair-geometry f target))
  (define idle-route? (or (zero? (fighter-threat target)) (>= (fighter-hold target) 4)))
  (define move (fighter-active target))
  (define (initiative)
    (define level (fight-round-initiative r))
    (and (not (negative? (s8 level)))
         (>= (random-byte! (fight-state-random state)) (ai-byte state #x72ae level))
         (proactive-move state target geometry q)))
  (cond
    [(and (positive? (fighter-active f)) (not (flag? (fighter-flags f) #x10))) #f]
    [(and idle-route? (>= (fighter-idle f) 48)) (proactive-move state target geometry q)]
    [(and (not idle-route?) (< q 9))
     (define class (ai-byte state #x72d2 move))
     (or (and (not (negative? (s8 class)))
              (response-move state (fight-round-response r) move class geometry))
         (initiative))]
    [else (initiative)]))

; update-ai! : fight-state? fighter? -> void?
;   Applies a selected move to a computer fighter and clears the temporary request afterward.
(define (update-ai! state f)
  (when (zero? (fighter-human f))
    (define move (choose-ai-move state f))
    (when move
      (set-fighter-request! f move)
      (select-request! state f)
      (set-fighter-request! f 0))))
