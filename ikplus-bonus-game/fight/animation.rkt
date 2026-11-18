#lang racket/base

;;; Fight / Animation
;; Original fighter move/pose interpreter and displacement.

(require "bank.rkt" "../game/number.rkt" "random.rkt" "state.rkt")

(provide force-move! select-request! update-animation! displaced-x)

; move-byte : any/c any/c any/c -> any/c
;   Returns move byte for the supplied state or lookup arguments.
(define (move-byte state address index)
  (bank-u8 (fight-state-bank state) 'moves (+ address index)))

; initialize-cursors! : any/c any/c any/c -> any/c
;   Applies initialize cursors to the supplied mutable state.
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

; force-move! : any/c any/c any/c -> any/c
;   Forces move in the supplied mutable state.
(define (force-move! state f move)
  (set-fighter-idle! f move)
  (initialize-cursors! state f move))

; select-request! : any/c any/c [#:trousers? boolean?] -> any/c
;   Selects request in the supplied mutable state.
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

; displaced-x : any/c any/c any/c any/c any/c -> any/c
;   Returns displaced x for the supplied state or lookup arguments.
(define (displaced-x x delta span facing direction)
  (define x1 (u8 ((if (zero? direction) + -) x delta)))
  (define right (u8 (+ x1 (if (zero? direction) span 40))))
  (define left (if (zero? direction) x1 (u8 (- right span))))
  (define bounded
    (cond [(<= left 17) (if (zero? facing) 17 (max 0 (- (u8 (+ 17 span)) 40)))]
          [(> right 174) (if (zero? facing) (u8 (- 174 span)) 134)]
          [else x1]))
  (if (>= bounded 208) 16 bounded))

; displace! : any/c any/c boolean? -> any/c
;   Applies displace to the supplied mutable state.
(define (displace! state f reverse?)
  (define delta (move-byte state #x9f28 (fighter-cursor f)))
  (define span (bank-u8 (fight-state-bank state) 'span (+ #x98a2 (fighter-pose f))))
  (define facing (fighter-facing f))
  (set-fighter-x! f (displaced-x (fighter-x f) delta span facing
                                 (bitwise-xor facing (if reverse? 1 0)))))

; apply-frame! : any/c any/c any/c -> any/c
;   Applies frame in the supplied mutable state.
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

; recover! : any/c any/c -> void?
;   Applies recover to the supplied mutable state.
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

; update-animation! : any/c any/c [#:trousers? boolean?] -> any/c
;   Updates animation in the supplied mutable state.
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
