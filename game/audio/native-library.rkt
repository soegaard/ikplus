#lang racket/base

;;; Audio / Native Library Lookup

;; Locates libao and libsoxr at worker startup. The published racket-audio-native-libs packages
;; install these libraries in Racket's foreign-library search directories. Linux natipkg Racket
;; can read the installed package's library directory directly, including its ALSA plugin.
;; The extra lookup on macOS supports Homebrew installations, including Intel Macs.
;;
;; load-audio-library accepts the Unix basename and its ABI major, plus the basename from the
;; Windows bundle. It returns an FFI library handle or reports where to find the audio install
;; instructions. Merely requiring this module performs no native lookup.

(require ffi/unsafe racket/lazy-require setup/dirs)

(provide load-audio-library)

(lazy-require [pkg/lib (pkg-directory)])

; additional-audio-dirs : -> (listof path?)
;   Finds Homebrew libraries or the native package files that natipkg setup leaves in place.
(define (additional-audio-dirs)
  (cond
    [(eq? (system-type 'os) 'macosx)
     (list (string->path (if (eq? (system-type 'arch) 'aarch64)
                            "/opt/homebrew/lib"
                            "/usr/local/lib")))]
    [(and (eq? (system-type 'os*) 'linux)
          (regexp-match? #rx"linux-natipkg" (path->string (system-library-subpath #f))))
     (define directory (pkg-directory (format "racket-audio-~a-linux" (system-type 'arch))))
     (if directory (list (build-path directory "lib")) '())]
    [else '()]))

; audio-library-dirs : -> (listof path?)
;   Prefers Racket's foreign-library directories, then checks the other platform install locations.
(define (audio-library-dirs)
  (append (get-lib-search-dirs) (additional-audio-dirs)))

; load-audio-library : string? string? string? -> ffi-lib?
;   Loads the installed native library, preferring the requested ABI major on Unix.
(define (load-audio-library unix-name major windows-name)
  (define windows? (eq? (system-type 'os) 'windows))
  (define name (if windows? windows-name unix-name))
  (with-handlers ([exn:fail? (lambda (e)
                               (error 'ikplus-audio "~a\nSee Sound in README.md" (exn-message e)))])
    (ffi-lib name (if windows? #f (list major #f)) #:get-lib-dirs audio-library-dirs)))
