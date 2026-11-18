#lang racket/base

;;; Module Dependency Inventory
;; Reads imports and runtime paths without instantiating the inspected modules.
(require json racket/list racket/path racket/runtime-path "check-house-style.rkt")

; game-root : path?
;   Anchors the maintained runtime tree to the checker location.
(define-runtime-path game-root "../..")

; dependencies : any/c -> (listof string?)
;   Collects literal relative require paths while ignoring quoted example code.
(define (dependencies datum)
  (define found '())
  (define (visit value quoted?)
    (when (and (pair? value) (list? value) (not quoted?))
      (define head (car value))
      (cond
        [(memq head '(quote quasiquote syntax quasisyntax)) (void)]
        [else
         (when (eq? head 'require)
           (define (strings spec)
             (cond [(string? spec) (set! found (cons spec found))]
                   [(and (list? spec) (pair? spec) (eq? (car spec) 'submod))
                    (when (and (pair? (cdr spec)) (string? (cadr spec)))
                      (set! found (cons (cadr spec) found)))]
                   [(list? spec) (for-each strings spec)]))
           (for-each strings (cdr value)))
         (for-each (lambda (child) (visit child #f)) value)])))
  (visit datum #f)
  (remove-duplicates found))

; test-submodule? : any/c -> boolean?
;   Recognizes actual test submodules while ignoring quoted fixture and example data.
(define (test-submodule? datum)
  (and (list? datum) (pair? datum)
       (not (memq (car datum) '(quote quasiquote syntax quasisyntax)))
       (or (and (memq (car datum) '(module module+))
                (pair? (cdr datum)) (eq? (cadr datum) 'test))
           (ormap test-submodule? (cdr datum)))))
(module+ main

  ; root : path?
  ;   Selects the command-line tree, or the game tree when none is supplied.
  (define root
    (if (zero? (vector-length (current-command-line-arguments))) game-root
        (path->complete-path (vector-ref (current-command-line-arguments) 0))))
  (write-json
   (for/list ([path (in-list (maintained-racket-files root))])
     (define datum
       (call-with-input-file path
         (lambda (in) (parameterize ([read-accept-reader #t]) (read in)))))
     (hash 'path (path->string (find-relative-path root path))
           'requires (dependencies datum)
           'test_submodule (test-submodule? datum)))))
