#lang racket/base

;;; High Scores / Original Presentation Assets

;; Loads the extracted data needed to reproduce the Amiga Top 50 screen. Fighter artwork and the
;; shared font/palette machinery remain in the fight bank; this bank supplies score-screen-specific
;; text, placement and border patterns.
;;
;; highscore-bank holds initials seed bytes for fifty rows plus insertion workspace, six big-endian
;; text-cell addresses, heading character bytes and eight 16-by-3 indexed IK+ logo patterns. The
;; loader verifies the expected retail-image identity, section layout and hashes before exposing
;; slices of the packaged blob.
;;
;; load-highscore-bank returns the validated record. Its exported structure accessors supply table
;; initialization, initials placement and moving-border composition without repeated file reads.

(require json racket/file racket/runtime-path)

(provide load-highscore-bank (struct-out highscore-bank))

; asset-directory : path?
;   Packaged Top-50 fonts, border sprites, defaults and original tables.
(define-runtime-path asset-directory "../assets/highscore")

; reference : string?
;   Expected SHA-256 digest of the retail image used to extract the Top 50 assets.
(define reference "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d")

(struct highscore-bank (seed initials-cells headings border) #:transparent)
;; seed : bytes?
;;   Original initials text for fifty score rows plus the extra insertion workspace row.
;; initials-cells : bytes?
;;   Six big-endian text-cell addresses locating the editable initials on each visible row.
;; headings : bytes?
;;   Original character bytes for the position, name, belt and score column headings.
;; border : bytes?
;;   Eight 16-by-3 logo patterns stored as palette indices for the moving border.

; digest : bytes? -> string?
;   Returns the lowercase hexadecimal SHA-256 digest of asset bytes.
(define (digest data)
  (define digits "0123456789abcdef")
  (list->string (for*/list ([byte (in-bytes (sha256-bytes data))]
                            [nibble (in-list (list (arithmetic-shift byte -4)
                                                   (bitwise-and byte 15)))])
                  (string-ref digits nibble))))

; load-highscore-bank : [path-string?] -> highscore-bank?
;   Verifies the retail reference, section layout and hashes before splitting the Top 50 asset blob.
(define (load-highscore-bank [directory asset-directory])
  (define manifest (call-with-input-file (build-path directory "manifest.json") read-json))
  (define blob (file->bytes (build-path directory "data.bin")))
  (define expected '(("seed" #x16f2 153) ("initials-cells" #xa6de 12)
                                         ("headings" #xab32 28) ("border" #x22a9c 384)))
  (define sections (hash-ref manifest 'sections))
  (unless (and (equal? (hash-ref manifest 'schema) "ikplus.retail-highscores.v1")
               (equal? (hash-ref manifest 'reference_image_sha256) reference)
               (equal? (digest blob) (hash-ref manifest 'blob_sha256))
               (= (bytes-length blob) (apply + (map caddr expected)))
               (= (length sections) (length expected)))
    (error 'load-highscore-bank "invalid Top 50 asset manifest"))
  (define-values (parts _)
    (for/fold ([parts '()] [start 0])
              ([entry (in-list sections)] [spec (in-list expected)])
      (define size (caddr spec))
      (define data (bytes->immutable-bytes (subbytes blob start (+ start size))))
      (unless (and (equal? (map (lambda (key) (hash-ref entry key)) '(name address length)) spec)
                   (= start (hash-ref entry 'offset))
                   (equal? (digest data) (hash-ref entry 'sha256)))
        (error 'load-highscore-bank "invalid Top 50 asset section ~a" (car spec)))
      (values (cons data parts) (+ start size))))
  (apply highscore-bank (reverse parts)))
