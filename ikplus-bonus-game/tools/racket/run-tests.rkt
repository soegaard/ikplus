#lang racket/base

;;; Tools / Racket / Run Tests
;; Runs explicitly classified model, presentation or native tests with the selected Racket.

;;; Subsystem Test Runner
;; Uses this Racket executable for every child and makes native opt-ins explicit.
(require json racket/cmdline racket/file racket/list racket/path racket/runtime-path racket/system)
(provide run-group)

; game-root : path?
;   Anchors the game root to this module, independent of the process working directory.
(define-runtime-path game-root "../..")

; suite-path : path?
;   Anchors the suite path to this module, independent of the process working directory.
(define-runtime-path suite-path "../../tests/suites.json")

; run-group : (or/c "model" "presentation" "native") -> boolean?
;   Runs every registered case in the group with the same executable; returns false if any child
;   fails.
(define (run-group group)
  (define entries (call-with-input-file suite-path read-json))
  (define selected (filter (lambda (row) (equal? (hash-ref row 'group) group)) entries))
  (unless (pair? selected) (error 'run-tests "empty group: ~a" group))
  (define executable (find-system-path 'exec-file))
  (define environment (environment-variables-copy (current-environment-variables)))
  (when (equal? group "native")
    (environment-variables-set! environment #"IKPLUS_TEST_SDL3" #"1")
    (displayln "Native group: GUI, Skia and SDL3 required; SDL virtual-controller gate enabled."))
  (parameterize ([current-environment-variables environment])
    (for/fold ([success? #t]) ([row (in-list selected)])
      (define path (build-path game-root (hash-ref row 'path)))
      (printf "~a: ~a\n" group (hash-ref row 'path))
      (flush-output)
      (define passed?
        (if (equal? (hash-ref row 'entry) "main")
            (system* executable path)
            (system* executable "-l" "raco" "--" "test" path)))
      (and passed? success?))))
(module+ main

  ; group : any/c
  ;   Initializes group before this component begins servicing events.
  (define group #f)
  (command-line #:once-any
                [("--model") "Run deterministic models, stores and worker fakes" (set!
                                                                                  group "model")]
                [("--presentation") "Run offscreen logical-pixel checks" (set! group
                                                                               "presentation")]
                [("--native") "Open bounded GUI checks and SDL virtual devices" (set! group
                                                                                      "native")]
                #:args () (void))
  (unless group (raise-user-error 'run-tests "choose --model, --presentation or --native"))
  (exit (if (run-group group) 0 1)))
