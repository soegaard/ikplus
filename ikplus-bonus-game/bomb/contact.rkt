#lang racket/base

(require "actor.rkt" "bank.rkt" "../fight/bank.rkt")

(provide make-bomb-contacts bomb-contacts? bomb-contacts-body bomb-contacts-kick
         bomb-contacts-work-body bomb-contacts-work-kick
         bomb-contacts-generation bomb-contacts-prepare! bomb-contacts-publish!
         bomb-overlap? bomb-mask-bit? bomb-coarse->pixel)

(define (bomb-coarse->pixel x) (- (* 2 (bitwise-and x #xff)) 32))
(struct bomb-contacts (body kick work-body work-kick generation) #:mutable #:transparent)
(define (make-bomb-contacts)
  (bomb-contacts (make-bytes 8000) (make-bytes 8000)
                 (make-bytes 8000) (make-bytes 8000) 0))

(define (mark! bits x y)
  (when (and (<= 0 x 319) (<= 0 y 199))
    (define offset (+ (* y 40) (quotient x 8)))
    (bytes-set! bits offset (bitwise-ior (bytes-ref bits offset)
                                          (arithmetic-shift 1 (- 7 (remainder x 8)))))))

(define (bomb-mask-bit? bits x y)
  (and (<= 0 x 319) (<= 0 y 199)
       (bitwise-bit-set? (bytes-ref bits (+ (* y 40) (quotient x 8)))
                         (- 7 (remainder x 8)))))

(define (bomb-contacts-prepare! contacts fight-bank bomb-bank actor)
  (define body (bomb-contacts-work-body contacts))
  (define kick (bomb-contacts-work-kick contacts))
  (bytes-fill! body 0)
  (bytes-fill! kick 0)
  (define pose (bomb-actor-pose actor))
  (define facing (bomb-actor-facing actor))
  (define origin (bomb-coarse->pixel (bomb-actor-x actor)))
  (define art (bank-pose fight-bank pose))
  (when (eq? (pose-data-state art) 'drawn)
    (define pixels (pose-data-pixels art))
    (for* ([y (in-range 96)] [x (in-range 80)]
           #:when (positive? (bytes-ref pixels (+ (* y 80) x))))
      (mark! body (+ origin (if (zero? facing) x (- 79 x))) (+ 96 y))))
  (when (and (memv pose '(#x20 #x15)) (< (bomb-actor-hold actor) 3))
    (define span (bank-u8 fight-bank 'span (+ #x98a2 pose)))
    (define coarse
      (bitwise-and (+ (bomb-actor-x actor)
                      (if (zero? facing) (- span 4) (- 41 span))) #xff))
    (define strip (bomb-kick-strip bomb-bank))
    (define x0 (bomb-coarse->pixel coarse))
    (for ([x (in-range 16)] #:when (positive? (bytes-ref strip x)))
      (mark! kick (+ x0 x) 184))))

(define (bomb-contacts-publish! contacts)
  (define old-body (bomb-contacts-body contacts))
  (define old-kick (bomb-contacts-kick contacts))
  (set-bomb-contacts-body! contacts (bomb-contacts-work-body contacts))
  (set-bomb-contacts-kick! contacts (bomb-contacts-work-kick contacts))
  (set-bomb-contacts-work-body! contacts old-body)
  (set-bomb-contacts-work-kick! contacts old-kick)
  (set-bomb-contacts-generation! contacts (add1 (bomb-contacts-generation contacts))))

(define (bomb-overlap? plane sprite x0 y0 height)
  (for*/or ([y (in-range height)] [x (in-range 16)]
            #:when (positive? (bytes-ref sprite (+ (* y 16) x))))
    (bomb-mask-bit? plane (+ x0 x) (+ y0 y))))
