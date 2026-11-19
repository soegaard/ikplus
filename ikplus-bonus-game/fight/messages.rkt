#lang racket/base

;;; Fight / Message Speaker Presentation

;; Places and animates the small speaker and decorations accompanying original fight announcements.
;; This state is advanced when a foreground picture is prepared, keeping message motion tied to
;; fighter publication rather than repaint frequency.
;;
;; message-speaker stores an optional eight-pixel column, a finite respawn budget and eight
;; decoration slots. Each decoration has a sprite phase and offsets in coarse horizontal units and
;; pixel rows. Placement searches the gaps between visible fighters, then uses the original fallback
;; positions; message alignment changes near the screen edges.
;;
;; make-speaker creates empty presentation state. prepare-speaker-view! chooses placement, advances
;; the speaking pose and decoration phases and returns a speaker-view for the immutable picture.
;; message-left-column computes the corresponding text-box column.

(require "bank.rkt" "../game/number.rkt" "random.rkt" "state.rkt")

(provide make-speaker prepare-speaker-view! message-left-column)

(struct message-speaker (column budget marks) #:mutable)
;; column : (or/c #f exact-integer?)
;;   Chosen eight-pixel screen column for the message speaker, or #f before placement.
;; budget : exact-nonnegative-integer?
;;   Remaining decoration respawns for the current message, initialized to 40.
;; marks : (vectorof (or/c #f decoration?))
;;   Eight decoration animation slots, each holding a decoration record or #f.
(struct decoration (phase x y) #:transparent)
;; phase : exact-integer?
;;   Countdown from three selecting the decoration sprite frame.
;; x : exact-integer?
;;   Horizontal offset relative to the speaker in two-pixel units.
;; y : exact-integer?
;;   Vertical pixel offset relative to screen row 140.

; make-speaker : -> message-speaker?
;   Creates an unplaced message speaker with empty decoration slots and no respawn budget.
(define (make-speaker) (message-speaker #f 0 (make-vector 8 #f)))

; speaker-column : fight-bank? (listof fight-body?) -> exact-nonnegative-integer?
;   Finds space between visible fighters for a six-column speaker, using the original fallback
;   placement rules.
(define (speaker-column bank bodies)
  (define occupied (make-bytes 40))
  (for ([f (in-list (sort bodies < #:key fight-body-slot))])
    (define slot (fight-body-slot f))
    (define base (max 0 (- (quotient (fight-body-x f) 4) 4)))
    (define width (add1 (quotient (bank-u8 bank 'span (+ #x98a2 (fight-body-pose f))) 4)))
    (define mirrored? (positive? (fight-body-facing f)))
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

; message-left-column : exact-integer? exact-nonnegative-integer? -> exact-integer?
;   Positions a message box relative to its speaker, aligning it near screen edges or centering it
;   elsewhere.
(define (message-left-column col width)
  (cond [(< col 10) col]
        [(>= col 27) (- (+ col 4) width)]
        [else (- (+ col 3) (quotient width 2))]))

; prepare-speaker-view! : message-speaker? fight-bank? title-random? (listof fight-body?) (or/c #f
;     byte?) exact-nonnegative-integer? byte? -> (or/c #f speaker-view?)
;   Chooses initial speaker placement, advances its talking pose and decoration particles, and returns
;   the visible message state.
(define (prepare-speaker-view! speaker bank rng viewed-bodies id frame-counter wait-count)
  (cond
    [(not id) (set-message-speaker-column! speaker #f) #f]
    [else
     (define marks (message-speaker-marks speaker))
     (unless (message-speaker-column speaker)
       (set-message-speaker-column! speaker (speaker-column bank viewed-bodies))
       (set-message-speaker-budget! speaker 40)
       (for ([slot (in-range 6)])
         (define prev (vector-ref marks slot))
         (vector-set! marks slot (decoration (bitwise-and slot 3)
                                             (if prev (decoration-x prev) 0)
                                             (if prev (decoration-y prev) 0)))))
     (define script (bank-bytes bank (string->symbol (format "message-~a" id))))
     (define pose
       (if (and (positive? (bytes-ref script 2)) (< (s8 wait-count) 10))
           (vector-ref '#(#x46 #x47 #x48 #x47) (bitwise-and frame-counter 3))
           #x46))
     (define drawings
       (for/fold ([out '()]) ([slot (in-range 7 -1 -1)])
         (define prev (vector-ref marks slot))
         (define next
           (cond [(and prev (positive? (decoration-phase prev)))
                  (struct-copy decoration prev [phase (sub1 (decoration-phase prev))])]
                 [(positive? (message-speaker-budget speaker))
                  (set-message-speaker-budget! speaker (sub1 (message-speaker-budget speaker)))
                  (decoration 3 (bank-u8 bank 'decorations (+ #x8218 (bitwise-and
                                                                      (random-byte! rng) 31)))
                              (bank-u8 bank 'decorations (+ #x8239 (bitwise-and
                                                                    (random-byte! rng) 31))))]
                 [else #f]))
         (when next (vector-set! marks slot next))
         (if next (cons (list (decoration-phase next) (decoration-x next) (decoration-y next)) out)
             out)))
     (speaker-view (message-speaker-column speaker) pose (reverse drawings))]))
