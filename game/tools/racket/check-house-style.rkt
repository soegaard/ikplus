#lang racket/base

;;; Tools / Racket / House Style Checker

;; Checks the mechanically verifiable parts of house-style.md across maintained Racket source. It
;; reads syntax with source locations rather than instantiating the inspected modules, so checking a
;; GUI, audio or command-line module does not run that module.
;;
;; The checker traverses definitions, units and submodules and inspects structure declarations,
;; including local structures; quoted fixture data is excluded. Source lines provide the adjacent
;; comments needed to check contracts, purpose descriptions and typed field explanations. Separate
;; checks cover introductory comments, heading placement, blank lines, tabs and the 102-character
;; line limit. These checks establish documentation structure; explaining purpose, representations
;; and algorithms accurately still requires review.
;;
;; check-source checks supplied text and returns issues, check-file reads and checks a path, and
;; maintained-racket-files enumerates the source tree while excluding generated/cache directories.
;; The command-line entry point reports issues for the maintained game tree and exits unsuccessfully
;; when any are found.

(require racket/file racket/list racket/path racket/port racket/runtime-path racket/string)
(provide check-source check-file maintained-racket-files)

; game-root : path?
;   Game source root whose maintained Racket files are checked for house-style conformance.
(define-runtime-path game-root "../..")

