#lang racket/base

;;; House Style Checker Tests
;; Fixtures remain strings so intentionally malformed examples are never game modules.
(require rackunit racket/string "../check-house-style.rkt")

; header : string?
;   Provides a valid module description before imports in each fixture.
(define header "#lang racket/base\n\n;;; Fixture\n;; Exercises the source checker.\n")

; good : string?
;   Covers multiline definitions, grouped values, structures and test submodules.
(define good
  (string-append
   header
   "\n; add : number? number? -> number?\n;   Adds two fixture values.\n"
   "(define (add a\n             b)\n  (+ a b))\n"
   "\n; left : (values integer? integer?)\n;   Binds the ordered fixture pair.\n"
   "(define-values (left right) (values 1 2))\n"
   "\n(struct point (x y))\n;; x and y are logical screen pixels.\n"
   "\n; text : string?\n;   Holds text that resembles a definition.\n"
   "(define text \"(define undocumented 1)\")\n"
   "; (define ignored 2)\n"
   "(module+ test\n\n  ; one : integer?\n  ;   Provides the test constant.\n"
   "  (define one 1))\n"))

(test-case "Reader-based checks recognize all documented forms"
  (check-equal? (check-source good) '()))
(test-case "Missing documentation, fields, tabs and long lines are reported"
  (check-not-equal? (check-source (string-append header "\n(define missing 1)\n")) '())
  (check-not-equal? (check-source (string-append header "\n(struct missing (x))\n")) '())
  (check-not-equal? (check-source (string-append good "\t\n")) '())
  (check-not-equal? (check-source (string-append good "; " (make-string 103 #\a))) '()))
(test-case "Nested test definitions and malformed syntax are checked"
  (check-not-equal? (check-source (string-append header "\n(module+ test (define missing 1))")) '())
  (check-not-equal? (check-source (string-append header "\n(define broken")) '()))

(test-case "Descriptions precede imports and contracts have a blank line above them"
  (check-not-equal?
   (check-source "#lang racket/base\n\n;;; Fixture\n(require racket/list)\n;; Too late.\n")
   '())
  (check-not-equal?
   (check-source (string-append header
                               "; value : integer?\n;   Holds a value.\n(define value 1)\n"))
   '()))
