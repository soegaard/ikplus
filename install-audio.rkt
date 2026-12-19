#lang racket/base

;;; IK+ / Native Audio Installer

;; Installs the published libao and libsoxr bundle into the user package scope of the Racket
;; running this script. Each target identifies a package name and the exact published revision
;; containing its libraries, notices and Racket package metadata.
;;
;; The distribution repository publishes one package per platform. Fetching the HTTPS archive
;; of the selected revision avoids needing Git or resolving the other platform packages. The
;; installer unpacks it in a temporary directory and copies the package with raco. Setup installs
;; the shared libraries without compiling any upstream build scripts included in the archive.
;; Running the script again sets up the existing package without downloading it again.

(require file/untgz
         net/url
         (only-in net/url-connect current-https-protocol)
         (only-in pkg/lib pkg-directory)
         racket/cmdline
         racket/file
         racket/system)

; targets : (hash/c (cons/c symbol? symbol?) (list/c string? string?))
;   Maps a Racket system and CPU to the native package name and its published release commit.
(define targets
  (hash '(macosx . aarch64)
        '("racket-audio-aarch64-macosx" "0d1e9d74e4163987a6a8a777d4b9bac1e4dd97c3")
        '(linux . aarch64)
        '("racket-audio-aarch64-linux" "0432e4fd32332e90d8abb8c70cb17f86053f2467")
        '(linux . x86_64)
        '("racket-audio-x86_64-linux" "5ded5ea13436a7e3252af4ffd9d688bf73c6c72e")
        '(windows . x86_64)
        '("racket-audio-x86_64-win32" "1dfb5ea5677b2c3620b9dca89545a3e6f2f80638")))

; download-package! : string? path? -> void?
;   Extracts a published archive into directory, dropping its enclosing repository folder.
(define (download-package! revision directory)
  (define source
    (string->url
     (string-append "https://git.dijkewijk.nl/hans/racket-audio-native-libs/archive/"
                    revision ".tar.gz")))
  (define-values (status _headers body)
    (parameterize ([current-https-protocol 'secure])
      (http-sendrecv/url source)))
  (dynamic-wind
    void
    (lambda ()
      (unless (regexp-match? #rx#"^HTTP/[^ ]+ 200 " status)
        (raise-user-error 'install-audio "download failed (~a) for ~a" status (url->string source)))
      (untgz body #:dest directory #:strip-count 1))
    (lambda () (close-input-port body)))
  (unless (file-exists? (build-path directory "info.rkt"))
    (raise-user-error 'install-audio "the archive at ~a has no package metadata"
                      (url->string source))))

; raco! : string? path-string? ... -> void?
;   Runs the requested package operation with this Racket executable.
(define (raco! command . arguments)
  (define executable (find-system-path 'exec-file))
  (define resolved (if (complete-path? executable) executable (find-executable-path executable)))
  (unless resolved
    (raise-user-error 'install-audio "could not find the running Racket executable on PATH"))
  (unless (apply system* resolved "-l" "raco" "--" command arguments)
    (raise-user-error 'install-audio "raco ~a failed; see its output above" command)))

; install-audio! : -> void?
;   Selects the platform bundle and invokes the package manager from this Racket installation.
(define (install-audio!)
  (define platform (cons (system-type 'os*) (system-type 'arch)))
  (define target
    (hash-ref targets platform
              (lambda ()
                (raise-user-error 'install-audio "no bundle for ~a ~a. See Sound in README.md"
                                  (car platform) (cdr platform)))))
  (define package (car target))
  (unless (pkg-directory package)
    (printf "Downloading ~a from the published audio library distribution.\n" package)
    (flush-output)
    (define directory (make-temporary-file "ikplus-audio-~a" 'directory))
    (dynamic-wind
      void
      (lambda ()
        (download-package! (cadr target) directory)
        (raco! "pkg" "install" "--scope" "user" "--batch" "--skip-installed" "--copy" "--no-setup"
               "--name" package directory))
      (lambda () (delete-directory/files directory))))
  (raco! "setup" "--no-zo" "--no-docs" "--pkgs" package))

(module+ main
  (command-line
   #:program "install-audio.rkt"
   #:usage-help "Install the native audio bundle used by IK+."
   #:args ()
   (install-audio!)))
