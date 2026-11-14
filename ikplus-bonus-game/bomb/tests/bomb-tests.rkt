#lang racket/base

(require rackunit "../actor.rkt" "../bank.rkt" "../contact.rkt" "../session.rkt"
         "../../audio/protocol.rkt" "../../fight/bank.rkt" "../../fight/state.rkt"
         "../../physics/ikplus-ball-core.rkt"
         "../../physics/ikplus-bonus-session.rkt"
         "../../title/random.rkt")

(define bank (load-bomb-bank))
(define fight-bank (load-fight-bank))
(define (hex-digest data)
  (define digits "0123456789abcdef")
  (list->string
   (for*/list ([b (in-bytes (sha256-bytes data))]
               [n (in-list (list (arithmetic-shift b -4) (bitwise-and b 15)))])
     (string-ref digits n))))

(test-case "R24 complete published and work masks identify different fighter poses"
  (define actor (make-bomb-actor fight-bank 1 1))
  (define f (bomb-actor-fighter actor))
  (define contacts (make-bomb-contacts))
  (set-fighter-x! f 134)
  (set-fighter-facing! f 1)
  (set-fighter-pose! f #x0c)
  (bomb-contacts-prepare! contacts fight-bank bank actor)
  (bomb-contacts-publish! contacts)
  (set-fighter-pose! f #x3b)
  (bomb-contacts-prepare! contacts fight-bank bank actor)
  (check-equal? (hex-digest (bomb-contacts-body contacts))
                "f7ac549b25f5ad20c4fc53c85cb43d9f741b1a432704b52245f877686c1b7e53")
  (check-equal? (hex-digest (bomb-contacts-work-body contacts))
                "91d47543180c3d3f6a39fb0e16f535cd20bdf3da05cff6bad62882d974d6c89c")
  (check-true (bomb-overlap? (bomb-contacts-body contacts)
                              (bomb-fragment bank 0 1) 271 155 9)))

(test-case "First birth waits for 25 play services and is drawn on the next service"
  (define s (make-bomb-session bank fight-bank))
  (for ([_ (in-range 150)]) (bomb-step! s 15))
  (check-eq? (bomb-session-phase s) 'play)
  (for ([_ (in-range 24)]) (bomb-step! s 15))
  (check-equal? (bomb-session-spawned s) 0)
  (bomb-step! s 15)
  (check-equal? (bomb-session-spawned s) 1)
  (define parent (vector-ref (bomb-session-slots s) 0))
  (check-false (bomb-slot-drawing parent))
  (check-equal? (bomb-session-active-count s) 0)
  (check-equal? (arithmetic-shift (ball-x (bomb-slot-motion parent)) -8) 80)
  (bomb-step! s 15)
  (check-not-false (bomb-slot-drawing parent))
  (check-equal? (bomb-session-active-count s) 1))

(test-case "Foreground preparation does not replace the published contact mask"
  (define s (make-bomb-session bank fight-bank))
  (define contacts (bomb-session-contacts s))
  (define first-body (bytes-copy (bomb-contacts-body contacts)))
  (define prepared-body (bytes-copy (bomb-contacts-work-body contacts)))
  (check-equal? (bomb-contacts-generation contacts) 1)
  (for ([_ (in-range 150)]) (bomb-step! s 15))
  (for ([_ (in-range 3)]) (bomb-step! s 15))
  (check-equal? (bomb-contacts-generation contacts) 1)
  (check-true (bytes=? (bomb-contacts-body contacts) first-body))
  (check-true (bytes=? (bomb-contacts-work-body contacts) prepared-body))
  (bomb-step! s 15)
  (check-equal? (bomb-contacts-generation contacts) 2)
  (check-true (bytes=? (bomb-contacts-body contacts) prepared-body)))

(test-case "Actor and object scheduler consume the same bomb random stream"
  (define s (make-bomb-session bank fight-bank #:seed 17))
  (define before (bomb-session-rng-state s))
  (random-byte! (fight-state-random (bomb-actor-state (bomb-session-actor s))))
  (check-not-equal? (bomb-session-rng-state s) before))

(test-case "Ordinary left movement and Down footsweep kick a parent exactly once"
  (define s (make-bomb-session bank fight-bank))
  (define accepted '())
  (for ([tick (in-range 300)] #:break (positive? (bomb-session-kicks s)))
    (bomb-step! s (cond [(< tick 150) 15]
                        [(< tick 186) 11]
                        [else (if (< (modulo tick 20) 12) 13 15)]))
    (set! accepted (append accepted (bomb-take-awards! s))))
  (check-equal? (bomb-session-kicks s) 1)
  (check-equal? (bomb-session-points s) 100)
  (check-equal? (map bonus-award-hundreds-bcd accepted) '(1))
  (define kicked
    (for/first ([slot (in-vector (bomb-session-slots s))]
                #:when (= (ball-flags (bomb-slot-motion slot)) #x13)) slot))
  (check-not-false kicked)
  (check-equal? (ball-vy (bomb-slot-motion kicked)) -720)
  (check-equal? (ball-gravity (bomb-slot-motion kicked)) 48)
  (check-equal? (ball-vx (bomb-slot-motion kicked)) -256))

(test-case "Fragment collision drains a turn without deleting its earned scores"
  (define s (make-bomb-session bank fight-bank))
  (for ([tick (in-range 5000)] #:break (bomb-finished? s))
    (bomb-step! s 15))
  (check-true (bomb-finished? s))
  (check-true (bomb-session-hit? s))
  (check-equal? (bomb-turn-summary-outcome (bomb-session-result s)) 'hit)
  (check-equal? (bomb-session-spawned s) 6))

(test-case "No-contact lifecycle drains all 32 births and awards 5000 once"
  (for ([difficulty (in-range 8)])
    (define s (make-bomb-session bank fight-bank #:difficulty difficulty #:sound? #t))
    (define awards '())
    (for ([tick (in-range 9000)] #:break (bomb-finished? s))
      ;; Independent lifecycle fixture: disable only fighter contact, retaining
      ;; the real scheduler, movement, fuse, fragment and explosion paths.
      (bytes-fill! (bomb-contacts-body (bomb-session-contacts s)) 0)
      (define intent (bomb-step! s 15))
      (when intent (check-equal? (effect-intent-period intent) 358))
      (set! awards (append awards (bomb-take-awards! s))))
    (check-true (bomb-finished? s) (format "difficulty ~a: ~s" difficulty (bomb-diagnostics s)))
    (check-equal? (bomb-session-spawned s) 32)
    (check-false (bomb-session-hit? s))
    (check-equal? (bomb-session-points s) 5000)
    (check-equal? (map bonus-award-hundreds-bcd awards) '(#x50))))
