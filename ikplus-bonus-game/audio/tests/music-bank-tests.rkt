#lang racket/base

;;; Audio / Original Music Asset Validation

;; Checks that the addressed music bank rejects corrupt or inconsistent packaged data rather than
;; allowing invalid pointers into playback. Tests copy the original asset directory into temporary
;; fixtures before modifying manifests or binary contents.
;;
;; Assertions cover sample guard bytes, digest mismatches, invalid pattern pointers and overlapping
;; memory segments. The valid bank establishes the expected mapping; damaged copies exercise
;; load-time checks and error paths. Run with raco test. These are file-integrity tests and do not
;; start a sequencer or native output device.

(require json rackunit racket/file racket/runtime-path "../music-bank.rkt")

; original : path?
;   Original music asset directory copied and modified by bank-validation fixtures.
(define-runtime-path original "../../assets/music")

(module+ test
  (test-case "sample guard bytes and corrupt asset detection"
    (define bank (load-music-bank))
    (check-true (exact-integer? (music-byte bank #x13526)))
    (check-true (exact-integer? (music-byte bank #x13527)))
    (check-exn exn:fail? (lambda () (music-byte bank #x2000)))
    (define temp (make-temporary-file "ikplus-music-bank-~a" 'directory))
    (dynamic-wind
     void
     (lambda ()
       (copy-file (build-path original "manifest.json") (build-path temp "manifest.json"))
       (define data (file->bytes (build-path original "music.bin")))
       (bytes-set! data 10 (bitwise-xor 1 (bytes-ref data 10)))
       (call-with-output-file (build-path temp "music.bin")
         (lambda (out) (write-bytes data out)))
       (check-exn exn:fail? (lambda () (load-music-bank temp))))
     (lambda () (delete-directory/files temp))))

  (test-case "invalid pattern pointers and overlapping segments are rejected"
    (define temp (make-temporary-file "ikplus-music-manifest-~a" 'directory))
    (dynamic-wind
     void
     (lambda ()
       (copy-file (build-path original "music.bin") (build-path temp "music.bin"))
       (define source (call-with-input-file (build-path original "manifest.json")
                        read-json))
       (define lists (hash-ref source 'pattern_lists))
       (define bad-list (hash-set (car lists) 'pointer_count
                                  (add1 (hash-ref (car lists) 'pointer_count))))
       (call-with-output-file (build-path temp "manifest.json")
         (lambda (out)
           (write-json (hash-set source 'pattern_lists (cons bad-list (cdr lists))) out)))
       (check-exn exn:fail? (lambda () (load-music-bank temp)))
       (define rows (hash-ref source 'segments))
       (define overlap
         (hash-set (cadr rows) 'address (hash-ref (car rows) 'address)))
       (call-with-output-file (build-path temp "manifest.json") #:exists 'truncate
         (lambda (out)
           (write-json (hash-set source 'segments (list* (car rows) overlap (cddr
                                                                             rows))) out)))
       (check-exn exn:fail? (lambda () (load-music-bank temp))))
     (lambda () (delete-directory/files temp)))))
