#lang racket/base

;;; Title / Replicas
;; Retain/draw title fighter replicas.

(require "bank.rkt" "planar.rkt")

(provide make-replica-history replica-history-reset! replicas-capture! replicas-draw!
         (struct-out replica-history))

(struct replica-history (large small large-reflected small-reflected) #:transparent)
;; large : bytes?
;;   Large retained by the replica history record.
;; small : bytes?
;;   Small retained by the replica history record.
;; large-reflected : bytes?
;;   Large reflected retained by the replica history record.
;; small-reflected : bytes?
;;   Small reflected retained by the replica history record.

; make-replica-history : -> replica-history?
;   Creates replica history for the supplied arguments.
(define (make-replica-history)
  (replica-history (make-bytes (* 16 800)) (make-bytes (* 16 200))
                   (make-bytes (* 16 800)) (make-bytes (* 16 200))))

; replica-history-reset! : any/c -> any/c
;   Applies replica history reset to the supplied mutable state.
(define (replica-history-reset! h)
  (bytes-fill! (replica-history-large h) 0)
  (bytes-fill! (replica-history-small h) 0)
  (bytes-fill! (replica-history-large-reflected h) 0)
  (bytes-fill! (replica-history-small-reflected h) 0))

;; Select pixel positions 1,3,5,7 from each source byte in left-to-right order.

; odd-columns : vector?
;   Holds odd columns for the operations in this module.
(define odd-columns
  (for/vector ([b (in-range 256)])
    (for/fold ([result 0]) ([bit (in-list '(6 4 2 0))])
      (+ (* result 2) (if (bitwise-bit-set? b bit) 1 0)))))

; reduce-mask! : any/c any/c any/c any/c any/c any/c any/c -> void?
;   Applies reduce mask to the supplied mutable state.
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

; replicas-capture! : any/c any/c any/c -> any/c
;   Applies replicas capture to the supplied mutable state.
(define (replicas-capture! h mask frame)
  (define slot (bitwise-and frame 15))
  (define large (replica-history-large h))
  (define large-start (* slot 800))
  (reduce-mask! mask 0 large (replica-history-large-reflected h) large-start 20 40)
  (reduce-mask! large large-start (replica-history-small h)
                (replica-history-small-reflected h) (* slot 200) 10 20))

; replicas-draw! : any/c any/c any/c any/c -> void?
;   Applies replicas draw to the supplied mutable state.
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
