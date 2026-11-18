#lang racket/base

;;; Application Lifetime Tests
;; Exercises a failed startup after art/window allocation and a subsequent normal close.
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
