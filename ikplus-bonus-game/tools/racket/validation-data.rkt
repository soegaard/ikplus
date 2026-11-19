#lang racket/base

;;; Tools / Racket / Validation Data
;; Exports evaluated private lookup tables for independent Python asset oracles.

;;; Runtime Validation Data
;; Exposes evaluated lookup tables to the independent Python asset oracles.
;; This development tool reads private bindings without expanding the game API.
(require json racket/runtime-path)

; game-root : path?
;   Root used to locate model modules whose lookup tables are exported.
(define-runtime-path game-root "../..")

; table-modules : list?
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
(define (json-value value)
  (cond [(vector? value) (map json-value (vector->list value))]
        [(list? value) (map json-value value)]
        [(pair? value) (list (json-value (car value)) (json-value (cdr value)))]
        [(hash? value)
         (for/hash ([(key item) (in-hash value)])
           (values (string->symbol (format "~a" key)) (json-value item)))]
        [else value]))

; runtime-tables : -> hash?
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
