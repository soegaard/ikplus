#lang racket/base

;;; Fight / Fighter Animation Interpreter

;; Interprets the original move streams that turn a fighter's requested action into poses,
;; displacement, turns and recovery. It mutates fighter records in fight-state; the session decides
;; when the resulting poses become visible.
;;
;; A move ID selects a range in parallel byte streams for pose IDs, displacement and flags. Each
;; fighter retains current/next cursors, hold and reversal state, and a coarse X anchor in two-pixel
;; units. Flag bits control turning, painter order, held frames, interruption and recovery. Byte
;; wrapping and edge clamps reproduce the original movement rules, including movement when a
;; reversible stream is traversed backward.
;;
;; force-move! starts a specified stream immediately. select-request! starts the requested move or an
;; idle variation, including the trousers gag. update-animation! advances, holds, reverses or
;; recovers one fighter according to input and flags. displaced-x exposes the horizontal wrapping and
;; arena-boundary calculation for callers and regression tests.

(require "bank.rkt" "../game/number.rkt" "random.rkt" "state.rkt")

(provide force-move! select-request! update-animation! displaced-x)

; move-byte : fight-state? exact-nonnegative-integer? exact-nonnegative-integer? -> byte?
;   Reads a byte from an original animation stream using its Amiga base address and index.
(define (move-byte state address index)
  (bank-u8 (fight-state-bank state) 'moves (+ address index)))

; initialize-cursors! : fight-state? fighter? byte? -> void?
;   Starts a move's animation stream and clears hold, reversal, turning and recovery state.
(define (initialize-cursors! state f move)
  (define start (move-byte state #x9e0a move))
  (set-fighter-active! f move)
  (set-fighter-cursor! f start)
  (set-fighter-next! f start)
  (set-fighter-held?! f #t)
  (set-fighter-hold! f 0)
  (set-fighter-reverse?! f #f)
  (set-fighter-reversible?! f #f)
  (set-fighter-turn! f 0)
  (set-fighter-flags! f 0)
  (set-fighter-previous-flags! f 0)
  (set-fighter-recovery?! f #f))

; force-move! : fight-state? fighter? byte? -> void?
;   Immediately starts a move and seeds its idle counter with the move ID.
(define (force-move! state f move)
  (set-fighter-idle! f move)
  (initialize-cursors! state f move))

; select-request! : fight-state? fighter? [#:trousers? boolean?] -> void?
;   Starts the requested move or selects idle animation, including the random and requested trousers
;   variation.
(define (select-request! state f #:trousers? [trousers? #f])
  (define move (fighter-request f))
  (cond [(positive? move) (force-move! state f move)]
        [else
         (define rng (fight-state-random state))
         (define idle (u8 (add1 (fighter-idle f))))
         (set-fighter-idle! f idle)
         ;; At $97D2 the T shortcut shares the original idle variation, $20.
         (define variation?
           (if (negative? (s8 idle))
               (< (bitwise-and (random-byte! rng) 127) 8)
               trousers?))
         (cond [variation?
                (set-fighter-idle! f (add1 (bitwise-and (random-byte! rng) 63)))
                (initialize-cursors! state f #x20)]
               [else (initialize-cursors! state f 0)])]))

; displaced-x : byte? byte? byte? (integer-in 0 1) (integer-in 0 1) -> byte?
;   Applies byte-wrapped horizontal movement and clamps the body span to the arena, respecting facing
;   and movement direction.
(define (displaced-x x delta span facing direction)
  (define x1 (u8 ((if (zero? direction) + -) x delta)))
  (define right (u8 (+ x1 (if (zero? direction) span 40))))
  (define left (if (zero? direction) x1 (u8 (- right span))))
  (define bounded
    (cond [(<= left 17) (if (zero? facing) 17 (max 0 (- (u8 (+ 17 span)) 40)))]
          [(> right 174) (if (zero? facing) (u8 (- 174 span)) 134)]
          [else x1]))
  (if (>= bounded 208) 16 bounded))

; displace! : fight-state? fighter? boolean? -> void?
;   Reads the current frame's displacement and pose span and updates the fighter's bounded horizontal
;   anchor.
(define (displace! state f reverse?)
  (define delta (move-byte state #x9f28 (fighter-cursor f)))
  (define span (bank-u8 (fight-state-bank state) 'span (+ #x98a2 (fighter-pose f))))
  (define facing (fighter-facing f))
  (set-fighter-x! f (displaced-x (fighter-x f) delta span facing
                                 (bitwise-xor facing (if reverse? 1 0)))))

; apply-frame! : fight-state? fighter? byte? -> void?
;   Applies turning, foreground-order and recovery flags, moves the fighter and advances its
;   next-frame cursor.
(define (apply-frame! state f flags)
  (when (flag? flags #x02)
    (set-fighter-facing! f (bitwise-xor (fighter-facing f) 1))
    (set-fighter-turn! f 1))
  (when (and (flag? flags 1) (< (fighter-slot f) 2))
    (set-fight-state-foreground! state (fighter-slot f)))
  (when (flag? flags #x20)
    (set-fighter-recovery?! f #t)
    (set-fighter-burst?! f #f))
  (displace! state f #f)
  (set-fighter-next! f (u8 (add1 (fighter-cursor f)))))

; recover! : fight-state? fighter? -> void?
;   Starts the appropriate get-up move once hit delay and human/AI recovery conditions allow it.
(define (recover! state f)
  (when (and (zero? (fighter-hit-ticks f))
             (if (zero? (fighter-human f))
                 (<= (fighter-wait-ticks f)
                     (bank-u8 (fight-state-bank state) 'span
                              (+ #x98f2 (fight-round-difficulty (fight-state-round state)))))
                 (or (positive? (fighter-request f)) (zero? (fighter-wait-ticks f)))))
    (define move (case (fighter-pose f) [(#x27) #x23] [(#x2b) #x24] [else #x25]))
    (set-fighter-request! f 0)
    (set-fighter-hit! f 0)
    (force-move! state f move)))

; update-animation! : fight-state? fighter? [#:trousers? boolean?] -> void?
;   Advances, holds or reverses a fighter's move stream according to input and frame flags, or
;   services recovery.
(define (update-animation! state f #:trousers? [trousers? #f])
  (cond [(fighter-recovery? f) (recover! state f)]
        [else
         (define (reselect!)
           (select-request! state f #:trousers? trousers?)
           (load-forward!))
         (define (load-forward!)
           (define at (fighter-cursor f))
           (define move (fighter-active f))
           (cond [(>= at (move-byte state #x9e0b move)) (reselect!)]
                 [else
                  (define pose (move-byte state #x9e34 at))
                  (define flags (move-byte state #xa01c at))
                  (set-fighter-pose! f (if (> (s8 pose) #x57) #x57 pose))
                  (set-fighter-previous-flags! f (fighter-flags f))
                  (set-fighter-flags! f flags)
                  (set-fighter-reversible?! f (flag? flags #x04))
                  (set-fighter-threat! f (bitwise-and flags #x40))
                  (cond
                    [(zero? (fighter-human f)) (apply-frame! state f flags)]
                    [(and (flag? flags #x08) (= (fighter-request f) move))
                     (when (zero? (fighter-hold f)) (displace! state f #f))
                     (when (< (fighter-hold f) 120)
                       (set-fighter-hold! f (add1 (fighter-hold f))))]
                    [(and (flag? flags #x08) (positive? (fighter-hold f)))
                     (set-fighter-hold! f 0)
                     (set-fighter-reverse?! f #f)
                     (set-fighter-reversible?! f #f)
                     (set-fighter-next! f (u8 (add1 at)))
                     (read-request!)]
                    [(and (flag? flags #x10) (not (fighter-held? f))
                          (or (memv move '(3 7)) (positive? (fighter-request f))))
                     (when (= move 7)
                       (set-fighter-x! f (u8 (+ (fighter-x f)
                                                (if (zero? (fighter-facing f)) -3 3)))))
                     (reselect!)]
                    [else (apply-frame! state f flags)])]))
         (define (read-request!)
           (set-fighter-facing! f (bitwise-and (fighter-facing f) 1))
           (set-fighter-human! f (bitwise-and (fighter-human f) 1))
           (when (positive? (fighter-human f))
             (unless (= (fighter-request f) (fighter-active f))
               (set-fighter-held?! f #f))
             (when (and (not (fighter-held? f)) (fighter-reversible? f))
               (set-fighter-reverse?! f #t)))
           (cond
             [(and (positive? (fighter-human f)) (fighter-reverse? f))
              (define at (u8 (sub1 (fighter-cursor f))))
              (set-fighter-cursor! f at)
              (cond [(< at (move-byte state #x9e0a (fighter-active f))) (reselect!)]
                    [else
                     (set-fighter-pose! f (move-byte state #x9e34 at))
                     (displace! state f #t)])]
             [else
              (set-fighter-cursor! f (fighter-next f))
              (if (zero? (fighter-active f)) (reselect!) (load-forward!))]))
         (read-request!)]))
