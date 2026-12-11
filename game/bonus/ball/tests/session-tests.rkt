#lang racket/base

;;; Ball Bonus / Service Ordering Tests

;; Exercises the full bonus session with projectiles installed at specific contacts and motion
;; boundaries. The fixtures inspect model events, sound intents, published placements and
;; collision-plane updates to make per-tick ordering observable.
;;
;; Cases cover shield priority, multiple body hits in one scan, delayed cries, loose-shield
;; retirement and the final occupied-slot count before completion. Input must affect collision
;; geometry on the following tick, while a surviving shield request may replace a bounce on the
;; current tick. Seeded no-contact replays check that enabling audio does not change motion or
;; entropy.
;;
;; Run with raco test. The assertions target interactions between components rather than window
;; responsiveness or audible output.

(require rackunit racket/list
         "../session.rkt" "../world.rkt" "../shield.rkt"
         "../score.rkt" "../../common/sound.rkt" "../collision.rkt"
         "../../../audio/protocol.rkt")

; put-ball! : bonus-session? (integer-in 0 3) ball? -> void?
;   Installs a fixture projectile in a session's chosen ball slot.
(define (put-ball! session slot b)
  (vector-set! (world-balls (bonus-session-world session)) slot b))

; id : (or/c #f effect-intent?) -> (or/c #f byte?)
;   Extracts a returned sound command's effect ID, preserving #f when no command was emitted.
(define (id command) (and command (effect-intent-id command)))

(test-case "same-scan body collisions, contact flags, and continued motion"
  (define session (make-bonus-session #f #:sound? #t))
  (define w (bonus-session-world session))
  (put-ball! session 3 (make-ball #:x 95 #:vy-raw 200))
  (put-ball! session 2 (make-ball #:x 94 #:vy-raw 200))
  (define trace '())
  (define (record phase sound context source slot impact deflection delay)
    (set! trace (cons (list phase sound slot) trace)))
  (check-false (bonus-step! session 15 #:contacts '#(#f #f player player) #:trace record))
  (check-equal? (reverse trace) '((requested 17 3) (overwritten 17 3) (requested 3 2)))
  (check-equal? (map ball-vy (filter values (vector->list (world-balls w)))) '(-188 12))
  (check-equal? (map ball-flags (filter values (vector->list (world-balls w)))) '(19 19))
  (check-equal? (bonus-session-phase session) 'recovering)
  (check-equal? (shield-placement-y (bonus-shield session)) 149)
  (check-equal? (id (bonus-step! session 15 #:contacts '#(#f #f player player))) #x03)
  (check-equal? (shield-placement-y (bonus-shield session)) 148)
  (check-equal? (world-frame w) 2)
  (check-equal? (world-spawned w) 0)
  (check-false (bonus-step! session 15 #:contacts '#(#f #f player player))))

(test-case "each cry is programmed four ticks after its qualifying pose"
  (for ([vx '(128 -128)] [cry '(14 13)])
    (define session (make-bonus-session #f #:sound? #t))
    (put-ball! session 3 (make-ball #:x 98 #:vx-raw vx))
    (check-false (bonus-step! session 15 #:contacts '#(#f #f #f player)))
    (define commands
      (filter values (for/list ([_ (in-range 9)]) (bonus-step! session 15))))
    (check-equal? (map effect-intent-id commands) (list #x11 cry))
    (check-equal? (map effect-intent-tick commands) '(2 7))
    (check-equal? (bonus-session-phase session) 'draining)))

(test-case "detached shield retires silently at the retail Y bound in all held poses"
  (for ([state (in-range 7)])
    (define session (make-bonus-session #f #:sound? #t))
    (set-shield-state! (bonus-session-defender session) state)
    (put-ball! session 3 (make-ball #:x 100 #:vx-raw 0 #:gravity 0))
    (bonus-step! session 15 #:contacts '#(#f #f #f player))
    (define remove-at #f)
    (define commands
      (filter values
              (for/list ([t (in-range 1 45)])
                (define command (bonus-step! session 15))
                (when (and (not remove-at) (not (bonus-shield session)))
                  (set! remove-at t))
                command)))
    (check-equal? remove-at (vector-ref '#(34 29 22 29 34 29 22) state))
    (check-equal? (length commands) 2)
    (check-false (member #x03 (map effect-intent-id commands)))
    (check-false (bonus-finished? session))))

(test-case "last retired ball still counts for one pass, detached shield does not"
  (define session (make-bonus-session #f #:sound? #t))
  (put-ball! session 3 (make-ball #:x 182 #:vx-raw 256))
  (bonus-step! session 15 #:contacts '#(#f #f #f player))
  (check-equal? (bonus-session-active-count session) 1)
  (check-false (bonus-finished? session))
  (check-equal? (id (bonus-step! session 15)) #x11)
  (check-equal? (bonus-session-active-count session) 0)
  (check-true (bonus-finished? session))
  (check-not-false (bonus-shield session))
  (check-equal? (bonus-score-points (bonus-session-score session)) 0))

(test-case "published geometry drives shield priority and arrow input on the following tick"
  (define masks (load-visible-collision-masks))
  (for ([kind '(0 7)] [effect '(#x0f #x0b)])
    (define session (make-bonus-session masks #:sound? #t))
    (put-ball! session 3 (make-ball #:x 90 #:y 53 #:sprite kind #:phase 0))
    (define command (bonus-step! session 7))
    (check-false (world-hit? (bonus-session-world session)))
    (check-equal? (bonus-score-points (bonus-session-score session)) 100)
    (check-equal? (shield-state (bonus-session-defender session)) 5)
    (check-equal? (id command) effect)
    (check-equal? (effect-intent-tick command) 1)
    (check-false (bonus-step! session 15))))

(test-case "shield takes over a pending bounce without replaying either request"
  (define session (make-bonus-session #f #:sound? #t))
  (put-ball! session 3 (make-ball #:x 90 #:y 84 #:vy-raw 256))
  (check-false (bonus-step! session 15))
  (define hit (bonus-step! session 15 #:contacts '#(#f #f #f shield)))
  (check-equal? (id hit) #x0f)
  (check-equal? (effect-intent-tick hit) 2)
  (check-false (bonus-step! session 15)))

(test-case "an impact later in the scan can still overwrite a shield request"
  (define session (make-bonus-session #f #:sound? #t))
  (put-ball! session 3 (make-ball #:x 90 #:y 53))
  (put-ball! session 2 (make-ball #:x 97 #:y 52))
  (check-false (bonus-step! session 15 #:contacts '#(#f #f player shield)))
  (check-equal? (id (bonus-step! session 15)) #x11))

(test-case "unchanged seeded motion and entropy without contact, regardless of audio"
  (define game (make-bonus-session #f #:sound? #t))
  (define muted (make-bonus-session #f))
  (define core (make-world))
  (for ([_ (in-range 640)])
    (world-step! core)
    (bonus-step! game 15)
    (bonus-step! muted 15))
  (check-equal? (bonus-session-world game) core)
  (check-equal? (bonus-session-world muted) core)
  (check-equal? (world-spawned core) 7))

(test-case "moving, mirroring and removing targets updates the live bitplanes"
  (define masks (load-visible-collision-masks))
  (define targets (make-collision-targets))
  (define w (make-world))
  ;; These two positions come from independent pixel tests of pose 42
  ;; and the front shield. Slot 0 changes with the fighter, slot 1 with
  ;; the shield. Clear each plane independently.
  (vector-set! (world-balls w) 0 (make-ball #:x 69 #:y 79))
  (vector-set! (world-balls w) 1 (make-ball #:x 90 #:y 53))
  (define shield (shield-placement 1 148 149))
  (update-collision-targets! targets masks (fighter-placement 42 112 96 #f) shield)
  (check-equal? (snapshot-bonus-contacts w masks targets) '#(player shield #f #f))
  (update-collision-targets! targets masks (fighter-placement 42 112 96 #t) shield)
  (check-equal? (snapshot-bonus-contacts w masks targets) '#(#f shield #f #f))
  (update-collision-targets! targets masks (fighter-placement 42 136 96 #f) #f)
  (check-equal? (snapshot-bonus-contacts w masks targets) '#(#f #f #f #f)))
