#lang racket/base

;;; High Scores / Ranking and Initials Replays

;; Tests table qualification, browsing and joystick initials entry against original boundary
;; behavior. Fixtures use the default Top 50, a private fight presentation and five-bit input codes,
;; with bounded helpers advancing through message phases.
;;
;; Checks cover stable insertion, all wrapped score-byte-sum bypasses and the recorded Amiga sequence
;; entering AEX for 8900 points. Editor tests distinguish held/released Fire, repeat timing, space/Z
;; wrapping and masked clocks. Timeout must win over a simultaneous new press and save only the
;; accepted prefix. NES30 fixtures verify A/B share the editor's Fire latch and only the assigned
;; source edits initials.
;;
;; Run with raco test; no native controller, window or persistent score file is used.

(require "../../input/scene-actions.rkt")

(require rackunit "../../input/controller.rkt" "../bank.rkt" "../session.rkt" "../table.rkt"
         "../../fight/bank.rkt" "../../game/number.rkt" "../../fight/session.rkt"
         "../../fight/state.rkt"
         "../../input/actions.rkt" "../../input/players.rkt" "../../input/profiles.rkt"
         "../../input/tests/fixtures.rkt" "../../input/keyboard.rkt")

; defaults : (vectorof score-row?)
;   Original Top-50 table used as the baseline for qualification, entry or persistence checks.
(define defaults (make-default-highscore-table (load-highscore-bank)))

; bank : fight-bank?
;   Original fighter data used to animate and compose the high-score presentation.
(define bank (load-fight-bank))

