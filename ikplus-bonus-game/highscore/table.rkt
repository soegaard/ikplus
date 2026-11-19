#lang racket/base

;;; High Scores / Ranking and Candidate Insertion

;; Implements the Top 50's data rules independently of scene animation, joystick input and
;; persistence. A table is an immutable vector of 51 score-row records: fifty visible entries and the
;; original insertion workspace row.
;;
;; Scores are four packed-BCD digits in hundreds, with two trailing display zeros omitted. Initials
;; are three original-font glyph bytes. Stable row/attempt IDs support save retries without duplicate
;; insertion. Candidate preparation uses stable descending ordering and preserves the original
;; wrapped score-byte-sum special case when deciding qualification.
;;
;; make-default-highscore-table builds the retail defaults. prepare-highscore-candidate returns the
;; working table, index and outcome; apply-highscore-attempt merges a completed attempt idempotently.
;; set-highscore-initials copies an edited row. highscore-rank, highscore-visible-rows and
;; highscore-candidate-viewport provide the visible ranking and six-row window; validators define
;; accepted BCD/glyph values.

(require racket/list racket/vector "bank.rkt" "../game/number.rkt")

(provide make-default-highscore-table prepare-highscore-candidate apply-highscore-attempt
         set-highscore-initials
         highscore-visible-rows highscore-candidate-viewport highscore-rank
         valid-score? initial-glyph? dot-initials
         (struct-out score-row) (struct-out score-attempt) (struct-out score-candidate))

;; Scores have four packed BCD digits, in units of 100 points.
(struct score-row (id score initials) #:transparent)
;; id : string?
;;   Stable unique identifier used to locate a row and avoid inserting the same attempt twice.
;; score : exact-nonnegative-integer?
;;   Packed BCD score in hundreds; display restores the two trailing zeros.
;; initials : bytes?
;;   Three original-font glyph codes for the player's name.
(struct score-attempt (id score initials) #:transparent)
;; id : string?
;;   Unique identifier retained across retries so a save cannot duplicate this result.
;; score : exact-nonnegative-integer?
;;   Completed solo score in packed BCD hundreds.
;; initials : (or/c #f bytes?)
;;   Three accepted glyph codes, or #f when the result did not produce a qualifying name entry.
(struct score-candidate (table index outcome) #:transparent)
;; table : (vectorof score-row?)
;;   Sorted fifty-one-row table after replacing the workspace row with the candidate.
;; index : exact-nonnegative-integer?
;;   Candidate's zero-based position after sorting, including index 50 for a rejected score.
;; outcome : symbol?
;;   qualified, rejected or byte-sum-bypass, preserving the original score-byte special case.

; dot-initials : bytes?
;   Three dot glyphs used as placeholders before initials are confirmed.
(define dot-initials #"\14\14\14")

; valid-score? : any/c -> boolean?
;   Accepts a sixteen-bit packed BCD value whose four nibbles are decimal digits.
(define (valid-score? score)
  (and (exact-integer? score) (<= 0 score #xffff)
       (for/and ([shift (in-range 0 16 4)])
         (<= (bitwise-and (arithmetic-shift score (- shift)) 15) 9))))

; initial-glyph? : any/c -> boolean?
;   Accepts the dot placeholder, space and A-Z glyph codes used by initials entry.
(define (initial-glyph? code)
  (and (exact-integer? code) (or (= code #x0c) (<= #x10 code #x2a))))

; make-default-highscore-table : highscore-bank? -> (vectorof score-row?)
;   Builds the original fifty ranked scores plus workspace row from the extracted initials text.
(define (make-default-highscore-table bank)
  (define seed (highscore-bank-seed bank))
  (define-values (rows _)
    (for/fold ([rows '()] [score #x100])
              ([index (in-range 51)])
      (define initials
        (for/list ([offset (in-range (* 3 index) (* 3 (add1 index)))])
          (- (bytes-ref seed offset) #x30)))
      (values (cons (score-row (format "default-~a" index) score
                               (bytes->immutable-bytes (apply bytes initials)))
                    rows)
              (if (zero? index) #x99 (bcd-sub1 score)))))
  (vector->immutable-vector (list->vector (reverse rows))))

; find-row : (vectorof score-row?) string? -> (or/c #f (integer-in 0 50))
;   Finds a row's zero-based index by stable ID, or returns #f if absent.
(define (find-row table id)
  (for/first ([row (in-vector table)] [index (in-naturals)]
                                      #:when (equal? id (score-row-id row)))
    index))

; highscore-rank : (vectorof score-row?) string? -> (or/c #f (integer-in 1 50))
;   Returns a one-based rank only for IDs in the visible Top 50.
(define (highscore-rank table id)
  (define index (find-row table id))
  (and index (< index 50) (add1 index)))

; prepare-highscore-candidate : (vectorof score-row?) string? valid-score? -> score-candidate?
;   Inserts and stably sorts a candidate, preserving the original byte-sum bypass and determining
;   qualification.
(define (prepare-highscore-candidate table id score)
  (define workspace (vector-ref table 50))
  (define zero-sum? (zero? (u8 (+ (arithmetic-shift score -8) (u8 score)))))
  (define entry (score-row id score (if zero-sum? (score-row-initials workspace) dot-initials)))
  ;; The workspace entry starts after existing equal scores.
  (define sorted
    (vector->immutable-vector
     (list->vector (sort (append (for/list ([row (in-vector table 0 50)]) row) (list entry))
                         > #:key score-row-score))))
  (define index (find-row sorted id))
  (score-candidate sorted index
                   (cond [zero-sum? 'byte-sum-bypass]
                         [(< index 50) 'qualified]
                         [else 'rejected])))

; apply-highscore-attempt : (vectorof score-row?) score-attempt? -> (vectorof score-row?)
;   Inserts an unseen attempt and applies its initials if it qualifies; an already-present ID leaves
;   the table unchanged.
(define (apply-highscore-attempt table attempt)
  (define id (score-attempt-id attempt))
  (cond
    [(find-row table id) table]
    [else
     (define candidate (prepare-highscore-candidate table id (score-attempt-score attempt)))
     (define sorted (score-candidate-table candidate))
     (define initials (score-attempt-initials attempt))
     (if (and initials (eq? 'qualified (score-candidate-outcome candidate)))
         (set-highscore-initials sorted (score-candidate-index candidate) initials)
         sorted)]))

; set-highscore-initials : (vectorof score-row?) (integer-in 0 50) bytes? -> (vectorof score-row?)
;   Returns an immutable table copy with one row's initials replaced.
(define (set-highscore-initials table index initials)
  (define copy (vector-copy table))
  (vector-set! copy index (struct-copy score-row (vector-ref copy index) [initials initials]))
  (vector->immutable-vector copy))

; highscore-visible-rows : (vectorof score-row?) (integer-in 0 49) -> (listof score-row?)
;   Returns up to six rows from the requested index, excluding the workspace row.
(define (highscore-visible-rows table first-row)
  (for/list ([index (in-range first-row (min 50 (+ first-row 6)))])
    (vector-ref table index)))

; highscore-candidate-viewport : (integer-in 0 49) -> (values (integer-in 0 45) (integer-in 0 5))
;   Chooses the initial scroll position and cursor line that keep a qualifying candidate visible.
(define (highscore-candidate-viewport index)
  (define first (cond [(< index 6) 0] [(< index 45) index] [else 45]))
  (values first (- index first)))
