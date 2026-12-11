#lang racket/base

;;; IK+ / Repository Launcher

;; Runs the desktop entry point relative to this file on macOS, Linux and Windows.
;; Installed Racket collections are the default. IKPLUS_SKIA and IKPLUS_AUDIO select development
;; checkouts explicitly, and valid sibling checkouts fill in for uninstalled collections.
;;
;; The collection links map a Racket collection symbol to a list of absolute directory paths.
;; They take effect before the application loads and are inherited by the audio place. The command
;; line and working directory pass through to the game, including relative score and trace paths.

(require racket/runtime-path
         version/utils)

; repository : path?
;   Anchors sibling checkout discovery to the repository containing the launcher.
(define-runtime-path repository ".")

; game-entry : path?
;   Locates the application's command-line entry regardless of the working directory.
(define-runtime-path game-entry "game/main.rkt")

; checkout : path? path-string? (or/c #f path-string?) -> (or/c #f path?)
;   Finds the collection directory in a checkout, preferring its named package subdirectory.
(define (checkout directory entry subdirectory)
  (define nested (and subdirectory (build-path directory subdirectory)))
  (cond [(and nested (file-exists? (build-path nested entry))) nested]
        [(file-exists? (build-path directory entry)) directory]
        [else #f]))

; local-collection : string? string? string? path-string? (or/c #f path-string?) -> (or/c #f path?)
;   Uses an explicit checkout or finds a sibling when Racket has no installed collection.
(define (local-collection name variable sibling entry subdirectory)
  (define override (getenv variable))
  (cond
    [(and override (not (string=? override "")))
     (or (checkout (path->complete-path override) entry subdirectory)
         (raise-user-error 'ikplus "~a does not point to a ~a checkout: ~a"
                           variable name override))]
    [(collection-file-path entry name #:fail (lambda (_) #f)) #f]
    [else (checkout (simplify-path (build-path repository 'up sibling) #f) entry subdirectory)]))

; run-game : -> void?
;   Connects any local collections and invokes the game's main submodule with the original options.
(define (run-game)
  (when (version<? (version) "8.18")
    (raise-user-error 'ikplus "Racket 8.18 or newer is required for Skia; found ~a" (version)))
  (define skia (local-collection "skia" "IKPLUS_SKIA" "skia-for-racket" "main.rkt" "skia-lib"))
  (define audio (local-collection "racket-audio" "IKPLUS_AUDIO" "racket-audio" "libao.rkt" #f))
  (define links
    (for/hasheq ([name (in-list '(skia racket-audio))]
                 [directory (in-list (list skia audio))]
                 #:when directory)
      (values name (list directory))))
  ;; The main eventspace dispatches startup after this module returns.
  ;; Keep these links active for later GUI callbacks and their audio places.
  (current-library-collection-links (cons links (current-library-collection-links)))
  (dynamic-require `(submod ,game-entry main) #f))

(module+ main
  (run-game))