; neutral : exact-integer?
;   Control byte with no directions or Fire pressed.
(define neutral #x0f)

; fire : exact-integer?
;   Control byte with Fire pressed and all directions released.
(define fire #x1f)

; fresh-entry : [exact-nonnegative-integer?] -> highscore-session?
;   Creates a white-player initials attempt against the retail default table with a configurable total
;   score.
(define (fresh-entry [total #x8900])
  (make-highscore-entry defaults (make-fight-session bank) "candidate" 0 total))

; advance! : highscore-session? exact-nonnegative-integer? [(integer-in 0 31)] -> (or/c #f 'title
;     score-attempt?)
;   Runs a fixed number of score-screen services, retaining the latest non-false result.
(define (advance! s n [code neutral])
  (for/fold ([result #f]) ([_ (in-range n)])
    (or (highscore-step! s code) result)))

; enter-initials! : highscore-session? [(integer-in 0 31)] -> void?
;   Advances through qualification and verifies that the initials editor is active.
(define (enter-initials! s [code neutral])
  (advance! s 205 code)
  (check-eq? (highscore-session-phase s) 'initials))

(test-case "Default boundaries, stable insertion, qualification and all wrapped byte-sum bypasses"
  (for ([row (in-vector defaults)] [points (in-range 10000 4900 -100)])
    (check-equal? (* 100 (bcd->integer (score-row-score row))) points))
  (check-equal? (score-row-initials (vector-ref defaults 25)) #"\43\14\14")
  (for ([score '(#x0 #x50 #x51 #x52 #x89 #x100 #x6799)]
        [outcome '(byte-sum-bypass rejected rejected qualified qualified qualified
                                   byte-sum-bypass)]
        [row '(50 50 50 49 12 1 0)])
    (define candidate (prepare-highscore-candidate defaults "candidate" score))
    (check-eq? (score-candidate-outcome candidate) outcome)
    (check-equal? (score-candidate-index candidate) row))
  (for ([score '(#x6799 #x6898 #x6997 #x7090 #x7789 #x7888 #x7987 #x8080
                        #x8779 #x8878 #x8977 #x9070 #x9769 #x9868 #x9967)])
    (define candidate (prepare-highscore-candidate defaults "candidate" score))
    (check-eq? (score-candidate-outcome candidate) 'byte-sum-bypass)
    (check-equal? (score-row-initials (vector-ref (score-candidate-table candidate) 0))
                  (score-row-initials (vector-ref defaults 50))))
  (for ([index (in-range 50)])
    (define-values (first line) (highscore-candidate-viewport index))
    (check-equal? (+ first line) index)
    (check-equal? first (cond [(<= index 5) 0] [(< index 45) index] [else 45]))
    (check-equal? (length (highscore-visible-rows defaults first)) (if (= first 45) 5 6)))
  (for ([start (in-range 45 50)])
    (check-equal? (length (highscore-visible-rows defaults start)) (- 50 start))))

(test-case "The recorded Amiga joystick sequence enters AEX for 8,900 points"
  (define s (fresh-entry))
  (enter-initials! s)
  ;; R21 score-initials uses three 10-frame Fire holds and two 20-frame turns.
  (define submission
    (for/fold ([attempt #f]) ([tick (in-range 191)] #:break attempt)
      (define code (cond [(or (<= 60 tick 69) (<= 120 tick 129) (<= 180 tick 189)) fire]
                         [(<= 90 tick 109) #x07]
                         [(<= 150 tick 169) #x0b]
                         [else neutral]))
      (or (highscore-step! s code) attempt)))
  (check-equal? submission (score-attempt "candidate" #x89 #"\21\25\50"))
  (check-equal? (highscore-rank (highscore-session-table s) "candidate") 13)
  (check-equal? (score-row-initials (vector-ref (highscore-session-table s) 12))
                #"\21\25\50")
  (check-false (highscore-finalize! s))
  (highscore-step! s neutral)
  (check-eq? (highscore-session-phase s) 'acknowledge)
  (check-equal? (fighter-pose (fighter-at (highscore-session-fight s) 0)) #x31)
  (advance! s 39)
  (check-eq? (highscore-session-phase s) 'acknowledge)
  (highscore-step! s neutral)
  (check-eq? (highscore-session-phase s) 'after-entry-setup)
  (highscore-step! s neutral)
  (check-eq? (highscore-session-phase s) 'after-entry)
  (check-equal? (highscore-session-hold s) 100)
  (check-equal? (fighter-pose (fighter-at (highscore-session-fight s) 0)) #x30)
  (check-false (advance! s (- 511 (highscore-session-master s))))
  (check-eq? (highscore-step! s neutral) 'title)
  (check-false (highscore-step! s neutral)))

(test-case "Initials use released Fire, signed repeat, blank and Z wrapping, and clock masks"
  (define s (fresh-entry))
  (enter-initials! s fire)
  (define entry (highscore-session-entry s))
  (advance! s 10 fire)
  (check-equal? (initials-entry-position entry) 0)
  (highscore-step! s neutral)
  (advance! s 4 #x0b)
  (check-equal? (initials-entry-glyph entry) #x11)
  (highscore-step! s #x0b)
  (check-equal? (initials-entry-glyph entry) #x10)
  (advance! s 5 #x03)
  (check-equal? (initials-entry-glyph entry) #x2a)
  (advance! s 5 #x07)
  (check-equal? (initials-entry-glyph entry) #x10)
  (set-highscore-session-repeat! s 127)
  (highscore-step! s #x07)
  (check-equal? (initials-entry-glyph entry) #x10)
  (set-highscore-session-repeat! s 126)
  (highscore-step! s neutral)
  (check-equal? (highscore-session-repeat s) 0)
  (set-highscore-session-wraps! s 7)
  (set-highscore-session-master! s 125)
  (highscore-step! s fire)
  (check-equal? (initials-entry-accepted entry) #"\20\14\14")
  (check-equal? (highscore-session-master s) 6)
  (check-equal? (highscore-session-wraps s) 3)
  (check-equal? (initials-entry-glyph entry) #x11)
  (for ([tick '(23 24 31 0)] [color '(4 8 8 4)])
    (set-highscore-session-master! s tick)
    (check-equal? (highscore-view-color (highscore-presented-view s)) color)))

(test-case "Timeout wins over a fresh press and only saves the accepted prefix"
  (define s (fresh-entry))
  (enter-initials! s)
  (highscore-step! s fire)
  (advance! s 10 #x0b)
  (check-equal? (initials-entry-glyph (highscore-session-entry s)) #x2a)
  (set-highscore-session-master! s 255)
  (set-highscore-session-wraps! s 9)
  (check-equal? (highscore-step! s fire) (score-attempt "candidate" #x89 #"\21\14\14")))

(test-case
  "Rejection shows both original messages and then browses, while zero bypasses the first message"
  (for ([total '(#x2000 0)])
    (define s (fresh-entry total))
    (unless (zero? total)
      (advance! s 5)
      (check-equal? (fight-picture-message (fight-state-presented (highscore-session-fight
                                                                   s))) #x13)
      (advance! s 195))
    (check-eq? (highscore-session-phase s) 'practice-message)
    (advance! s 5)
    (check-equal? (fight-picture-message (fight-state-presented (highscore-session-fight s))) #x14)
    (check-equal? (advance! s 145)
                  (score-attempt "candidate" (arithmetic-shift total -8) #f))
    (check-true (highscore-browsing? s))
    (check-equal? (highscore-session-displayed-row s) 49)
    (check-false (highscore-finalize! s))))

(test-case
  "Browser pages publish independently of direction polling and stop at the source time limit"
  (define s (make-highscore-browser defaults (make-fight-session bank #:humans '(0 0 0))))
  (check-equal? (length (highscore-view-rows (highscore-presented-view s))) 1)
  (advance! s 11)
  (check-equal? (highscore-session-displayed-row s) 47)
  (for ([_ (in-range 20)]) (highscore-step! s neutral #:scroll 'down))
  (check-equal? (highscore-session-first-row s) 49)
  (check-eq? (highscore-session-phase s) 'browse-manual)
  (for ([_ (in-range 300)]) (highscore-step! s neutral #:scroll 'up))
  (check-equal? (highscore-session-displayed-row s) 0)
  (check-eq? (advance! s 1000) 'title)
  (check-equal? (fighter-pose (fighter-at (highscore-session-fight s) 0)) #x3f))

(test-case "NES30 A and B share one Fire state and only the assigned input reaches initials"
  (define s (fresh-entry))
  (define input (make-player-input))
  (define other (struct-copy controller-device nes30 [id 2]))
  (define seq 0)
  (define (observe! owner-buttons other-buttons [generation 1])
    (set! seq (add1 seq))
    (player-input-observe! input
                           (list (nes30-sample seq owner-buttons #:generation generation)
                                 (nes30-sample seq other-buttons #:device other
                                               #:generation (add1 generation)))))
  (define (step! a b)
    (observe! a b)
    (highscore-step! s (controls-fight-code (player-input-controls input 'keyboard 1))))
  (player-input-focus! input #t)
  (observe! 0 0)
  (enter-initials! s)
  (define entry (highscore-session-entry s))
  (step! 0 (pad-mask 'south))
  (check-equal? (initials-entry-position entry) 0)
  (step! (pad-mask 'south) 0)
  (step! (pad-mask 'south 'east) 0)
  (step! (pad-mask 'east) 0)
  (check-equal? (initials-entry-position entry) 1)
  (player-input-focus! input #f #:consume-keys? #t)
  (highscore-disarm! s)
  (player-input-focus! input #t)
  (step! (pad-mask 'east) 0)
  (check-equal? (initials-entry-position entry) 1)
  (step! 0 0)
  (step! (pad-mask 'east) 0)
  (check-equal? (initials-entry-position entry) 2)
  (check-eq? (scene-key-action 'title #\h #f) 'highscores)
  (define batch (observe! (pad-mask 'back) 0))
  (define select (source-edge-observation (car (input-batch-edges batch))))
  (check-eq? (controller-title-action select) 'highscores)
  (check-eq? (controller-highscore-action select #t #f) 'title)
  (check-false (controller-highscore-action select #f #f)))
