#lang racket/base

;;; Bomb Bonus / Turn and Publication Regressions

;; Checks the bomb model's object schedule and foreground publication against original behavior.
;; Fixtures use validated bomb/fighter banks, seeded random streams and the session's restricted
;; test-support boundary helpers.
;;
;; Tests distinguish work masks from published masks, verify the first birth and following draw, and
;; allow intro movement without spawning. Movement/kick cases ensure one parent earns one award. Hit
;; and end-of-turn cases preserve earned points, drain fragments, clear the final blast on
;; publication and award completion once after all 32 births. A shared-random-stream case checks
;; actor/object draw ordering.
;;
;; Run with raco test; model state and exact mask digests provide evidence without a window or
;; physical controller.

(require rackunit "../actor.rkt" "../bank.rkt" "../contact.rkt" "../session.rkt"
         (submod "../session.rkt" test-support)
         "../../../audio/protocol.rkt" "../../../fight/bank.rkt" "../../../fight/state.rkt"
         "../../ball/world.rkt"
         "../../ball/session.rkt"
         "../../../game/random.rkt")

; bank : bomb-bank?
;   Validated original bomb artwork and motion tables shared by the test fixtures.
(define bank (load-bomb-bank))

; fight-bank : fight-bank?
;   Original fighter poses and animation streams used by the bomb-turn actor fixtures.
(define fight-bank (load-fight-bank))

; hex-digest : bytes? -> string?
;   Formats a byte string's SHA-256 digest for comparison with recorded fixture hashes.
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
  (check-eq? (bomb-session-phase s) 'intro)
  (check-equal? (bomb-session-hold s) 0)
  (check-equal? (bomb-session-spawned s) 0)
  ;; Hold expiry is observed when the in-flight foreground call publishes.
  (for ([_ (in-range 2)]) (bomb-step! s 15))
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
  (for ([_ (in-range 3)]) (bomb-step! s 15))
  (check-equal? (bomb-contacts-generation contacts) 1)
  (check-true (bytes=? (bomb-contacts-body contacts) first-body))
  (check-true (bytes=? (bomb-contacts-work-body contacts) prepared-body))
  (bomb-step! s 15)
  (check-equal? (bomb-contacts-generation contacts) 2)
  (check-true (bytes=? (bomb-contacts-body contacts) prepared-body)))

(test-case "Intro accepts movement and publishes it without spawning objects"
  (define s (make-bomb-session bank fight-bank))
  (for ([_ (in-range 149)]) (bomb-step! s 11))
  (check-eq? (bomb-session-phase s) 'intro)
  (check-true (< (bomb-actor-x (bomb-session-actor s)) 120))
  (check-true (< (bomb-session-published-x s) 120))
  (check-true (> (bomb-contacts-generation (bomb-session-contacts s)) 1))
  (check-equal? (bomb-session-spawned s) 0)
  (check-true (for/and ([slot (in-vector (bomb-session-slots s))])
                (zero? (ball-flags (bomb-slot-motion slot))))))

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
  (define fighter (bomb-actor-fighter (bomb-session-actor s)))
  (define recovery-pose #f)
  (for ([tick (in-range 5000)] #:break (bomb-finished? s))
    (bomb-step! s 15)
    (when recovery-pose
      (check-true (fighter-recovery? fighter))
      (check-equal? (fighter-pose fighter) recovery-pose)
      (check-equal? (fighter-hit fighter) 1))
    (when (and (bomb-session-hit? s) (fighter-recovery? fighter))
      (unless recovery-pose (set! recovery-pose (fighter-pose fighter)))))
  (check-true (bomb-finished? s))
  (check-true (bomb-session-hit? s))
  (check-equal? (bomb-turn-summary-outcome (bomb-session-result s)) 'hit)
  (check-equal? (bomb-session-spawned s) 6)
  (check-not-false recovery-pose)
  (check-equal? (bomb-session-published-pose s) recovery-pose)
  (check-not-false (memv (fighter-request fighter) '(#x11 #x12))))

(test-case "The last blast clears on publication before success or hit hold"
  (for ([hit? '(#f #t)])
    ;; Deliberate boundary fixture: the last parent's fragments have drained
    ;; before its final central-blast pose. All subsequent steps are real.
    (define s (make-bomb-session bank fight-bank))
    (set-bomb-session-phase! s 'play)
    (set-bomb-session-spawned! s 32)
    (set-bomb-session-complete?! s #t)
    (set-bomb-session-hit?! s hit?)
    (set-bomb-session-foreground-wait! s (if hit? 4 3))
    (define parent (vector-ref (bomb-session-slots s) 0))
    (set-bomb-slot-state! parent 5)
    (set-bomb-slot-cursor! parent 8)
    (set-ball-flags! (bomb-slot-motion parent) 1)
    (set-ball-x! (bomb-slot-motion parent) (* 80 256))
    (define pending-clear? #f)
    (define awards '())
    (for ([_ (in-range 20)] #:break (not (eq? (bomb-session-phase s) 'play)))
      (bomb-step! s 15)
      (when (and (zero? (bomb-session-active-count s))
                 (pair? (bomb-session-blasts s)))
        (set! pending-clear? #t)
        (check-eq? (bomb-session-phase s) 'play)
        (check-false (bomb-session-result s)))
      (set! awards (append awards (bomb-take-awards! s))))
    (check-true pending-clear?)
    (check-eq? (bomb-session-phase s) (if hit? 'hit-hold 'success))
    (check-equal? (bomb-session-blasts s) '())
    (check-equal? (bomb-turn-summary-outcome (bomb-session-result s))
                  (if hit? 'hit 'success))
    (check-equal? (map bonus-award-hundreds-bcd awards) (if hit? '() '(#x50)))
    (define x (bomb-session-published-x s))
    (for ([_ (in-range 110)] #:break (bomb-finished? s))
      (bomb-step! s 11)
      (check-equal? (bomb-session-blasts s) '())
      (check-equal? (bomb-take-awards! s) '()))
    (check-true (bomb-finished? s))
    (unless hit? (check-true (< (bomb-session-published-x s) x)))))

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
    (check-true (bomb-finished? s) (format "difficulty ~a: ~s" difficulty
                                           (bomb-diagnostics s)))
    (check-equal? (bomb-session-spawned s) 32)
    (check-false (bomb-session-hit? s))
    (check-equal? (bomb-session-points s) 5000)
    (check-equal? (map bonus-award-hundreds-bcd awards) '(#x50))))
