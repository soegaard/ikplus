#lang racket/base

;;; Input / Keyboard and Controller Bonus Equivalence

;; Replays matching logical input through the keyboard and NES30 fixture paths into real ball and
;; bomb models. This verifies that common input encoding produces the same gameplay, beyond merely
;; matching sampled button bits.
;;
;; The ball case checks all D-pad diagonals against the shield state machine's resulting poses. The
;; bomb case uses a seeded session and Down presses separated by releases to compare accepted kicks.
;; Fixtures use original banks where required and avoid physical devices or GUI events.
;;
;; Run with raco test. A mismatch indicates that input translation, release gating or bonus input
;; consumption differs between the two supported control sources.

(require rackunit racket/list
         "fixtures.rkt" "../actions.rkt" "../profiles.rkt" "../state.rkt"
         "../../bonus/bomb/bank.rkt" "../../bonus/bomb/session.rkt" "../../fight/bank.rkt"
         "../../bonus/ball/session.rkt" "../../bonus/ball/shield.rkt")

(test-case "D-pad diagonals drive the same ball shield poses as the keyboard"
  (define (play source)
    (define input (make-game-input))
    (define feed (make-input-feed input source))
    (define session (make-bonus-session #f))
    (for/list ([direction '((up left) () (left) (down left) (up)
                                      (up right) () (right) (down right) (down))])
      (feed (apply pad-mask direction))
      (bonus-step! session (controls-shield-nibble (game-input-controls input)))
      (shield-state (bonus-session-defender session))))
  (define pad (play 'controller))
  (check-equal? pad (play 'keyboard))
  (check-true (>= (length (remove-duplicates pad)) 6)))

(test-case "NES30 Down with releases lands the same seeded bomb kick as the keyboard"
  (define bank (load-bomb-bank))
  (define fight-bank (load-fight-bank))
  (define (play source)
    (define input (make-game-input))
    (define feed (make-input-feed input source))
    (define s (make-bomb-session bank fight-bank))
    (for ([tick (in-range 300)] #:break (positive? (bomb-session-kicks s)))
      (feed (cond [(< tick 150) 0] [(< tick 186) pad-left]
                  [else (if (< (modulo tick 20) 12) pad-down 0)]))
      (bomb-step! s (controls-fight-code (game-input-controls input))))
    (check-equal? (bomb-session-kicks s) 1)
    (check-equal? (bomb-session-points s) 100)
    (list (bomb-diagnostics s) (bomb-take-awards! s)))
  (check-equal? (play 'controller) (play 'keyboard)))
