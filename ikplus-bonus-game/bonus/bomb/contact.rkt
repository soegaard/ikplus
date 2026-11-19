#lang racket/base

;;; Bomb Bonus / Published Body and Kick Coverage

;; Keeps bomb collision geometry synchronized with visible fighter publications. Intact bombs test
;; the published kick strip; fragments test published body coverage. Preparing the next animation
;; frame must not change either contact target before that frame is shown.
;;
;; bomb-contacts holds two published and two spare one-bit 320-by-200 buffers, each with a 40-byte
;; row stride, plus a publication generation. Fighter anchors use coarse two-pixel X converted by
;; 2*x-32. Original blitter normalization, source alignment and screen clipping affect overlap tests,
;; including the special left-edge case.
;;
;; make-bomb-contacts allocates the buffers. bomb-contacts-prepare! paints spare body/kick masks, and
;; bomb-contacts-publish! swaps them into use. bomb-overlap? samples object coverage against a plane;
;; bomb-mask-bit? and bomb-coarse->pixel expose the primitive conventions used by tests and
;; rendering.

(require "actor.rkt" "bank.rkt" "../../fight/bank.rkt")

(provide make-bomb-contacts bomb-contacts? bomb-contacts-body bomb-contacts-kick
         bomb-contacts-work-body bomb-contacts-work-kick
         bomb-contacts-generation bomb-contacts-prepare! bomb-contacts-publish!
         bomb-overlap? bomb-mask-bit? bomb-coarse->pixel)

; bomb-coarse->pixel : exact-integer? -> exact-integer?
;   Wraps a coarse X anchor to a byte, doubles it and subtracts the original 32-pixel blitter offset.
(define (bomb-coarse->pixel x) (- (* 2 (bitwise-and x #xff)) 32))
(struct bomb-contacts (body kick work-body work-kick generation) #:mutable #:transparent)
;; body : bytes?
;;   Published one-bit fighter coverage sampled by bomb fragments; 40 bytes per row for 200 rows.
;; kick : bytes?
;;   Published one-bit kick coverage sampled by intact bombs, with the same screen layout as body.
;; work-body : bytes?
;;   Spare fighter-coverage buffer prepared for the next foreground publication.
;; work-kick : bytes?
;;   Spare kick-coverage buffer prepared for the next foreground publication.
;; generation : exact-nonnegative-integer?
;;   Count of foreground buffer swaps, identifying which contact geometry is published.

; make-bomb-contacts : -> bomb-contacts?
;   Allocates cleared published and work buffers for body and kick coverage.
(define (make-bomb-contacts)
  (bomb-contacts (make-bytes 8000) (make-bytes 8000)
                 (make-bytes 8000) (make-bytes 8000) 0))

; mark! : bytes? exact-integer? exact-integer? -> void?
;   Sets one pixel in a 320-by-200 one-bit mask, ignoring coordinates outside the screen.
(define (mark! bits x y)
  (when (and (<= 0 x 319) (<= 0 y 199))
    (define offset (+ (* y 40) (quotient x 8)))
    (bytes-set! bits offset (bitwise-ior (bytes-ref bits offset)
                                         (arithmetic-shift 1 (- 7 (remainder x 8)))))))

; bomb-mask-bit? : bytes? exact-integer? exact-integer? -> boolean?
;   Tests a screen pixel in a one-bit mask, returning #f outside the screen.
(define (bomb-mask-bit? bits x y)
  (and (<= 0 x 319) (<= 0 y 199)
       (bitwise-bit-set? (bytes-ref bits (+ (* y 40) (quotient x 8)))
                         (- 7 (remainder x 8)))))

; bomb-contacts-prepare! : bomb-contacts? fight-bank? bomb-bank? bomb-actor? -> void?
;   Paints the next fighter silhouette and any active kick strip into the spare contact buffers.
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

; bomb-contacts-publish! : bomb-contacts? -> void?
;   Swaps prepared contact masks into use and increments their publication generation.
(define (bomb-contacts-publish! contacts)
  (define old-body (bomb-contacts-body contacts))
  (define old-kick (bomb-contacts-kick contacts))
  (set-bomb-contacts-body! contacts (bomb-contacts-work-body contacts))
  (set-bomb-contacts-kick! contacts (bomb-contacts-work-kick contacts))
  (set-bomb-contacts-work-body! contacts old-body)
  (set-bomb-contacts-work-kick! contacts old-kick)
  (set-bomb-contacts-generation! contacts (add1 (bomb-contacts-generation contacts))))

; bomb-overlap? : bytes? bytes? exact-integer? exact-integer? exact-nonnegative-integer? -> boolean?
;   $1C076 normalizes the original blitter coordinates before clipping.
(define (bomb-overlap? plane sprite x0 y0 height)
  ;; $1C076 normalizes the original blitter coordinates before clipping.
  (define x (bitwise-and (+ x0 32) #x1ff))
  (define y (bitwise-and y0 #xff))
  (define coarse (bitwise-and (arithmetic-shift x -1) #xf8))
  (and (< y 200) (<= 8 coarse) (< coarse 176)
       (let* ([shift (bitwise-and x 15)]
              [clip (cond [(< coarse 16) #x0000ffff]
                          [(>= coarse 168) #xffff0000]
                          [else #xffffffff])]
              ;; $1C10C converts a flat four-plane display offset to a
              ;; one-plane pointer. At screen X=-16..-1 this is deliberately
              ;; not the geometric mask row (it is three rows farther down).
              [display-offset
               (bitwise-and (- (+ (* y 160) (quotient coarse 4)) 4) #x7ffe)]
              [mask-offset (+ (* 40 (quotient display-offset 160))
                              (remainder display-offset 160))])
         (for/or ([row (in-range (min height (- 200 y)))])
           (define word
             (for/fold ([bits 0]) ([column (in-range 16)])
               (bitwise-ior (arithmetic-shift bits 1)
                            (if (positive? (bytes-ref sprite (+ (* row 16) column))) 1 0))))
           ;; ROR.L of the low source word, followed by SWAP, is this shift.
           (define aligned (bitwise-and clip (arithmetic-shift word (- 16 shift))))
           (for/or ([part (in-range 4)])
             (define offset (+ mask-offset (* row 40) part))
             ;; The port owns only the 8,000-byte plane. Reads beyond its
             ;; end have no captured fighter/kick pixels.
             (and (< offset (bytes-length plane))
                  (not (zero? (bitwise-and
                               (bytes-ref plane offset)
                               (bitwise-and #xff
                                            (arithmetic-shift aligned (* -8 (- 3 part)))))))))))))
