#lang racket/base

;;; IK+ / Repository Launcher

;; Runs the desktop entry point relative to this file on macOS, Linux and Windows.
;; Installed Racket collections are the default. IKPLUS_SKIA and IKPLUS_AUDIO select development
;; checkouts explicitly, and valid sibling checkouts fill in for uninstalled collections.
;;
;; The collection links map a Racket collection symbol to a list of absolute directory paths.
;; Skia 0.80 contributes its core and GUI adapters from two directories to one collection.
;; The links take effect before the application loads and are inherited by the audio place.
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

; audio-checkout : path? -> (or/c #f (non-empty-listof path?))
;   Finds the direct PCM binding in a local racket-audio checkout.
(define (audio-checkout directory)
  (and (file-exists? (build-path directory "libao.rkt")) (list directory)))

; collection-module-exists? : string? string? -> boolean?
;   Checks for source or bytecode because collection-file-path can return a missing source path.
(define (collection-module-exists? name module)
  (define source (collection-file-path module name #:fail (lambda (_) #f)))
  (and source
       (or (file-exists? source)
           (and (pair? (use-compiled-file-paths))
                (pair? (current-compiled-file-roots))
                (file-exists? (get-compilation-bytecode-file source))))))

; local-collection : string? string? string? (listof string?)
;   (-> path? (or/c #f (non-empty-listof path?))) -> (or/c #f (non-empty-listof path?))
;   Resolves an explicit override or a sibling checkout when the required imports are missing.
;   Returns #f when no extra collection links are needed or available.
(define (local-collection name variable sibling modules find-checkout)
  (define override (getenv variable))
  (cond
    [(and override (not (string=? override "")))
     (or (find-checkout (simplify-path (path->complete-path override) #f))
         (raise-user-error 'ikplus "~a does not point to a ~a checkout: ~a"
                           variable name override))]
    [(for/and ([module (in-list modules)]) (collection-module-exists? name module)) #f]
    [else (find-checkout (simplify-path (build-path repository 'up sibling) #f))]))

; run-game : -> void?
;   Connects any local collections and invokes the game's main submodule with the original options.
(define (run-game)
  (when (version<? (version) "8.18")
    (raise-user-error 'ikplus "Racket 8.18 or newer is required for Skia; found ~a" (version)))
  (define skia (local-collection "skia" "IKPLUS_SKIA" "skia-for-racket"
                                 (append skia-core-modules skia-adapter-modules) skia-checkout))
  (define audio
    (local-collection "racket-audio" "IKPLUS_AUDIO" "racket-audio" '("libao.rkt") audio-checkout))
  (define links
    (for/hasheq ([name (in-list '(skia racket-audio))]
                 [directories (in-list (list skia audio))]
                 #:when directories)
      (values name directories)))
  ;; The main eventspace dispatches startup after this module returns.
  ;; Keep these links active for later GUI callbacks and their audio places.
  (current-library-collection-links (cons links (current-library-collection-links)))
  (dynamic-require `(submod ,game-entry main) #f))

(module+ main
  (run-game))
