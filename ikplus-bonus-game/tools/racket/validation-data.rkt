#lang racket/base

;;; Tools / Racket / Runtime Table Export for Offline Validation

;; Exports evaluated lookup tables for independent Python validation of the reconstructed Amiga data.
;; This development command reads private bindings from named model modules, allowing offline checks
;; to compare the actual embedded values without adding validation-only exports to the game API.
;;
;; The table specification groups module paths and binding names for shield poses, ambient/background
;; actors, scenery scheduling, pause, ball-hit reactions, water and foam. Each module is
;; instantiated, then its namespace supplies the listed bindings. Conversion turns vectors and lists
;; into JSON arrays, coordinate pairs into two-element arrays, and hash keys into JSON object names.
;; The listed modules are model/data modules, so the command does not initialise a game window.
;;
;; The main entry point writes one JSON object to standard output. The private runtime-tables helper
;; assembles its groups, and json-value performs the representation conversion. The JSON is an
;; offline interchange format; the running game continues to use its native Racket tables.

(require json racket/runtime-path)

; game-root : path?
;   Root used to locate model modules whose lookup tables are exported.
(define-runtime-path game-root "../..")

; table-modules : (listof (cons/c symbol? (cons/c path-string? (listof symbol?))))
;   Export specification pairing table groups with their Racket modules and binding names for
;   validation tools.
(define table-modules
  '((shield "bonus/ball/shield.rkt"
            input-codes transitions views coarse-xs fighter-coarse-xs coarse-ys
            side-bits fighter-poses)
    (ambient "scenery/ambient.rkt"
             fish-start-x fish-start-y fish-repeat-flags spider-start-x spider-start-y
             spider-frame-limits spider-color-bit crawler-start-x crawler-start-y crawler-end-x
             crawler-cycles bird-start-x bird-start-y bird-color-bit bird-left bird-end-x
             crawler-prefixes pacman-dx pacman-start-x pacman-end-x pacman-start-y pacman-prefixes)
    (background "scenery/background.rkt"
                leaf-start-x leaf-start-y leaf-starts leaf-drift
                periscope-start-x periscope-start-y periscope-positions periscope-scripts)
    (scenery "scenery/session.rkt" extended)
    (pause "fight/pause.rkt" anchors script)
    (reaction "bonus/ball/hit-reaction.rkt" pose-spans pose-shadows streams reaction-pose-ids)
    (water "scenery/water.rkt"
           initial-phases phase-deltas phase-levels low-masks high-masks row-variants
           shore-offsets shore-sources reseed-deltas)
    (foam "scenery/foam.rkt" top-offsets middle-offsets bottom-offsets)))

; json-value : any/c -> any/c
;   Converts vectors, lists and coordinate pairs to arrays, and hash keys to JSON object names.
;   Leaves other values unchanged; the caller supplies JSON-compatible atoms. This is not a validator.
(define (json-value value)
  (cond [(vector? value) (map json-value (vector->list value))]
        [(list? value) (map json-value value)]
        [(pair? value) (list (json-value (car value)) (json-value (cdr value)))]
        [(hash? value)
         (for/hash ([(key item) (in-hash value)])
           (values (string->symbol (format "~a" key)) (json-value item)))]
        [else value]))

; runtime-tables : -> (hash/c symbol? (hash/c symbol? jsexpr?))
;   Loads only the named model modules and returns their evaluated lookup data.
(define (runtime-tables)
  (for/hash ([spec (in-list table-modules)])
    (define path (build-path game-root (cadr spec)))
    (dynamic-require path #f)
    (values (car spec)
            (parameterize ([current-namespace (module->namespace path)])
              (for/hash ([name (in-list (cddr spec))])
                (values name (json-value (namespace-variable-value name #t))))))))
(module+ main
  (write-json (runtime-tables))
  (newline))
