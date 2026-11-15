#lang racket/base

(require racket/list racket/vector "bank.rkt" "../fight/math.rkt")

(provide make-default-highscore-table prepare-highscore-candidate apply-highscore-attempt
         set-highscore-initials
         highscore-visible-rows highscore-candidate-viewport highscore-rank
         valid-score? initial-glyph? dot-initials
         (struct-out score-row) (struct-out score-attempt) (struct-out score-candidate))

;; Scores have four packed BCD digits, in units of 100 points.
(struct score-row (id score initials) #:transparent)
(struct score-attempt (id score initials) #:transparent)
(struct score-candidate (table index outcome) #:transparent)

(define dot-initials #"\14\14\14")

(define (valid-score? score)
  (and (exact-integer? score) (<= 0 score #xffff)
       (for/and ([shift (in-range 0 16 4)])
         (<= (bitwise-and (arithmetic-shift score (- shift)) 15) 9))))

(define (initial-glyph? code)
  (and (exact-integer? code) (or (= code #x0c) (<= #x10 code #x2a))))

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

(define (find-row table id)
  (for/first ([row (in-vector table)] [index (in-naturals)]
              #:when (equal? id (score-row-id row)))
    index))

(define (highscore-rank table id)
  (define index (find-row table id))
  (and index (< index 50) (add1 index)))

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

(define (set-highscore-initials table index initials)
  (define copy (vector-copy table))
  (vector-set! copy index (struct-copy score-row (vector-ref copy index) [initials initials]))
  (vector->immutable-vector copy))

(define (highscore-visible-rows table first-row)
  (for/list ([index (in-range first-row (min 50 (+ first-row 6)))])
    (vector-ref table index)))

(define (highscore-candidate-viewport index)
  (define first (cond [(< index 6) 0] [(< index 45) index] [else 45]))
  (values first (- index first)))
