#lang racket/base

;;; High Scores / Asynchronous Persistent Table

;; Persists Top 50 results across launches without blocking the GUI on file I/O or locks. A worker
;; owns pending score attempts and reports immutable highscore-update values; the application
;; marshals those reports back to its eventspace.
;;
;; The versioned JSON table stores a revision, stable IDs, packed-BCD hundreds and three glyph bytes
;; per row. Reads validate size, schema, ordering and values. Commits lock and reload the latest
;; table, merge attempts idempotently, preserve a backup or damaged original and atomically replace
;; the file. Unsupported schema versions are preserved rather than overwritten. Request serials let
;; callers reject old replies; errors can leave attempts pending for retry.
;;
;; start-highscore-store starts loading/processing. highscore-store-submit!, highscore-store-retry!
;; and highscore-store-close! queue commands, with close requesting a final persistence attempt and
;; closing reply. default-highscore-path locates user storage and make-score-id generates a unique
;; attempt identity.

(require json racket/async-channel racket/file racket/path racket/random "table.rkt")

(provide default-highscore-path make-score-id
         start-highscore-store highscore-store-submit! highscore-store-retry! highscore-store-close!
         (struct-out highscore-update))

(struct saved-scores (revision table) #:transparent)
;; revision : exact-nonnegative-integer?
;;   On-disk revision incremented after a commit changes the table.
;; table : (vectorof score-row?)
;;   Validated immutable score rows, including the extra insertion workspace.
(struct exn:fail:score-version exn:fail () #:transparent)
;; Inherits message (string?) and continuation-marks (continuation-mark-set?) from exn:fail.
(struct highscore-update (serial table id rank error closing?) #:transparent)
;; serial : exact-nonnegative-integer?
;;   Highest request serial processed by the worker, allowing callers to reject stale replies.
;; table : (vectorof score-row?)
;;   Latest table published by the storage worker after loading or attempting a save.
;; id : (or/c #f string?)
;;   Identifier of the submitted attempt associated with this reply, or #f for a load/retry.
;; rank : (or/c #f exact-nonnegative-integer?)
;;   One-based Top 50 rank of the submitted attempt, or #f if it is absent or outside the visible
;;   table.
;; error : (or/c #f string?)
;;   Storage failure or recovery message for display, or #f when the operation had no reported
;;   problem.
;; closing? : boolean?
;;   Marks the worker's final reply so the application can finish closing its window.
(struct store-command (serial attempt closing?) #:transparent)
;; serial : exact-nonnegative-integer?
;;   Caller-assigned request serial carried through worker processing into the resulting update.
;; attempt : (or/c #f score-attempt?)
;;   New score to merge, or #f for a retry or shutdown request.
;; closing? : boolean?
;;   Requests a final save attempt followed by worker shutdown.

; schema : string?
;   Version tag written to and required from persistent Top 50 files.
(define schema "ikplus.top50.v1")

; max-file-size : exact-positive-integer?
;   Largest score file accepted by the reader, in bytes.
(define max-file-size (* 64 1024))

; default-highscore-path : -> path?
;   Locates top50-v1.json in the user's IK+ preferences directory.
(define (default-highscore-path)
  (build-path (find-system-path 'pref-dir) "ikplus" "top50-v1.json"))

; make-score-id : -> string?
;   Generates a 128-bit random attempt identifier encoded as thirty-two lowercase hexadecimal
;   characters.
(define (make-score-id)
  (define digits "0123456789abcdef")
  (string->immutable-string
   (list->string
    (for*/list ([byte (in-bytes (crypto-random-bytes 16))]
                [shift (in-list '(4 0))])
      (string-ref digits (bitwise-and 15 (arithmetic-shift byte (- shift))))))))

; backup-path : path-string? -> path?
;   Appends the backup extension to the primary score-file path.
(define (backup-path path) (path-add-extension path #".bak" #"."))

; read-scores : path-string? -> saved-scores?
;   Parses one bounded JSON document and validates schema, revision, unique IDs, BCD scores, initials
;   and descending order.
(define (read-scores path)
  (unless (<= (file-size path) max-file-size)
    (error 'highscores "file exceeds ~a bytes" max-file-size))
  (define document
    (call-with-input-file path
      (lambda (in)
        (define data (read-json in))
        (unless (eof-object? (read-json in))
          (error 'highscores "unexpected data after the score table"))
        data)))
  (define version (and (hash? document) (hash-ref document 'schema #f)))
  (when (and (string? version) (regexp-match? #rx"^ikplus[.]top50[.]v" version)
             (not (equal? version schema)))
    (raise (exn:fail:score-version (format "unsupported high-score format ~a" version)
                                   (current-continuation-marks))))
  (define rev (and (hash? document) (hash-ref document 'revision #f)))
  (define rows (and (hash? document) (hash-ref document 'rows #f)))
  (unless (and (equal? version schema) (exact-nonnegative-integer? rev)
               (list? rows) (= (length rows) 51))
    (error 'highscores "invalid score table"))
  (define ids (make-hash))
  (define table
    (for/vector ([row (in-list rows)])
      (define id (and (hash? row) (hash-ref row 'id #f)))
      (define hi (and (hash? row) (hash-ref row 'high #f)))
      (define lo (and (hash? row) (hash-ref row 'low #f)))
      (define initials (and (hash? row) (hash-ref row 'initials #f)))
      (define score (and (byte? hi) (byte? lo) (+ (* hi 256) lo)))
      (unless (and (string? id) (<= 1 (string-length id) 64) (not (hash-has-key? ids id))
                   (valid-score? score)
                   (list? initials) (= (length initials) 3) (andmap initial-glyph? initials))
        (error 'highscores "invalid score row"))
      (hash-set! ids id #t)
      (score-row (string->immutable-string id) score
                 (bytes->immutable-bytes (apply bytes initials)))))
  (unless (for/and ([row (in-vector table 0 50)] [next (in-vector table 1)])
            (>= (score-row-score row) (score-row-score next)))
    (error 'highscores "scores are out of order"))
  (saved-scores rev (vector->immutable-vector table)))

; try-read : path-string? -> (or/c #f saved-scores? exn:fail?)
;   Returns validated scores, #f for a missing file or a recoverable exception; unsupported schema
;   versions still raise.
(define (try-read path)
  (and (or (file-exists? path) (directory-exists? path))
       (with-handlers ([exn:fail:score-version? raise]
                       [exn:fail? values])
         (read-scores path))))

; load-scores : path-string? (vectorof score-row?) -> (values saved-scores? (or/c #f saved-scores?
;     exn:fail?) (or/c #f string?))
;   Loads the primary table, falling back to its backup or retail defaults and returning a recovery
;   message when needed.
(define (load-scores path defaults)
  (define primary (try-read path))
  (cond [(saved-scores? primary) (values primary primary #f)]
        [else
         (define backup (try-read (backup-path path)))
         (define detail
           (cond [(saved-scores? backup) "loaded the backup table"]
                 [else "loaded the original defaults"]))
         (values (if (saved-scores? backup) backup (saved-scores 0 defaults))
                 primary
                 (cond [(exn? primary) (format "~a. ~a" (exn-message primary) detail)]
                       [(exn? backup) (format "backup: ~a. ~a" (exn-message backup) detail)]
                       [backup detail]
                       [else #f]))]))

; write-scores! : path-string? saved-scores? -> void?
;   Atomically writes the revision and score rows as the versioned JSON format.
(define (write-scores! path scores)
  (call-with-atomic-output-file
   path
   (lambda (out _tmp)
     (write-json
      (hasheq 'schema schema 'revision (saved-scores-revision scores)
              'rows (for/list ([row (in-vector (saved-scores-table scores))])
                      (define score (score-row-score row))
                      (hasheq 'id (score-row-id row)
                              'high (arithmetic-shift score -8) 'low (bitwise-and score 255)
                              'initials (bytes->list (score-row-initials row)))))
      out)
     (newline out))))

; apply-attempts : (vectorof score-row?) (listof score-attempt?) -> (vectorof score-row?)
;   Merges pending attempts in order, using stable IDs to avoid duplicate entries.
(define (apply-attempts table attempts)
  (for/fold ([current table]) ([attempt (in-list attempts)])
    (apply-highscore-attempt current attempt)))

; commit-scores! : path? (vectorof score-row?) (listof score-attempt?) -> saved-scores?
;   Locks and reloads the table, merges attempts, preserves a backup or damaged copy, and atomically
;   saves a changed revision.
(define (commit-scores! path defaults attempts)
  (define dir (path-only path))
  (make-directory* dir)
  (call-with-file-lock/timeout
   path 'exclusive
   (lambda ()
     (define-values (saved primary _) (load-scores path defaults))
     (define table (apply-attempts (saved-scores-table saved) attempts))
     (cond [(eq? table (saved-scores-table saved)) saved]
           [else
            (cond [(saved-scores? primary) (write-scores! (backup-path path) primary)]
                  [(and (exn? primary) (file-exists? path))
                   (define recovery (make-temporary-file "top50-damaged-~a.json" #:base-dir dir))
                   (copy-file path recovery #t)])
            (define next (saved-scores (add1 (saved-scores-revision saved)) table))
            (write-scores! path next)
            next]))
   (lambda () (error 'highscores "score file lock is busy"))))

;; The worker owns pending writes. Report callbacks are marshalled to the
;; eventspace by the caller. Only immutable score tables cross this boundary.

; start-highscore-store : path-string? (vectorof score-row?) (-> highscore-update? any/c) ->
;     async-channel?
;   The worker owns pending writes.
(define (start-highscore-store file defaults report!)
  (define path (path->complete-path file))
  (define inbox (make-async-channel))
  (define (report serial table id error closing?)
    (report! (highscore-update serial table id (and id (highscore-rank table id))
                               (and error (format "~a: ~a" path error)) closing?)))
  (thread
   (lambda ()
     (define initial (saved-scores 0 defaults))
     (define base
       (with-handlers ([exn:fail?
                        (lambda (e) (report 0 defaults #f (exn-message e) #f) initial)])
         (define-values (scores _primary warning) (load-scores path defaults))
         (report 0 (saved-scores-table scores) #f warning #f)
         scores))
     (let loop ([base base] [pending '()] [serial 0] [last-id #f] [retry? #f])
       (define command
         (if retry? (sync/timeout 1 inbox) (sync inbox)))
       (define attempt (and command (store-command-attempt command)))
       (define closing? (and command (store-command-closing? command)))
       (define next-pending (if attempt (append pending (list attempt)) pending))
       (define next-serial (if command (max serial (store-command-serial command)) serial))
       (define next-id (if attempt (score-attempt-id attempt) last-id))
       (cond
         [(null? next-pending)
          (if closing?
              (report next-serial (saved-scores-table base) next-id #f #t)
              (loop base '() next-serial next-id #f))]
         [else
          (define outcome
            (with-handlers ([exn:fail? values])
              (commit-scores! path defaults next-pending)))
          (cond
            [(saved-scores? outcome)
             (report next-serial (saved-scores-table outcome) next-id #f closing?)
             (unless closing? (loop outcome '() next-serial next-id #f))]
            [else
             (report next-serial (apply-attempts (saved-scores-table base) next-pending)
                     next-id (exn-message outcome) closing?)
             (unless closing?
               (loop base next-pending next-serial next-id
                     (and attempt (not (exn:fail:score-version? outcome)) #t)))])]))))
  inbox)

; highscore-store-submit! : async-channel? exact-nonnegative-integer? score-attempt? -> void?
;   Queues a score attempt with its request serial for the storage worker.
(define (highscore-store-submit! store serial attempt)
  (async-channel-put store (store-command serial attempt #f)))

; highscore-store-retry! : async-channel? exact-nonnegative-integer? -> void?
;   Queues another load/save attempt without adding a new score.
(define (highscore-store-retry! store serial)
  (async-channel-put store (store-command serial #f #f)))

; highscore-store-close! : async-channel? exact-nonnegative-integer? -> void?
;   Queues a final persistence attempt and requests a closing reply.
(define (highscore-store-close! store serial)
  (async-channel-put store (store-command serial #f #t)))
