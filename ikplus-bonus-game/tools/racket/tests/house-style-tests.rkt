#lang racket/base

;;; Tools / Racket / House Style Checker Tests

;; Tests the style checker's source inspection using short Racket programs stored as strings. Those
;; fixtures are deliberately incomplete or malformed in selected cases; they are passed to
;; check-source and are never instantiated as modules.
;;
;; The cases cover documented and undocumented definitions, multiline contracts, adjacent purpose and
;; field descriptions, units, submodules and local structures. Structure fixtures include mutable,
;; auto, inherited and FFI fields and wrapped union types. Quoted examples must be excluded from
;; structural checks, while tabs, long lines, misplaced introductions, missing blank lines and reader
;; errors must produce useful diagnostics.
;;
;; Run this module with raco test. The checks establish which source shapes the mechanical checker
;; recognises and rejects; they do not assess whether prose accurately explains the implementation.
;; The module exports no application API.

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
   "\n(struct point (x y))\n;; x : exact-integer?\n;;   Horizontal screen pixel.\n"
   ";; y : exact-integer?\n;;   Vertical screen pixel.\n"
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

(test-case "Every field needs both a type and a purpose in the adjacent comment block"
  (for ([body (in-list
               '("(struct point (x y))\n;; x : integer?\n;;   Horizontal pixel.\n"
                 "(struct point (x))\n;; x: Horizontal pixel.\n"
                 "(struct point (x))\n;; x : \n;;   Horizontal pixel.\n"
                 "(struct point (x))\n;; x : integer?\n"
                 "(struct point (x))\n\n;; x : integer?\n;;   Too far away.\n"))])
    (check-not-equal? (check-source (string-append header "\n" body)) '())))

(test-case "Mutable, automatic, inherited and FFI fields have named types"
  (check-equal?
   (check-source
    (string-append
     header
     "\n(struct voice (paula [instrument #:mutable] [ready? #:auto]) #:auto-value #f)\n"
     ";; paula : paula-voice?\n;;   Emulated channel state.\n"
     ";; instrument : (or/c #f mod-instrument?)\n;;   Selected instrument, or #f.\n"
     ";; ready? : boolean?\n;;   Whether playback is ready.\n"
     "\n(struct child voice (index))\n;; index : natural?\n;;   Playlist position.\n"
     "\n(struct tag child ())\n;; Inherits the fields documented on child and voice.\n"
     "\n(define-cstruct _guid ([data (_array _uint8 16)]))\n"
     ";; data : array?\n;;   Sixteen unsigned bytes identifying the controller.\n"))
   '()))

(test-case "Long union types may wrap before their purpose"
  (check-equal?
   (check-source
    (string-append header
                   "\n(struct event (payload))\n;; payload : (or/c #f symbol?\n"
                   ";;     campaign-match-over? fight-demo-finished?)\n"
                   ";;   Scene transition requested by this service.\n"))
   '()))

(test-case "Local structures are checked but quoted structures are data"
  (check-not-equal?
   (check-source (string-append good "\n(test-case \"fixture\" (struct local (x)))\n"))
   '())
  (check-equal?
   (check-source
    (string-append good
                   "\n(test-case \"fixture\"\n  (struct local (x))\n"
                   "  ;; x : integer?\n  ;;   Local fixture coordinate.\n  (void))\n"
                   "'(struct ignored (x))\n`(struct ignored-too (x))\n"
                   "(case 'struct [(struct define-cstruct) (void)])\n"))
   '()))

(test-case "An inherited declaration must document its own fields"
  (check-not-equal?
   (check-source (string-append header "\n(struct child parent (x))\n"
                               ";; Inherits its parent's documented fields.\n"))
   '()))
