#lang racket/base

;;; High Scores / Persistence and Concurrency Tests

;; Exercises asynchronous storage using isolated temporary score files and bounded waits for worker
;; replies. Each fixture creates a store, observes its initial load and drains the closing reply
;; before removing its directory.
;;
;; Two-worker cases verify merging, stable tie order and idempotent retry across reopen. Recovery
;; cases damage the primary or present an unsupported version and check that prior files are
;; preserved while a usable in-memory table remains. Lock contention must retain a pending attempt
;; and allow shutdown to make its final save attempt.
;;
;; Run with raco test. Assertions inspect table/reply/file outcomes and never use the user's normal
;; Top 50 path.

(require json racket/async-channel racket/file rackunit
         "../bank.rkt" "../store.rkt" "../table.rkt")

; defaults : (vectorof score-row?)
;   Original Top-50 table used as the baseline for qualification, entry or persistence checks.
(define defaults (make-default-highscore-table (load-highscore-bank)))

; in-temp-table : (-> path? any/c) -> any/c
;   Runs a storage test with a temporary score-file path and always removes its directory afterward.
(define (in-temp-table test)
  (define directory (make-temporary-file "ikplus-top50-test-~a" 'directory))
  (dynamic-wind void (lambda () (test (build-path directory "scores.json")))
                (lambda () (delete-directory/files directory))))

; next-update : async-channel? -> highscore-update?
;   Waits up to five seconds for a storage-worker reply, failing the test if none arrives.
(define (next-update inbox)
  (define update (sync/timeout 5 inbox))
  (unless update (fail-check "the Top 50 worker did not respond"))
  update)

; open-store : path-string? -> (values async-channel? async-channel? highscore-update?)
;   Starts an isolated store and returns its command channel, reply channel and first load result.
(define (open-store path)
  (define inbox (make-async-channel))
  (values (start-highscore-store path defaults (lambda (update) (async-channel-put inbox update)))
          inbox (next-update inbox)))

; close-store! : async-channel? async-channel? exact-nonnegative-integer? -> highscore-update?
;   Requests worker shutdown and consumes replies until the final closing update arrives.
(define (close-store! worker inbox serial)
  (highscore-store-close! worker serial)
  (let loop ()
    (define update (next-update inbox))
    (if (highscore-update-closing? update) update (loop))))

(test-case "Two workers merge scores, retain equal order, and retry by stable ID across opens"
  (in-temp-table
   (lambda (path)
     (define-values (a inbox-a opened-a) (open-store path))
     (define-values (b inbox-b opened-b) (open-store path))
     (check-equal? (highscore-update-table opened-a) defaults)
     (check-equal? (highscore-update-table opened-b) defaults)
     (check-false (file-exists? path))
     (define first (score-attempt "first" #x109 #"\21\25\50"))
     (define second (score-attempt "second" #x109 #"\20\14\14"))
     (highscore-store-submit! a 1 first)
     (check-equal? (highscore-update-rank (next-update inbox-a)) 1)
     (highscore-store-submit! b 1 second)
     (check-equal? (highscore-update-rank (next-update inbox-b)) 2)
     (highscore-store-submit! a 2 first)
     (check-equal? (highscore-update-rank (next-update inbox-a)) 1)
     (check-false (highscore-update-error (close-store! a inbox-a 2)))
     (close-store! b inbox-b 1)
     (define-values (c inbox-c opened-c) (open-store path))
     (define saved (highscore-update-table opened-c))
     (check-equal? (vector-ref saved 0) (score-row "first" #x109 #"\21\25\50"))
     (check-equal? (vector-ref saved 1) (score-row "second" #x109 #"\20\14\14"))
     (check-equal? (vector-length saved) 51)
     (check-equal? (hash-ref (call-with-input-file path read-json) 'revision) 2)
     (void (close-store! c inbox-c 0)))))

(test-case "A damaged primary recovers the last good backup and preserves the original file"
  (in-temp-table
   (lambda (path)
     (define-values (a inbox _) (open-store path))
     (highscore-store-submit! a 1 (score-attempt "first" #x111 #"\21\21\21"))
     (next-update inbox)
     (highscore-store-submit! a 2 (score-attempt "second" #x110 #"\22\22\22"))
     (next-update inbox)
     (close-store! a inbox 2)
     (display-to-file "interrupted{save" path #:exists 'truncate)
     (define-values (b inbox-b opened) (open-store path))
     (check-regexp-match #rx"loaded the backup table" (highscore-update-error opened))
     (check-equal? (highscore-rank (highscore-update-table opened) "first") 1)
     (highscore-store-submit! b 1 (score-attempt "new" #x112 #"\23\23\23"))
     (check-equal? (highscore-update-rank (next-update inbox-b)) 1)
     (close-store! b inbox-b 1)
     (define-values (c inbox-c readback) (open-store path))
     (check-equal? (highscore-rank (highscore-update-table readback) "first") 2)
     (check-false (highscore-update-error readback))
     (void (close-store! c inbox-c 0)))))

(test-case "An unsupported file version is preserved while scores remain usable in memory"
  (in-temp-table
   (lambda (path)
     (define future "{\"schema\":\"ikplus.top50.v9\",\"revision\":0,\"rows\":[]}")
     (display-to-file future path)
     (define-values (worker inbox opened) (open-store path))
     (check-regexp-match #rx"unsupported high-score format"
                         (highscore-update-error opened))
     (highscore-store-submit! worker 1 (score-attempt "candidate" #x110 #"\21\14\14"))
     (define result (next-update inbox))
     (check-regexp-match #rx"unsupported high-score format"
                         (highscore-update-error result))
     (check-equal? (highscore-update-rank result) 1)
     (close-store! worker inbox 1)
     (check-equal? (file->string path) future))))

(test-case "Lock contention keeps a pending attempt and shutdown drains it"
  (in-temp-table
   (lambda (path)
     (define-values (worker inbox _) (open-store path))
     (call-with-file-lock/timeout
      path 'exclusive
      (lambda ()
        (highscore-store-submit! worker 1 (score-attempt "after-lock" #x112 #"\23\14\14"))
        (check-regexp-match #rx"lock is busy" (highscore-update-error (next-update
                                                                       inbox))))
      (lambda () (fail-check "test failed to acquire the score lock")))
     (check-false (highscore-update-error (close-store! worker inbox 1)))
     (define-values (read-worker read-inbox loaded) (open-store path))
     (check-equal? (highscore-rank (highscore-update-table loaded) "after-lock") 1)
     (void (close-store! read-worker read-inbox 0)))))
