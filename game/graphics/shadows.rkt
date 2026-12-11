#lang racket

;;; Graphics / Original Floor-Shadow Geometry

;; Converts original fighter and projectile shadow data into screen-space drawing runs. These shadows
;; are display-only: their masks never participate in body, shield or bomb contact tests.
;;
;; Fighter sources contain eight 80-bit rows from FighterShadowRows at $483A0, encoded as hexadecimal
;; digits. Rows are positioned, optionally reversed across their full width and filtered using the
;; original per-row edge shifts for the floor strip beginning at Y=192. Object marks select a window
;; of the original ellipse words according to coarse height, so only objects close enough to the
;; floor cast a mark.
;;
;; fighter-shadow-rows->runs returns (x y width) spans for supplied pose rows. ball-floor-shadow-runs
;; and bomb-floor-shadow-runs project the corresponding object mark, retaining the bomb entry's
;; one-row vertical difference. Callers choose paint colors and draw the spans.

(provide fighter-shadow-rows->runs
         ball-floor-shadow-runs bomb-floor-shadow-runs)

; screen-width : exact-integer?
;   Width of the per-row shadow mask in native screen pixels.
(define screen-width 320)

; shadow-top : exact-integer?
;   First screen row occupied by the eight-row floor shadow.
(define shadow-top 192)

;; $B012..$B700 repeatedly shift these left prefixes and right suffixes.
;; Row 192 is untouched; later rows accumulate outward displacements of
;; 1, 3, 5, 6, 7, 8 and 9 pixels respectively.

; shadow-filter-widths : (vectorof (listof exact-positive-integer?))
;   Original horizontal shift widths applied to each fighter-shadow row to create floor perspective.
(define shadow-filter-widths
  '#(()
     (112)
     (128 64 16)
     (128 96 64 32 16)
     (144 112 80 48 32 16)
     (144 128 96 80 48 32 16)
     (144 128 112 80 64 48 32 16)
     (144 128 112 96 80 64 48 32 16)))

;; $C14C, with the eight preceding zero words supplied by $C13C..$C14B.
;; The retail painter reads an eight-word window beginning at 8-height.

