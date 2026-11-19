#lang racket/base

;;; Application / Startup Rollback and Close Test

;; Exercises a startup failure after art and window resources have been acquired, then verifies that
;; a later independent launch can still open and close normally. Injected launcher dependencies
;; provoke the failure through the real composition/startup path.
;;
;; The test retains the original error and inspects lifecycle behavior rather than replacing cleanup
;; with a stub. It uses temporary storage and Racket GUI resources, so it belongs to the native
;; application checks. Run with the game's collection paths and a GUI-capable environment; success
;; establishes that rollback does not leave callbacks or resources preventing a fresh window.

(require rackunit racket/class racket/file racket/gui/base "../launch.rkt")

(test-case "Startup rollback preserves the error and does not prevent a fresh window"
  (define directory (make-temporary-file "ikplus-lifetime-~a" 'directory))
  (define original-failure (exn:fail "injected controller startup failure"
                                    (current-continuation-marks)))
  (define result #f)
  (define done (make-semaphore))
  (dynamic-wind
   void
   (lambda ()
     (queue-callback
      (lambda ()
        (with-handlers ([exn:fail? (lambda (failure) (set! result failure))])
          (check-exn
           (lambda (failure) (eq? failure original-failure))
           (lambda ()
             (launch 'raster 'auto #f #f #:skip-title? #t #:sound? #f #:controller 'off
                     #:high-scores-file (build-path directory "scores.json")
                     #:open-controller
                     (lambda (#:mode mode #:guid guid #:mappings mappings #:all? all?)
                       (raise original-failure)))))
          (define window
            (launch 'raster 'auto #f #f #:skip-title? #t #:sound? #f #:controller 'off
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
     (when result (raise result)))
   (lambda () (delete-directory/files directory))))
