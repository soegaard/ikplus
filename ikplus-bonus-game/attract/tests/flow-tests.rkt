#lang racket/base

;;; Attract Mode / Phase and Generation Tests

;; Checks the idle-loop controller without creating title, fight or score models. The fixture
;; advances phases with explicit saved generations, making current and stale completion requests easy
;; to distinguish.
;;
;; Assertions verify the title/demo/scores cycle, rejection of old or wrong-phase work, cancellation
;; on manual takeover and deterministic reset behavior. This protects the transition protocol used by
;; asynchronous application callbacks independently of scene rendering or timing.
;;
;; Run with raco test; the tests use only attract-session values and returned scene actions.

(require rackunit "../session.rkt")

(test-case "Only the current phase and generation can advance the idle loop"
  (define s (make-attract-session #x1988))
  (check-false (attract-complete! s 0 'title-complete))
  (attract-activate! s)
  (define title (attract-session-generation s))
  (check-false (attract-complete! s title 'demo-complete))
  (check-eq? (attract-complete! s title 'title-complete) 'begin-demo)
  (check-false (attract-complete! s title 'title-complete))
  (define demo (attract-session-generation s))
  (check-false (attract-complete! s title 'demo-complete))
  (check-eq? (attract-complete! s demo 'demo-complete) 'begin-score-browser)
  (define scores (attract-session-generation s))
  (check-true (attract-current? s 'scores scores))
  (check-eq? (attract-complete! s scores 'scores-complete #:next-seed 456) 'begin-title)
  (check-false (attract-complete! s scores 'scores-complete #:next-seed 789))
  (check-equal? (attract-session-cycles s) 1)
  (check-equal? (attract-session-seed s) 456))

(test-case "A manual takeover invalidates the old generation, and R resets the demo sequence"
  (define s (make-attract-session 8))
  (attract-activate! s #:demo? #t)
  (check-eq? (attract-complete! s 1 'demo-complete) 'begin-score-browser)
  (check-eq? (attract-complete! s 2 'scores-complete #:next-seed 10) 'begin-title)
  (define first-title (attract-session-generation s))
  (attract-cancel! s)
  (check-eq? (attract-session-phase s) 'inactive)
  (check-false (attract-complete! s first-title 'title-complete))
  (attract-activate! s)
  (check-false (attract-complete! s first-title 'title-complete))
  (check-equal? (attract-session-seed s) 10)
  (attract-reset! s)
  (attract-activate! s)
  (check-equal? (attract-session-seed s) 8)
  (check-equal? (attract-session-cycles s) 0))
