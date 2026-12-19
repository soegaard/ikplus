#lang racket/base

;;; IK+ / Repository Launcher

;; Runs the desktop entry point relative to this file on macOS, Linux and Windows.
;; Uses installed Skia by default. IKPLUS_SKIA selects a development checkout explicitly, and a
;; sibling checkout fills in when required Skia modules are missing.
;;
;; The collection links map a Racket collection symbol to a list of absolute directory paths.
;; Skia 0.80 contributes its core and GUI adapters from two directories to one collection.
;; The links take effect before the application loads.
;; The game receives the original command line and uses the caller's working directory.

(require (only-in compiler/compilation-path get-compilation-bytecode-file)
         racket/runtime-path
         version/utils)

; repository : path?
;   Anchors sibling checkout discovery to the repository containing the launcher.
(define-runtime-path repository ".")

; game-entry : path?
;   Locates the application's command-line entry regardless of the working directory.
(define-runtime-path game-entry "game/main.rkt")

; skia-core-modules : (listof string?)
;   Identifies the core imports used by the game for CPU and GPU drawing.
(define skia-core-modules '("main.rkt" "gpu.rkt"))

; skia-adapter-modules : (listof string?)
;   Identifies the bitmap and window adapters used to present game frames.
(define skia-adapter-modules '("bitmap.rkt" "gpu-gui.rkt"))

; skia-checkout : path? -> (or/c #f (non-empty-listof path?))
;   Resolves both 0.80 packages from the checkout or either package directory.
;   Also accepts older checkouts that provide the required modules from one directory.
(define (skia-checkout directory)
  (define-values (parent name _directory?) (split-path directory))
  (define root
    (if (and (path? parent) (member (path->string name) '("skia-core-lib" "skia-lib")))
        parent
        directory))
  (define core (build-path root "skia-core-lib"))
  (define adapters (build-path root "skia-lib"))
  (define (has-sources? directory modules)
    (for/and ([module (in-list modules)])
      (file-exists? (build-path directory module))))
  (cond
    [(and (has-sources? core skia-core-modules)
          (has-sources? adapters skia-adapter-modules))
     (list core adapters)]
    [else
     (for/first ([candidate (in-list (list adapters directory))]
                 #:when (and (has-sources? candidate skia-core-modules)
                             (has-sources? candidate skia-adapter-modules)))
       (list candidate))]))

; skia-module-exists? : string? -> boolean?
;   Checks for source or bytecode because collection-file-path can return a missing source path.
(define (skia-module-exists? module)
  (define source (collection-file-path module "skia" #:fail (lambda (_) #f)))
  (and source
       (or (file-exists? source)
           (and (pair? (use-compiled-file-paths))
                (pair? (current-compiled-file-roots))
                (file-exists? (get-compilation-bytecode-file source))))))

; local-skia : -> (or/c #f (non-empty-listof path?))
;   Resolves IKPLUS_SKIA or a sibling checkout when the required Skia imports are missing.
(define (local-skia)
  (define override (getenv "IKPLUS_SKIA"))
  (cond
    [(and override (not (string=? override "")))
     (or (skia-checkout (simplify-path (path->complete-path override) #f))
         (raise-user-error 'ikplus "IKPLUS_SKIA does not point to a Skia checkout: ~a" override))]
    [(andmap skia-module-exists? (append skia-core-modules skia-adapter-modules)) #f]
    [else (skia-checkout (simplify-path (build-path repository 'up "skia-for-racket") #f))]))

; run-game : -> void?
;   Links a local Skia checkout when needed and invokes the game's main submodule.
(define (run-game)
  (when (version<? (version) "8.18")
    (raise-user-error 'ikplus "Racket 8.18 or newer is required for Skia; found ~a" (version)))
  (define skia (local-skia))
  ;; The main eventspace dispatches startup after this module returns.
  (when skia
    (current-library-collection-links (cons (hasheq 'skia skia) (current-library-collection-links))))
  (dynamic-require `(submod ,game-entry main) #f))

(module+ main
  (run-game))