; ball-shadow-height-words : (vectorof (integer-in 0 #xffff))
;   Sixteen-bit ellipse rows, prefixed with blank rows to shorten shadows as objects rise.
(define ball-shadow-height-words
  '#(#x0000 #x0000 #x0000 #x0000 #x0000 #x0000 #x0000 #x0000
            #x0fc0 #x3ff0 #x7ff8 #xfffc #xfffc #xfffc #xfffc #x7ff8
            #x3ff0 #x0fc0))

; hex-digit-value : char? -> (integer-in 0 15)
;   Decodes one hexadecimal mask digit, rejecting characters outside 0-9, a-f and A-F.
(define (hex-digit-value char)
  (cond [(char<=? #\0 char #\9) (- (char->integer char) (char->integer #\0))]
        [(char<=? #\a char #\f) (+ 10 (- (char->integer char) (char->integer #\a)))]
        [(char<=? #\A char #\F) (+ 10 (- (char->integer char) (char->integer #\A)))]
        [else (error 'fighter-floor-shadow-runs "bad shadow hex digit: ~a" char)]))

; hex-row-bit? : string? exact-nonnegative-integer? -> boolean?
;   Reads a left-to-right pixel bit from a row stored as hexadecimal digits.
(define (hex-row-bit? row x)
  (define nibble (hex-digit-value (string-ref row (quotient x 4))))
  (not (zero? (bitwise-and nibble
                           (arithmetic-shift 1 (- 3 (remainder x 4)))))))

; word-bit? : (integer-in 0 #xffff) (integer-in 0 15) -> boolean?
;   Reads pixel x from a sixteen-bit row, with the leftmost pixel in bit 15.
(define (word-bit? word x)
  (not (zero? (bitwise-and word (arithmetic-shift 1 (- 15 x))))))

; shift-left-prefix! : (vectorof boolean?) (integer-in 1 320) -> void?
;   [a b c d] becomes [b c d d].
(define (shift-left-prefix! pixels width)
  ;; [a b c d] becomes [b c d d].  Iterating left-to-right deliberately
  ;; preserves the Amiga's in-place ROXL propagation.
  (for ([x (in-range (sub1 width))])
    (vector-set! pixels x (vector-ref pixels (add1 x)))))

; shift-right-suffix! : (vectorof boolean?) (integer-in 1 320) -> void?
;   [a b c d] becomes [a a b c].
(define (shift-right-suffix! pixels width)
  ;; [a b c d] becomes [a a b c].  Work right-to-left for the matching ROXR
  ;; propagation from the central boundary toward the outer edge.
  (define start (- screen-width width))
  (for ([x (in-range (sub1 screen-width) start -1)])
    (vector-set! pixels x (vector-ref pixels (sub1 x)))))

; filter-floor-shadow-row! : (vectorof boolean?) (integer-in 0 7) -> void?
;   Applies the row's original inward edge shifts to the full-width fighter-shadow mask.
(define (filter-floor-shadow-row! pixels row)
  (for ([width (in-list (vector-ref shadow-filter-widths row))])
    (shift-left-prefix! pixels width))
  (for ([width (in-list (vector-ref shadow-filter-widths row))])
    (shift-right-suffix! pixels width)))

; pixels->runs : (vectorof boolean?) exact-integer? -> (listof (list/c exact-integer? exact-integer?
;     exact-positive-integer?))
;   Groups adjacent true pixels in a 320-pixel row into ordered (x y width) drawing spans.
(define (pixels->runs pixels y)
  (let loop ([x 0] [runs '()])
    (cond [(= x screen-width) (reverse runs)]
          [(not (vector-ref pixels x)) (loop (add1 x) runs)]
          [else
           (define end
             (let find-end ([next (add1 x)])
               (if (and (< next screen-width) (vector-ref pixels next))
                   (find-end (add1 next))
                   next)))
           (loop end (cons (list x y (- end x)) runs))])))

; fighter-shadow-rows->runs : (vectorof string?) boolean? exact-integer? -> (listof (list/c
;     exact-integer? exact-integer? exact-positive-integer?))
;   Positions and optionally mirrors eight 80-bit shadow rows, applies the original floor filter and
;   returns screen-space spans.
(define (fighter-shadow-rows->runs rows mirrored? origin-x)
  (append*
   (for/list ([row (in-range 8)])
     (define pixels (make-vector screen-width #f))
     (define source-row (vector-ref rows row))
     (for ([source-x (in-range 80)] #:when (hex-row-bit? source-row source-x))
       (define shadow-x (+ origin-x (if mirrored? (- 79 source-x) source-x)))
       (when (<= 0 shadow-x (sub1 screen-width))
         (vector-set! pixels shadow-x #t)))
     (filter-floor-shadow-row! pixels row)
     (pixels->runs pixels (+ shadow-top row)))))

; object-floor-shadow-runs : exact-integer? exact-integer? exact-integer? -> (listof (list/c
;     exact-integer? exact-integer? exact-positive-integer?))
;   $C1F2: ($55 - y) chooses a window only for 0..7.
(define (object-floor-shadow-runs x-integer y-integer baseline)
  ;; $C1F2: ($55 - y) chooses a window only for 0..7.  The source painter
  ;; ignores X's fraction byte, so this uses the coarse integer as well.
  (define height (- baseline y-integer))
  (cond [(or (< height 0) (>= height 8)
             (< x-integer #x08) (>= x-integer #xb0))
         '()]
        [else
         (define origin-x (- (* 2 x-integer) 32))
         (append*
          (for/list ([row (in-range 8)])
            (define word (vector-ref ball-shadow-height-words (+ (- 8 height) row)))
            (define pixels (make-vector screen-width #f))
            (for ([bit (in-range 16)] #:when (word-bit? word bit))
              (define shadow-x (+ origin-x bit))
              (when (<= 0 shadow-x (sub1 screen-width))
                (vector-set! pixels shadow-x #t)))
            (pixels->runs pixels (+ shadow-top row))))]))

; ball-floor-shadow-runs : exact-integer? exact-integer? -> (listof (list/c exact-integer?
;     exact-integer? exact-positive-integer?))
;   Returns horizontal shadow runs for a ball within seven height units of the floor and inside the
;   visible X range.
(define (ball-floor-shadow-runs x-integer y-integer)
  (object-floor-shadow-runs x-integer y-integer #x55))

; bomb-floor-shadow-runs : exact-integer? exact-integer? -> (listof (list/c exact-integer?
;     exact-integer? exact-positive-integer?))
;   Bomb entry uses $B6, one pixel lower than the ball entry's $B5.
(define (bomb-floor-shadow-runs x-integer y-integer)
  ;; Bomb entry uses $B6, one pixel lower than the ball entry's $B5.
  (object-floor-shadow-runs x-integer y-integer #x56))

(module+ test
  (require rackunit)
  (check-equal? (length (ball-floor-shadow-runs 72 #x55)) 8)
  (check-equal? (length (ball-floor-shadow-runs 72 #x4e)) 1)
  (check-equal? (ball-floor-shadow-runs 72 #x4d) '())
  (check-equal? (length (bomb-floor-shadow-runs 72 #x56)) 8))
