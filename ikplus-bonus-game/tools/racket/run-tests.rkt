#lang racket/base

;;; Tools / Racket / Subsystem Test Runner

;; Runs the explicitly classified model, presentation or native suites in tests/suites.json. Each
;; registry row gives a relative module path, a group, and whether the entry point is the script's
;; main module or its raco test submodule. The runner resolves paths against the game tree.
;;
;; All children use the current Racket executable and a copy of the current environment, preserving
;; the chosen runtime and collection paths. Native runs additionally enable the SDL
;; virtual-controller test gate and announce their GUI, Skia and SDL3 requirements. Suites run
;; sequentially; a failed child contributes to the final failure result without preventing the
;; remaining registered suites from running.
;;
;; The exported run-group accepts a group name and returns true only if all selected children
;; succeed. The command-line entry point requires exactly one of --model, --presentation or --native
;; and maps the result to its process exit status. It never chooses native tests implicitly.

(require json racket/cmdline racket/file racket/list racket/path racket/runtime-path racket/system)
(provide run-group)

; game-root : path?
;   Root used to resolve registered test-suite paths.
(define-runtime-path game-root "../..")

; suite-path : path?
;   JSON registry grouping model, presentation and native test entry points.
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

  ; group : (or/c #f "model" "presentation" "native")
  ;   Required test-group selector; #f means no --model, --presentation or --native option was
  ;   supplied.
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
