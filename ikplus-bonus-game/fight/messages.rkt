#lang racket/base

(require "bank.rkt" "math.rkt" "random.rkt" "state.rkt")

(provide make-speaker prepare-speaker! message-left-column)

(struct message-speaker (column budget marks) #:mutable)
(struct decoration (phase x y) #:transparent)

(define (make-speaker) (message-speaker #f 0 (make-vector 8 #f)))

(define (speaker-column state)
  (define occupied (make-bytes 40))
  (for ([f (in-vector (fight-state-fighters state))])
    (define slot (fighter-slot f))
    (define bank (fight-state-bank state))
    (define base (max 0 (- (quotient (fighter-x f) 4) 4)))
    (define width (add1 (quotient (bank-u8 bank 'span (+ #x98a2 (fighter-pose f))) 4)))
    (define mirrored? (positive? (fighter-facing f)))
    (define start (if mirrored? (- (+ base 10) width) base))
    (define end (+ start width))
    (define from (if (and (= slot 2) (< start 9)) 0 start))
    (define to (if (and (= slot 2) (>= end 29)) 39 end))
    (for ([col (in-range (max 0 from) (min 40 to))])
      (bytes-set! occupied col (add1 slot))))
  (define-values (best-start best-size)
    (let loop ([col 0] [size 0] [best-start 0] [best-size 0])
      (cond
        [(and (< col 40) (zero? (bytes-ref occupied col)))
         (loop (add1 col) (add1 size) best-start best-size)]
        [else
         (define longer? (> size best-size))
         (define start (if longer? (- col size) best-start))
         (define length (if longer? size best-size))
         (if (= col 40) (values start length) (loop (add1 col) 0 start length))])))
  (cond [(>= best-size 6) (+ best-start (quotient (- best-size 6) 2))]
        [else
         ;; The source narrow-gap path avoids slot-2 marks to the
         ;; left, tries a right-neighbor adjustment, then caps the column.
         (define start
           (let loop ([start best-start])
             (if (and (< 0 start 40) (= 3 (bytes-ref occupied (sub1 start))))
                 (loop (add1 start)) start)))
         (define right (+ start best-size))
         (min 33 (max 0 (if (and (< 0 start) (< right 40) (= 3 (bytes-ref occupied right)))
                            (sub1 start) start)))]))

(define (message-left-column col width)
  (cond [(< col 10) col]
        [(>= col 27) (- (+ col 4) width)]
        [else (- (+ col 3) (quotient width 2))]))

(define (prepare-speaker! state id)
  (define speaker (fight-state-speaker state))
  (cond
    [(not id) (set-message-speaker-column! speaker #f) #f]
    [else
     (define marks (message-speaker-marks speaker))
     (unless (message-speaker-column speaker)
       (set-message-speaker-column! speaker (speaker-column state))
       (set-message-speaker-budget! speaker 40)
       (for ([slot (in-range 6)])
         (define prev (vector-ref marks slot))
         (vector-set! marks slot (decoration (bitwise-and slot 3)
                                             (if prev (decoration-x prev) 0)
                                             (if prev (decoration-y prev) 0)))))
     (define bank (fight-state-bank state))
     (define rng (fight-state-random state))
     (define script (bank-bytes bank (string->symbol (format "message-~a" id))))
     (define pose
       (if (and (positive? (bytes-ref script 2)) (< (s8 (fight-state-wait-count state)) 10))
           (vector-ref '#(#x46 #x47 #x48 #x47) (bitwise-and (fight-state-frame-counter state) 3))
           #x46))
     (define drawings
       (for/fold ([out '()]) ([slot (in-range 7 -1 -1)])
         (define prev (vector-ref marks slot))
         (define next
           (cond [(and prev (positive? (decoration-phase prev)))
                  (struct-copy decoration prev [phase (sub1 (decoration-phase prev))])]
                 [(positive? (message-speaker-budget speaker))
                  (set-message-speaker-budget! speaker (sub1 (message-speaker-budget speaker)))
                  (decoration 3 (bank-u8 bank 'decorations (+ #x8218 (bitwise-and (random-byte! rng) 31)))
                              (bank-u8 bank 'decorations (+ #x8239 (bitwise-and (random-byte! rng) 31))))]
                 [else #f]))
         (when next (vector-set! marks slot next))
         (if next (cons (list (decoration-phase next) (decoration-x next) (decoration-y next)) out)
             out)))
     (speaker-view (message-speaker-column speaker) pose (reverse drawings))]))
