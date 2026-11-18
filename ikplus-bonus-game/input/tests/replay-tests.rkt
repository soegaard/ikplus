#lang racket/base

;;; Input / Tests / Replay Tests
;; Controller replay behavior and action routing.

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
