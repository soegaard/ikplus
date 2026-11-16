#lang racket/base

;; $5B30..$5CC8: the pause routine borrows the live animation interpreter.
(require "animation.rkt" "math.rkt" "random.rkt" "state.rkt" "../scenery/bank.rkt")

(provide (struct-out pause-display) enter-pause! advance-pause! pause-picture!
         leave-pause! toggle-pause-effects!)

(struct pause-display (saved cursors effects?) #:mutable #:transparent)

(define anchors (scenery-table 'PauseStartPositions))
(define script (scenery-table 'PauseMoveSequence))
(define copy-offsets '#(30 68 104))

(define (enter-pause! state)
  (define saved (make-vector 3))
  (for ([slot '(2 1 0)])
    (define f (fighter-at state slot))
    (vector-set! saved slot (cons (fighter-x f) (fighter-facing f)))
    (set-fighter-x! f (vector-ref anchors slot))
    (set-fighter-pose! f 0)
    (set-fighter-request! f (vector-ref script 0))
    (force-move! state f 0))
  (for ([slot '(2 1 0)]) (set-fighter-facing! (fighter-at state slot) 0))
  (define pause (pause-display saved (make-vector 3 0) #f))
  (set-fight-state-pause! state pause)
  (when (zero? (bitwise-and (random-byte! (fight-state-random state)) 1))
    (update-animation! state (fighter-at state 0))
    (update-animation! state (fighter-at state 0))
    (update-animation! state (fighter-at state 1)))
  pause)

(define (advance-pause! state)
  (define pause (fight-state-pause state))
  (for ([slot '(2 1 0)])
    (define f (fighter-at state slot))
    (when (bitwise-bit-set? (fighter-flags f) 4)
      (define cursor (vector-ref (pause-display-cursors pause) slot))
      (define move (vector-ref script cursor))
      (set-fighter-request! f move)
      (force-move! state f move)
      (set-fighter-request! f 0)
      (vector-set! (pause-display-cursors pause) slot (modulo (add1 cursor) 13))))
  (for ([slot '(2 1 0)]) (update-animation! state (fighter-at state slot))))

(define (pause-picture! state)
  (define bodies
    (for*/list ([slot '(2 1 0)] [copy '(0 1)])
      (define f (fighter-at state slot))
      (define pose (fighter-pose f))
      ;; DrawSelectedFighter visits each slot twice, including hit-mark phase.
      (when (and (<= #x24 pose #x2f) (positive? (fighter-hit-ticks f)))
        (set-fighter-mark-phase! f (modulo (add1 (fighter-mark-phase f)) 5)))
      (fight-body slot (u8 (+ (fighter-x f) (if (zero? copy) 0 (vector-ref copy-offsets slot))))
                  (fighter-facing f) pose (fighter-hit-ticks f) (fighter-mark-phase f)
                  (fighter-award-ticks f) (fighter-award-id f)
                  (fighter-award-slot f) (fighter-award-x f) (fighter-award-y f)
                  (fighter-burst? f) (fighter-burst-x f))))
  (fight-picture (fight-state-frame-counter state) bodies #f #f #f #f #f
                 (fight-round-number (fight-state-round state))
                 (fight-round-time (fight-state-round state))))

(define (leave-pause! state)
  (define pause (fight-state-pause state))
  (when pause
    (for ([slot '(2 1 0)])
      (define f (fighter-at state slot))
      (force-move! state f 0)
      (set-fighter-request! f 0)
      (set-fighter-x! f (car (vector-ref (pause-display-saved pause) slot)))
      (set-fighter-facing! f (cdr (vector-ref (pause-display-saved pause) slot))))
    (set-fight-state-pause! state #f)))

(define (toggle-pause-effects! state)
  (define pause (fight-state-pause state))
  (when pause
    (set-pause-display-effects?! pause (not (pause-display-effects? pause)))))
