#lang racket/base

(require json racket/async-channel racket/file racket/path racket/random "table.rkt")

(provide default-highscore-path make-score-id
         start-highscore-store highscore-store-submit! highscore-store-retry! highscore-store-close!
         (struct-out highscore-update))

(struct saved-scores (revision table) #:transparent)
(struct exn:fail:score-version exn:fail () #:transparent)
(struct highscore-update (serial table id rank error closing?) #:transparent)
(struct store-command (serial attempt closing?) #:transparent)

(define schema "ikplus.top50.v1")
(define max-file-size (* 64 1024))

(define (default-highscore-path)
  (build-path (find-system-path 'pref-dir) "ikplus" "top50-v1.json"))

(define (make-score-id)
  (define digits "0123456789abcdef")
  (string->immutable-string
   (list->string
    (for*/list ([byte (in-bytes (crypto-random-bytes 16))]
                [shift (in-list '(4 0))])
      (string-ref digits (bitwise-and 15 (arithmetic-shift byte (- shift))))))))

(define (backup-path path) (path-add-extension path #".bak" #"."))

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

(define (try-read path)
  (and (or (file-exists? path) (directory-exists? path))
       (with-handlers ([exn:fail:score-version? raise]
                       [exn:fail? values])
         (read-scores path))))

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

(define (apply-attempts table attempts)
  (for/fold ([current table]) ([attempt (in-list attempts)])
    (apply-highscore-attempt current attempt)))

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

(define (highscore-store-submit! store serial attempt)
  (async-channel-put store (store-command serial attempt #f)))

(define (highscore-store-retry! store serial)
  (async-channel-put store (store-command serial #f #f)))

(define (highscore-store-close! store serial)
  (async-channel-put store (store-command serial #f #t)))
