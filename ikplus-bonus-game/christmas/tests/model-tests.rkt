#lang racket/base

;;; Christmas / Tests / Model Tests
;; XMAS activation and seasonal model behavior.

(require rackunit "../activation.rkt" "../state.rkt")

(test-case "XMAS takes fresh letters, allows Shift, and releases M for normal use"
  (define input (make-christmas-activation))
  (check-eq? (christmas-key! input #\m 0) 'pass)
  (check-eq? (christmas-key! input #\X 10) 'prefix)
  (check-eq? (christmas-key! input 'shift 30) 'pass)
  (check-eq? (christmas-key! input #\M 400) 'prefix)
  (check-eq? (christmas-key! input #\A 800) 'prefix)
  (check-eq? (christmas-key! input #\S 1000) 'toggle)
  (check-eq? (christmas-key! input #\s 1010) 'pass))

(test-case "A stale, modified, or interrupted prefix cannot toggle"
  (define input (make-christmas-activation))
  (check-eq? (christmas-key! input #\x 0) 'prefix)
  (check-eq? (christmas-key! input #\m 2001) 'pass)
  (check-eq? (christmas-key! input #\x 2002 #:modified? #t) 'pass)
  (check-eq? (christmas-key! input #\m 2003) 'pass)
  (check-eq? (christmas-key! input #\x 2500) 'prefix)
  (check-eq? (christmas-key! input #\x 2600) 'prefix)
  (check-eq? (christmas-key! input #\m 2800) 'prefix)
  (check-eq? (christmas-key! input #\return 2810) 'pass)
  (check-eq? (christmas-key! input #\a 2820) 'pass)
  (check-eq? (christmas-key! input #\x 2900) 'prefix)
  (christmas-reset-prefix! input)
  (check-eq? (christmas-key! input #\m 2901) 'pass))

(test-case "Snow and light phases follow accepted services while the notice has its own lifetime"
  (define state (make-christmas-state))
  (check-equal? (christmas-snapshot state) (christmas-view #f 0 0 #f))
  (christmas-set-enabled! state #t)
  (define before (christmas-snapshot state))
  (check-equal? before (christmas-view #t 1 0 "MERRY KICKMAS"))
  (for ([i (in-range 100)]) (christmas-step! state #:weather? #f))
  (check-equal? (christmas-snapshot state) (christmas-view #t 1 0 #f))
  (for ([i (in-range 25)]) (christmas-step! state))
  (check-equal? (christmas-light-phase (christmas-view-weather-tick
                                        (christmas-snapshot state))) 1)
  (define changed (christmas-snowfall 25))
  (check-not-equal? changed (christmas-snowfall 0))
  (check-equal? (christmas-snowfall 25) changed)
  (check-equal? (christmas-view-weather-tick before) 0)
  (christmas-set-enabled! state #f)
  (christmas-step! state)
  (check-equal? (christmas-snapshot state) (christmas-view #f 2 25 "CHRISTMAS OFF"))
  (christmas-set-enabled! state #t)
  (check-equal? (christmas-view-weather-tick (christmas-snapshot state)) 0))
