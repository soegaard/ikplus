#lang racket/base

;;; Title / Delayed Miniature Fighter History

;; Turns the preview's full-size one-bit silhouettes into the small fighters surrounding the title
;; artwork. A sixteen-frame history lets each replica show a differently delayed pose without
;; simulating another fighter.
;;
;; replica-history owns half-size and quarter-size byte rings and reflected copies. Reduction samples
;; alternating source columns and rows, then mirrors the whole reduced image for the reflected
;; variants. Each original replica placement selects a size, phase offset and destination in the
;; title's planar screen.
;;
;; make-replica-history allocates the rings and replica-history-reset! clears them. replicas-capture!
;; reduces the current preview mask into the frame-indexed slot. replicas-draw! selects each delayed
;; slot and stamps it into the original destination bitplane, keeping history update separate from
;; presentation.

(require "bank.rkt" "planar.rkt")

(provide make-replica-history replica-history-reset! replicas-capture! replicas-draw!
         (struct-out replica-history))

(struct replica-history (large small large-reflected small-reflected) #:transparent)
;; large : bytes?
;;   Sixteen-frame ring of half-size masks, each twenty bytes wide and forty rows high.
;; small : bytes?
;;   Sixteen-frame ring of quarter-size masks, each ten bytes wide and twenty rows high.
;; large-reflected : bytes?
;;   Horizontally reflected copies of the half-size history frames.
;; small-reflected : bytes?
;;   Horizontally reflected copies of the quarter-size history frames.

; make-replica-history : -> replica-history?
;   Allocates zeroed sixteen-frame rings for both miniature sizes and their reflected versions.
(define (make-replica-history)
  (replica-history (make-bytes (* 16 800)) (make-bytes (* 16 200))
                   (make-bytes (* 16 800)) (make-bytes (* 16 200))))

; replica-history-reset! : replica-history? -> void?
;   Clears all miniature history frames before a new preview sequence.
(define (replica-history-reset! h)
  (bytes-fill! (replica-history-large h) 0)
  (bytes-fill! (replica-history-small h) 0)
  (bytes-fill! (replica-history-large-reflected h) 0)
  (bytes-fill! (replica-history-small-reflected h) 0))

;; Select pixel positions 1,3,5,7 from each source byte in left-to-right order.

; odd-columns : (vectorof (integer-in 0 15))
;   Lookup table packing alternating source bits 6, 4, 2 and 0 into a four-bit half-width result.
(define odd-columns
  (for/vector ([b (in-range 256)])
    (for/fold ([result 0]) ([bit (in-list '(6 4 2 0))])
      (+ (* result 2) (if (bitwise-bit-set? b bit) 1 0)))))

; reduce-mask! : bytes? exact-nonnegative-integer? bytes? bytes? exact-nonnegative-integer?
;     exact-positive-integer? exact-positive-integer? -> void?
;   Halves a one-bit mask in both dimensions and writes normal and reflected output frames.
(define (reduce-mask! source source-start normal reflected dest-start width height)
  (for ([row (in-range height)])
    (define from (+ source-start (* row width 4)))
    (define to (+ dest-start (* row width)))
    (for ([x (in-range width)])
      (define at (+ from (* x 2)))
      (define packed (+ (* 16 (vector-ref odd-columns (bytes-ref source at)))
                        (vector-ref odd-columns (bytes-ref source (add1 at)))))
      (bytes-set! normal (+ to x) packed)
      (bytes-set! reflected (+ to (- width 1 x)) (reverse-byte packed)))))

; replicas-capture! : replica-history? bytes? exact-nonnegative-integer? -> void?
;   Reduces the current preview mask to both miniature sizes and stores it in the frame-indexed ring
;   slot.
(define (replicas-capture! h mask frame)
  (define slot (bitwise-and frame 15))
  (define large (replica-history-large h))
  (define large-start (* slot 800))
  (reduce-mask! mask 0 large (replica-history-large-reflected h) large-start 20 40)
  (reduce-mask! large large-start (replica-history-small h)
                (replica-history-small-reflected h) (* slot 200) 10 20))

; replicas-draw! : replica-history? (vectorof replica?) exact-nonnegative-integer? bytes? -> void?
;   Stamps each miniature from its delayed history slot, selected size and reflection into the
;   original destination bitplane.
(define (replicas-draw! h replicas frame screen)
  (for ([r (in-vector replicas)])
    (define height (replica-height r))
    (define width (quotient height 2))
    (define dest (replica-destination r))
    (define large? (= height 40))
    (define source
      (cond
        [(replica-mirrored? r)
         (if large? (replica-history-large-reflected h) (replica-history-small-reflected h))]
        [else (if large? (replica-history-large h) (replica-history-small h))]))
    (define offset (* width height (bitwise-and (+ frame (replica-phase r)) 15)))
    (for ([row (in-range height)])
      (define from (+ offset (* row width)))
      ;; Copy the whole bitplane strip, including zero bits.
      (bytes-copy! screen (+ dest (* row screen-row-bytes)) source from (+ from width)))))
