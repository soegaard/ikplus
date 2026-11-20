#lang racket/base

;;; Application / Startup Rollback and Window Isolation

;; Exercises a startup failure after art and window resources have been acquired, then verifies that
;; a later independent launch can still open and close normally. Injected launcher dependencies
;; provoke the failure through the real composition/startup path.
;;
;; The test retains the original error and inspects lifecycle behavior rather than replacing cleanup
;; with a stub. It uses temporary storage and Racket GUI resources, so it belongs to the native
;; application checks. Run with the game's collection paths and a GUI-capable environment; success
;; establishes that rollback does not leave callbacks or resources preventing a fresh window.
;; A second case opens ball and bomb practice together. After one window closes, the other's timer
;; must still produce frames of its own scene; shared component state or premature resource cleanup
;; would stop rendering or replace that scene. Both cases disable audio and use temporary score files.

(require rackunit
         racket/class
         racket/file
         racket/gui/base
         "../launch.rkt")

(test-case "Startup rollback preserves the error and does not prevent a fresh window"
  (define directory (make-temporary-file "ikplus-lifetime-~a" 'directory))
  (define original-failure
    (exn:fail "injected controller startup failure" (current-continuation-marks)))
  (define result #f)
  (define done (make-semaphore))
  (dynamic-wind
   void
   (lambda ()
     (queue-callback
      (lambda ()
        (with-handlers ([exn:fail? (lambda (failure) (set! result failure))])
          (check-exn (lambda (failure) (eq? failure original-failure))
                     (lambda ()
                       (launch 'raster
                               'auto
                               #f
                               #f
                               #:skip-title? #t
                               #:sound? #f
                               #:controller 'off
                               #:high-scores-file (build-path directory "scores.json")
                               #:open-controller
                               (lambda (#:mode mode #:guid guid #:mappings mappings #:all? all?)
                                 (raise original-failure)))))
          (define window
            (launch 'raster
                    'auto
                    #f
                    #f
                    #:skip-title? #t
                    #:sound? #f
                    #:controller 'off
                    #:high-scores-file (build-path directory "scores.json")))
          (sleep/yield 0.1)
          (check-true (send window is-shown?))
          (send window on-close)
          (send window on-close)
          (sleep/yield 0.1)
          (check-false (send window is-shown?)))
        (semaphore-post done))
      #f)
     (yield (semaphore-peek-evt done))
     (when result
       (raise result)))
   (lambda () (delete-directory/files directory))))

(test-case "Closing one application leaves another application's scene and timer alive"
  (define directory (make-temporary-file "ikplus-two-windows-~a" 'directory))
  (define first-window #f)
  (define second-window #f)
  (define first-scenes '())
  (define second-scenes '())
  (define result #f)
  (define done (make-semaphore))
  (dynamic-wind
   void
   (lambda ()
     (queue-callback
      (lambda ()
        (with-handlers ([exn:fail? (lambda (failure) (set! result failure))])
          (set! first-window
                (launch 'raster
                        'auto
                        #f
                        #f
                        #:skip-title? #t
                        #:sound? #f
                        #:controller 'off
                        #:high-scores-file (build-path directory "ball-scores.json")
                        #:inspect-frame (lambda (scene _christmas _sound _pause _read-pixels)
                                          (set! first-scenes (cons scene first-scenes)))))
          (sleep/yield 0.1)
          (set! second-window
                (launch 'raster
                        'auto
                        #f
                        #f
                        #:bomb? #t
                        #:sound? #f
                        #:controller 'off
                        #:high-scores-file (build-path directory "bomb-scores.json")
                        #:inspect-frame (lambda (scene _christmas _sound _pause _read-pixels)
                                          (set! second-scenes (cons scene second-scenes)))))
          (sleep/yield 0.1)
          (check-not-false (member 'bonus first-scenes))
          (send first-window on-close)
          (check-false (send first-window is-shown?))
          (check-true (send second-window is-shown?))
          (define observed second-scenes)
          (define deadline (+ (current-inexact-monotonic-milliseconds) 5000))
          (let wait ()
            (when (and (eq? second-scenes observed)
                       (< (current-inexact-monotonic-milliseconds) deadline))
              (sleep/yield 0.05)
              (wait)))
          (check-false (eq? second-scenes observed) "the surviving timer must keep rendering")
          (check-true (andmap (lambda (scene) (eq? scene 'bomb)) second-scenes)))
        (when first-window
          (send first-window on-close))
        (when second-window
          (send second-window on-close))
        (semaphore-post done))
      #f)
     (yield (semaphore-peek-evt done))
     (when result
       (raise result)))
   (lambda () (delete-directory/files directory))))