; ignored-directories : (listof string?)
;   Generated or repository-metadata directories excluded from maintained Racket source discovery.
(define ignored-directories '("compiled" "__pycache__" ".git"))

; maintained-racket-files : path-string? -> (listof path?)
;   Lists maintained Racket modules while excluding compiled files and tool caches.
(define (maintained-racket-files root)
  (sort
   (for/list ([path (in-directory root
                                  (lambda (path)
                                    (not (member (path->string (file-name-from-path path))
                                                 ignored-directories))))]
              #:when (equal? (path-get-extension path) #".rkt")) path)
   path<?))

; definition-forms : syntax? -> (listof syntax?)
;   Finds module, submodule and unit definitions without treating local expressions as APIs.
(define (definition-forms stx)
  (define elements (syntax->list stx))
  (cond
    [(or (not elements) (null? elements)) '()]
    [else
     (define tag (syntax-e (car elements)))
     (case tag
       [(module) (append-map definition-forms (cdddr elements))]
       [(module+) (append-map definition-forms (cddr elements))]
       [(begin #%module-begin) (append-map definition-forms (cdr elements))]
       [(define-unit)
        (cons stx (append-map definition-forms (cddr elements)))]
       [else
        (if (memq tag '(define define-values define-runtime-path define-runtime-path-list
                         define-syntax define-syntax-rule define-cstruct struct
                         define-signature define-state-link))
            (list stx) '())])]))

; binding-name : syntax? -> symbol?
;   Returns the documented binding name for a variable, function or grouped definition.
(define (binding-name stx)
  (define value (syntax->datum stx))
  (define id (cadr value))
  (let loop ([id id]) (if (pair? id) (loop (car id)) id)))

; structure-forms : syntax? -> (listof syntax?)
;   Finds structures, including local test fixtures, without inspecting quoted data.
(define (structure-forms stx)
  (define elements (syntax->list stx))
  (cond
    [(or (not elements) (null? elements)) '()]
    [else
     (case (syntax-e (car elements))
       [(quote quasiquote syntax quasisyntax) '()]
       [(struct define-cstruct)
        (if (and (>= (length elements) 3)
                 (identifier? (cadr elements))
                 (or (syntax->list (caddr elements))
                     (and (>= (length elements) 4)
                          (identifier? (caddr elements))
                          (syntax->list (cadddr elements)))))
            (list stx) '())]
       [else (append-map structure-forms elements)])]))

; structure-fields : syntax? -> (listof symbol?)
;   Extracts own fields, allowing inheritance, per-field options and FFI declarations.
(define (structure-fields stx)
  (define form (syntax->datum stx))
  (define fields (if (symbol? (caddr form)) (cadddr form) (caddr form)))
  (map (lambda (field) (if (pair? field) (car field) field)) fields))

; field-description? : string? symbol? -> boolean?
;   Requires a named type followed by a purpose; five-space continuations wrap long types.
(define (field-description? comments field)
  (regexp-match?
   (pregexp
    (string-append "(?m:^[ ]*;; " (regexp-quote (symbol->string field))
                   " : [^ \n][^\n]*\n(?:[ ]*;;     [^\n]+\n)*"
                   "[ ]*;;   [^ \n][^\n]*)"))
   comments))

; check-source : string? [any/c] -> (listof string?)
;   Checks reader-visible definitions, module descriptions, blank lines and source formatting
;   without evaluating code.
(define (check-source text [source 'source])
  (define failures '())
  (define (report line detail)
    (set! failures (cons (format "~a:~a: ~a" source line detail) failures)))
  (define lines (string-split text "\n" #:trim? #f))
  (for ([line (in-list lines)] [number (in-naturals 1)])
    (when (regexp-match? #rx"\t" line) (report number "tab character"))
    (when (> (string-length line) 102) (report number "line exceeds 102 characters")))
  (unless (regexp-match? #px"(?m:^;;; [^\n]+)" text)
    (report 1 "missing module heading"))
  (define heading (regexp-match-positions #px"(?m:^;;; [^\n]+)" text))
  (define imports (regexp-match-positions #px"(?m:^\\(require\\s)" text))
  (when (and heading imports (> (caar heading) (caar imports)))
    (report 1 "module heading must precede imports"))
  (define introduction (substring text 0 (if imports (caar imports) (string-length text))))
  (unless (regexp-match? #px"(?m:^;; [^\n]+)" introduction)
    (report 1 "missing module description before imports"))
  (with-handlers ([exn:fail:read? (lambda (e) (report 1 (exn-message e)))])
    (define in (open-input-string text))
    (port-count-lines! in)
    (define syntax (parameterize ([read-accept-reader #t]) (read-syntax source in)))
    (for ([form (in-list (definition-forms syntax))])
      (define start (sub1 (syntax-position form)))
      (define name (binding-name form))
      (define tag (car (syntax->datum form)))
      (define prefix (substring text 0 start))
      (define contract-pattern
        (pregexp (string-append "(?s:\n[ ]*\n[ ]*; " (regexp-quote (format "~a" name))
                                " : [^\n]+\n(?:[ ]*;[^\n]*\n)*[ ]*;   [^\n]+"
                                "(?:\n[ ]*;[^\n]*)*\n[ ]*)$")))
      (unless (memq tag '(struct define-cstruct))
        (unless (regexp-match? contract-pattern prefix)
          (report (syntax-line form)
                  (format "~a needs a contract and purpose preceded by a blank line" name)))))
    (for ([form (in-list (structure-forms syntax))])
      (define end (+ (sub1 (syntax-position form)) (syntax-span form)))
      (define name (binding-name form))
      (define comments (car (regexp-match #px"^(?:\n[ ]*;;[^\n]*)*" (substring text end))))
      (define fields (structure-fields form))
      (cond
        [(null? fields)
         (unless (regexp-match? #px"\n[ ]*;; [^ \n]" comments)
           (report (syntax-line form) (format "~a needs a description after its definition" name)))]
        [else
         (for ([field (in-list fields)])
           (unless (field-description? comments field)
             (report (syntax-line form)
                     (format "~a.~a needs a field type and purpose after its definition"
                             name field))))])))
  (reverse failures))

; check-file : path-string? -> (listof string?)
;   Reads a source file and returns violations with file and line locations.
(define (check-file path) (check-source (file->string path) path))
(module+ main

  ; paths : (listof path?)
  ;   Maintained Racket source files selected for this house-style check.
  (define paths (maintained-racket-files game-root))

  ; failures : (listof string?)
  ;   Style violations collected across all checked source files.
  (define failures (append-map check-file paths))
  (for-each displayln failures)
  (printf "House style: ~a Racket files, ~a issues.\n" (length paths) (length failures))
  (exit (if (null? failures) 0 1)))
