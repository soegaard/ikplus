#lang racket/base

;;; Title / Production-Card Tile Animation

;; Animates the production card's reveal, scripted sliding strips and bitplane split. It modifies the
;; same planar title screen used by the surrounding script, using original schedules for layouts A
;; and B.
;;
;; The card is a ten-column, six-row grid of sixty tiles. Reveal advances a modular destination index
;; by a selected stride. Decoded move records specify column, row, strip length and direction;
;; horizontal slides propagate bit carries and vertical slides move rows one pixel at a time. Two
;; eighty-update split passes separate and reunite horizontal/vertical halves with the original
;; plane-specific edge behavior.
;;
;; make-puzzle decodes schedules and puzzle-reset! restarts progress. puzzle-reveal!, puzzle-slide!
;; and puzzle-split! each perform one animation visit and report completion; puzzle-start-split!
;; resets its passes. Progress accessors support title-stage diagnostics and reference hashes.

(require "bank.rkt" "planar.rkt")

(provide make-puzzle puzzle-reset! puzzle-reveal! puzzle-slide!
         puzzle-start-split! puzzle-split!
         puzzle-tiles puzzle-move-index puzzle-move-pixels
         puzzle-split-left puzzle-split-passes)

; card-x : exact-integer?
;   Horizontal byte column of the puzzle card in each bitplane, equivalent to screen X 80.
(define card-x 10) ; byte column of x=80

; card-y : exact-integer?
;   Top screen row of the sliding-tile puzzle card.
(define card-y 61)

