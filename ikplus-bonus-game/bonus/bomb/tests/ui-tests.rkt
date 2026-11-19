#lang racket/base

;;; Bomb Bonus / Native FPS Shortcut Check

;; Tests the bomb scene's FPS toggle through actual window key events and rendered pixels. The
;; simulation is frozen so a changed overlay can be distinguished from unrelated movement in the
;; scene.
;;
;; The fixture taps F and compares the HUD pixel region while verifying that the rest of the frozen
;; presentation remains intact. It uses the application eventspace and an explicit completion
;; semaphore to report the GUI test result.
;;
;; Invoke this file directly through the native test group. Ordinary raco test does not open its
;; window; the check intentionally follows the real application input/render path rather than
;; extracting procedures from the launcher.

(module+ main
  (require racket/class racket/file racket/gui/base racket/runtime-path
           rackunit rackunit/text-ui (submod "../../../main.rkt" test-support))

  ; tap : (is-a?/c canvas%) (or/c char? symbol?) -> void?
  ;   Runs against rendered pixels rather than evaluating functions taken from main.rkt.
  (define (tap canvas key)
    (send canvas on-char (new key-event% [key-code key]))
    (define release (new key-event% [key-code 'release]))
    (send release set-key-release-code key)
    (send canvas on-char release))

  ; fps-pixels : bytes? -> bytes?
  ;   Runs against rendered pixels rather than evaluating functions taken from main.rkt.
  (define (fps-pixels rgba)
    (apply bytes-append
           (for/list ([y (in-range 18 26)])
             (subbytes rgba (* 4 (+ (* y 320) 4)) (* 4 (+ (* y 320) 76))))))

  ; checks : rackunit-test-suite?
  ;   Checks the FPS shortcut against rendered bomb-scene pixels while simulation is frozen.
  (define checks
    (test-suite
      "Bomb HUD callbacks"
      (test-case "F changes the bomb FPS pixels and leaves the frozen scene intact"
        (define folder (make-temporary-file "ikplus-bomb-ui-~a" 'directory))
        (define window #f)
        (define frame #f)
        (dynamic-wind
         void
         (lambda ()
           (set! window
                 (launch 'raster 'auto #f #f #:bomb? #t #:sound? #f #:controller 'off
                         #:high-scores-file (build-path folder "scores.json")
                         #:inspect-frame
                         (lambda (scene holiday sounds? paused? read-pixels)
                           (when (and (eq? scene 'bomb) read-pixels)
                             (set! frame (read-pixels))))))
           (define canvas (car (send window get-children)))
           (sleep/yield 0.2)
           (tap canvas #\p)
           (sleep/yield 0.1)
           (check-pred bytes? frame)
           (define original (fps-pixels frame))
           (tap canvas #\f)
           (sleep/yield 0.1)
           (check-not-equal? original (fps-pixels frame))
           (tap canvas #\f)
           (sleep/yield 0.1)
           (check-equal? original (fps-pixels frame)))
         (lambda ()
           (when window (send window on-close))
           (delete-directory/files folder))))))

  ; done : semaphore?
  ;   Semaphore posted when the GUI-eventspace test run finishes.
  (define done (make-semaphore))

  ; failures : (or/c #f exact-nonnegative-integer?)
  ;   Result of the GUI test-suite run, or #f before the queued callback completes.
  (define failures #f)
  (queue-callback
   (lambda ()
     (dynamic-wind void (lambda () (set! failures (run-tests checks)))
                   (lambda () (semaphore-post done)))) #f)
  (yield (semaphore-peek-evt done))
  (exit (if (equal? failures 0) 0 1)))
