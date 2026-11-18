#lang racket/base

;;; Fight / Pause
;; Original animated pause script, saved positions and six-body presentation.

;; $5B30..$5CC8: the pause routine borrows the live animation interpreter.
(require "animation.rkt" "../game/number.rkt" "random.rkt" "state.rkt" "../game/control-tables.rkt")

(provide (struct-out pause-display) enter-pause! advance-pause! pause-picture!
         leave-pause! toggle-pause-effects!)

(struct pause-display (saved cursors effects?) #:mutable #:transparent)
;; Fields are listed in constructor order.
;; saved: Saved retained by the pause display record.
;; cursors: Cursors retained by the pause display record.
;; effects?: Whether effects; updated only when the owning model changes it.
;; Mutable fields belong to the component that created the record.

; anchors : any/c
;   Holds anchors for the operations in this module.
(define anchors (scenery-table 'PauseStartPositions))

; script : any/c
;   Holds script for the operations in this module.
(define script (scenery-table 'PauseMoveSequence))

; copy-offsets : vector?
;   Holds copy offsets for the operations in this module.
(define copy-offsets '#(30 68 104))

; enter-pause! : any/c -> any/c
;   Enters pause in the supplied mutable state.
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

; advance-pause! : any/c -> void?
;   Advances pause in the supplied mutable state.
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

; pause-picture! : any/c -> fight-picture?
;   Applies pause picture to the supplied mutable state.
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

; leave-pause! : any/c -> void?
;   Leaves pause in the supplied mutable state.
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

; toggle-pause-effects! : any/c -> void?
;   Toggles pause effects in the supplied mutable state.
(define (toggle-pause-effects! state)
  (define pause (fight-state-pause state))
  (when pause
    (set-pause-display-effects?! pause (not (pause-display-effects? pause)))))