; zero-row : bytes?
;   Blank twenty-byte row used to clear a puzzle-card bitplane strip.
(define zero-row (make-bytes 20))
(struct puzzle (moves [tiles #:mutable] [destination #:mutable] [stride #:mutable]
                      [move-index #:mutable] [move-pixels #:mutable]
                      [split-left #:mutable] [split-passes #:mutable]) #:transparent)
;; moves : (hash/c symbol? (vectorof move?))
;;   Original move schedules keyed by puzzle layout A or B.
;; tiles : exact-integer?
;;   Number of tiles revealed so far, completing at sixty.
;; destination : exact-integer?
;;   Next destination tile index in the ten-column, six-row card.
;; stride : exact-integer?
;;   Modular step between destination tile indices during reveal.
;; move-index : exact-integer?
;;   Index of the current scheduled slide in the selected layout's move vector.
;; move-pixels : exact-integer?
;;   Pixel steps already performed in the current slide; resets after sixteen horizontal or thirteen
;;   vertical steps.
;; split-left : exact-integer?
;;   Updates remaining in the current eighty-step bitplane separation pass.
;; split-passes : exact-integer?
;;   Separation passes remaining: two starts the outward pass, one selects the inward pass.
(struct move (column row length direction) #:transparent)
;; column : exact-integer?
;;   Zero-based tile column at which the original sliding-strip operation starts.
;; row : exact-integer?
;;   Zero-based tile row at which the original sliding-strip operation starts.
;; length : exact-integer?
;;   Original strip-length parameter; the shifted region includes one extra tile span for the blank
;;   space.
;; direction : exact-integer?
;;   Slide direction code: 0 right, 1 down, 2 left, 3 up.

; make-puzzle : title-bank? -> puzzle?
;   Decodes both original move schedules and initializes reveal, slide and split counters.
(define (make-puzzle bank)
  (define schedules
    (for/hasheq ([layout (in-list '(A B))])
      (define (table part)
        (title-bank-words bank (string->symbol (format "TitlePuzzleMove~a~a" part layout))))
      (values layout
              (for/vector ([x (in-vector (table "Columns"))]
                           [y (in-vector (table "Rows"))]
                           [length (in-vector (table "Lengths"))]
                           [dir (in-vector (table "Directions"))])
                (move x y length dir)))))
  (puzzle schedules 0 0 7 0 0 80 2))

; puzzle-reset! : puzzle? exact-positive-integer? -> void?
;   Restarts reveal and slide progress with the selected modular tile stride and two fresh split
;   passes.
(define (puzzle-reset! p stride)
  (set-puzzle-tiles! p 0)
  (set-puzzle-destination! p 0)
  (set-puzzle-stride! p stride)
  (set-puzzle-move-index! p 0)
  (set-puzzle-move-pixels! p 0)
  (puzzle-start-split! p))

; puzzle-reveal! : puzzle? bytes? title-bank? (or/c 'A 'B) -> boolean?
;   Copies one mapped tile into the card, advances the modular destination and reports completion
;   after sixty tiles.
(define (puzzle-reveal! p screen bank layout)
  (define dst (puzzle-destination p))
  (define src (bytes-ref (title-bank-data bank (if (eq? layout 'A)
                                                   'TitlePuzzleTileMapA 'TitlePuzzleTileMapB)) dst))
  (planar-rect-copy! screen (+ card-x (* 2 (remainder dst 10))) (+ card-y (* 13 (quotient dst 10)))
                     (title-bank-data bank 'TitleArt)
                     (+ 20 (* 2 (remainder src 10))) (+ 120 (* 13 (quotient src 10)))
                     2 13)
  (set-puzzle-destination! p (remainder (+ dst (puzzle-stride p)) 60))
  (set-puzzle-tiles! p (add1 (puzzle-tiles p)))
  (>= (puzzle-tiles p) 60))

;; A horizontal carry starts at the exposed edge and continues through
;; the receiving tile. Each row and plane gets its own zero carry.

; shift-row! : bytes? exact-nonnegative-integer? exact-positive-integer? boolean? -> byte?
;   A horizontal carry starts at the exposed edge and continues through the receiving tile.
(define (shift-row! screen start width right?)
  (define step (if right? 1 -1))
  (define first (if right? start (+ start (sub1 width))))
  (define end (if right? (+ start width) (sub1 start)))
  (for/fold ([carry 0]) ([i (in-range first end step)])
    (define byte (bytes-ref screen i))
    (cond
      [right? (bytes-set! screen i (bitwise-ior carry (arithmetic-shift byte -1)))
              (arithmetic-shift (bitwise-and byte 1) 7)]
      [else (bytes-set! screen i (bitwise-ior carry (u8 (arithmetic-shift byte 1))))
            (arithmetic-shift byte -7)])))

; slide-move! : bytes? move? -> (or/c 13 16)
;   Shifts the selected tile strip by one pixel and returns the pixel count needed to finish that
;   move.
(define (slide-move! screen m)
  (define x (+ card-x (* 2 (move-column m))))
  (define y (+ card-y (* 13 (move-row m))))
  (define length (move-length m))
  (case (move-direction m)
    [(0 2)
     (define right? (zero? (move-direction m)))
     (for* ([row (in-range y (+ y 13))] [plane (in-range 4)])
       (shift-row! screen (planar-offset row plane (if right? x (- x 2))) (* 2 (add1
                                                                                length)) right?))
     16]
    [(1)
     (for ([plane (in-range 4)])
       (for/fold ([carry 0]) ([row (in-range y (+ y (* 13 (add1 length))))])
         (define at (planar-offset row plane x))
         (define old (be16 screen at))
         (be16-set! screen at carry)
         old))
     13]
    [(3)
     (define first (- y 13))
     (define last (+ y (* 13 length) -1))
     (for ([plane (in-range 4)])
       (for ([row (in-range first last)])
         (define at (planar-offset row plane x))
         (be16-set! screen at (be16 screen (+ at 160))))
       (be16-set! screen (planar-offset last plane x) 0))
     13]
    [else (error 'puzzle-slide! "invalid strip direction")]))

; puzzle-slide! : puzzle? bytes? (or/c 'A 'B) -> boolean?
;   Advances one pixel of the scheduled slide, moving to the next command at a full tile displacement.
(define (puzzle-slide! p screen layout)
  (define moves (hash-ref (puzzle-moves p) layout))
  (define i (puzzle-move-index p))
  (cond
    [(= i (vector-length moves)) #t]
    [else
     (define steps (slide-move! screen (vector-ref moves i)))
     (define count (add1 (puzzle-move-pixels p)))
     (if (= steps count)
         (begin (set-puzzle-move-index! p (add1 i)) (set-puzzle-move-pixels! p 0))
         (set-puzzle-move-pixels! p count))
     #f]))

; puzzle-start-split! : puzzle? -> void?
;   Resets the two eighty-update outward/inward separation passes.
(define (puzzle-start-split! p)
  (set-puzzle-split-left! p 80)
  (set-puzzle-split-passes! p 2))

; split-vertical! : bytes? boolean? -> void?
;   Moves the selected bitplane's upper and lower card halves one row apart or together, clearing
;   exposed rows.
(define (split-vertical! screen inward?)
  (define plane (if inward? 2 0))
  (define first (if inward? 39 0))
  (define last (if inward? 38 77))
  (define (at row) (planar-offset (+ card-y row) plane card-x))
  (define (copy! dst src)
    (define i (at src))
    (bytes-copy! screen (at dst) screen i (+ i 20)))
  ;; Preserve the order at the overlapping center row.
  (for ([i (in-range 39)])
    (copy! (+ first i) (+ first i 1))
    (copy! (+ (- last i) 1) (- last i)))
  (when inward? (bytes-copy! screen (at 0) zero-row))
  (bytes-copy! screen (at 39) zero-row))

; puzzle-split! : puzzle? bytes? exact-nonnegative-integer? -> boolean?
;   Shifts horizontal card halves each update and vertical halves on odd ticks, reporting completion
;   after both passes.
(define (puzzle-split! p screen master-tick)
  (define inward? (= (puzzle-split-passes p) 1))
  (define plane (if inward? 3 1))
  (for ([y (in-range card-y (+ card-y 79))])
    (define start (planar-offset y plane card-x))
    (shift-row! screen start 10 inward?)
    (shift-row! screen (+ start 10) 10 (not inward?)))
  (when (odd? master-tick) (split-vertical! screen inward?))
  (define remaining (sub1 (puzzle-split-left p)))
  (cond
    [(zero? remaining)
     (set-puzzle-split-left! p 80)
     (set-puzzle-split-passes! p (sub1 (puzzle-split-passes p)))
     (zero? (puzzle-split-passes p))]
    [else (set-puzzle-split-left! p remaining) #f]))
