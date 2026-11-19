#lang racket/base

;;; Fight / Animated Pause Choreography

;; Recreates the Amiga pause dance by borrowing the live fighter animation interpreter, as in the
;; routines at $5B30..$5CC8. The fight session calls this at its normal publication boundaries while
;; the round clock is held.
;;
;; pause-display saves each fighter's coarse X anchor and facing, three cursors into a 13-move
;; script, and an effects-enable flag. The embedded anchors use two-pixel units; script entries are
;; move IDs. Each dancer advances to the next scripted move only at an interruptible animation frame.
;; Two displaced copies of each fighter make the six-body display.
;;
;; enter-pause! saves placement and starts staggered choreography. advance-pause! advances its moves,
;; and pause-picture! publishes the duplicated bodies. leave-pause! restores saved placement and idle
;; animation. toggle-pause-effects! controls whether the session may dispatch pose sounds during the
;; dance.

(require "animation.rkt" "../game/number.rkt" "random.rkt" "state.rkt")

(provide (struct-out pause-display) enter-pause! advance-pause! pause-picture!
         leave-pause! toggle-pause-effects!)

(struct pause-display (saved cursors effects?) #:mutable #:transparent)
;; saved : (vectorof (cons/c exact-integer? exact-integer?))
;;   Original coarse X anchors and facing bits for all three fighters, restored when pause ends.
;; cursors : (vectorof exact-nonnegative-integer?)
;;   Per-fighter indices into the repeating 13-move pause choreography.
;; effects? : boolean?
;;   Whether the pause animation is allowed to emit sound effects.

;;; Retail Pause Tables
;; These are the sixteen bytes at Amiga runtime addresses $5B30..$5B3F.
;; assets/scenery/manifest.json retains the extraction and hashes for offline checks;
;; the runtime reads these immutable vectors directly.

; anchors : (vectorof byte?)
;   Three bytes at $5B30, indexed by fighter slot 0..2, giving X anchors in two-pixel units.
(define anchors '#(76 56 36))

;; Entries are move IDs for the existing fighter animation interpreter. Each fighter
;; advances its own cursor only when animation flag bit 4 permits a move change,
;; then wraps from entry 12 to entry 0. These are moves, not one pose per service tick.

; script : (vectorof (integer-in 0 34))
;   Thirteen move-ID bytes at $5B33, in the repeating pause choreography's execution order.
(define script '#(22 22 22 22 0 4 12 23 4 0 34 10 22))

; copy-offsets : vector?
;   Additional coarse X offsets for the second copy of each pause dancer.
(define copy-offsets '#(30 68 104))

; enter-pause! : fight-state? -> pause-display?
;   Saves fighter placement, starts the pause choreography and applies the original random animation
;   stagger.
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

; advance-pause! : fight-state? -> void?
;   Selects each dancer's next scripted move at an interruptible frame and advances all three
;   animations.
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

; pause-picture! : fight-state? -> fight-picture?
;   Builds the six-body pause display from two copies of each fighter and advances applicable
;   hit-marker phases.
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

; leave-pause! : fight-state? -> void?
;   Returns fighters to idle at their saved positions and facings, then clears the pause state.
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

; toggle-pause-effects! : fight-state? -> void?
;   Enables or disables sound effects for the currently active pause choreography.
(define (toggle-pause-effects! state)
  (define pause (fight-state-pause state))
  (when pause
    (set-pause-display-effects?! pause (not (pause-display-effects? pause)))))
