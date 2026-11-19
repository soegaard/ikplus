#lang racket/base

;;; Ball Bonus / Knockdown Animation

;; Animates the defender after the first ball/body hit, using the two original knockdown streams and
;; their floor-shadow rows. The session advances these foreground frames while balls and the dropped
;; shield continue their object services.
;;
;; A reaction retains move $11 or $12, facing, a byte-wrapped two-pixel X anchor, pose, stream cursor
;; and completion flag. Embedded entries are pose/displacement/flag triples: displacement is signed
;; and facing-dependent, and bit $20 ends the stream. Pose spans clamp movement at arena edges.
;; Shadow data contains eight 80-bit rows per reaction pose, separate from visible sprite pixels.
;;
;; make-hit-reaction chooses the stream from facing and incoming ball direction. reaction-step!
;; advances one frame and its bounded displacement. reaction-placement supplies screen-space body
;; placement; pose/move/finished accessors expose state. reaction-shadow-rows returns copied rows for
;; rendering, and reaction-pose-ids lists required artwork.

(require racket/vector "shield.rkt")

(provide make-hit-reaction reaction-step! reaction-move reaction-pose
         reaction-finished? reaction-placement reaction-pose-ids reaction-shadow-rows)

;;; Retail Reaction Tables
;; These immutable tables contain the runtime subset of assets/fighters/reactions.json.
;; The JSON remains an offline reference, including raster hashes for the pose PNGs.
;; Addresses refer to the retail image loaded at $600; all original fields below
;; are bytes except the 80-bit shadow rows.
;;
;; Pose IDs 40..47 are shared with the fighter atlas and the move interpreter.
;; A span is the pose's horizontal edge extent in two-pixel units. move-anchor
;; combines it with the coarse X anchor before applying the original boundary rules.

; pose-spans : (hash/c exact-nonnegative-integer? byte?)
;   Eight pose edge spans from $98A2+pose, keyed by fighter pose ID 40..47.
(define pose-spans
  '#hasheq((40 . 21)
           (41 . 34)
           (42 . 34)
           (43 . 35)
           (44 . 24)
           (45 . 31)
           (46 . 34)
           (47 . 35)))

;; A pose's shadow occupies 80 original bytes at $483A0 + 80*pose: eight rows,
;; each ten bytes wide. Each 20-digit hexadecimal string preserves one complete
;; 80-bit row, including leading zeros. Vector index 0 is the top row; bit 79
;; is the leftmost pixel. The renderer mirrors and filters these rows, then draws
;; them at screen rows 192..199. They are not the fighter's collision silhouette.

; pose-shadows : (hash/c exact-nonnegative-integer? (vectorof string?))
;   Eight shadow-row vectors keyed by pose ID, with eight 80-bit hexadecimal rows per pose.
(define pose-shadows
  '#hasheq((40 . #("00000000000000000000"
                   "00000000000000000000"
                   "00000000000000000000"
                   "00000000000000000000"
                   "00000000000000000000"
                   "00000000000000000000"
                   "0000000f000000000000"
                   "0000003fc00000000000"))
           (41 . #("00000000000000000000"
                   "00000000000000000000"
                   "00000000000000000000"
                   "00000000000000000000"
                   "00000000000000000000"
                   "00000000000000000000"
                   "00000000000000000000"
                   "00000000000000000000"))
           (42 . #("00000000000000000000"
                   "00000000000000000000"
                   "00000000000000000000"
                   "00000000000000000000"
                   "0000001ff00000000000"
                   "0000007fffc000000000"
                   "000001ffffff00000000"
                   "00007ffffffff8000000"))
           (43 . #("0fffffffffffffcfc000"
                   "3ffffffffffffffff800"
                   "7ffffffffffffffffc00"
                   "fffffffffffffffffc00"
                   "fffffffffffffffffc00"
                   "fffffffffffffffffc00"
                   "fffffffffffffff8fc00"
                   "ffffffffffffffe0dc00"))
           (44 . #("3f00003f000000000000"
                   "7e0000fe000000000000"
                   "fc0000fe000000000000"
                   "fe0000ff800000000000"
                   "ff0000ffe00000000000"
                   "ffc000fff00000000000"
                   "7ff000fff00000000000"
                   "3ffc007ff80000000000"))
           (45 . #("0000fc000fc000000000"
                   "0001ffc03fe000000000"
                   "0003fffe3ff000000000"
                   "0003ffffdffc00000000"
                   "0003fffffffe00000000"
                   "0003ffffffff00000000"
                   "0003ffffffff80000000"
                   "00007fffffffc0000000"))
           (46 . #("3e3ff0f0000000000000"
                   "7cfffffc000000000000"
                   "ffffffff000000000000"
                   "ffffffffc00000000000"
                   "ffffffffe00000000000"
                   "fffffffff80000000000"
                   "fffffffffd8000000000"
                   "3fefffffff8000000000"))
           (47 . #("3ffffffffffffffffc00"
                   "fffffffffffffffffe00"
                   "fffffffffffffffffe00"
                   "fffffffffffffffffc00"
                   "fffffffffffffffff800"
                   "ffffffffffffffffe000"
                   "3fffffffffffffff8000"
                   "03fffffffffffffe0000"))))

; reaction-pose-ids : (listof exact-nonnegative-integer?)
;   Sorted fighter pose IDs whose artwork is needed by the two knockdown animations.
(define reaction-pose-ids (sort (hash-keys pose-spans) <))

; reaction-shadow-rows : exact-integer? -> (or/c #f (vectorof string?))
;   Returns a fresh vector of eight hexadecimal shadow rows, or #f for an unknown pose ID.
(define (reaction-shadow-rows pose)
  (define rows (hash-ref pose-shadows pose #f))
  (and rows (vector-copy rows)))

;; Each step is #(pose dx flags): an unsigned pose byte, a signed X-delta byte
;; in two-pixel units, and an unsigned flags byte. Normal facing adds dx; mirrored
;; facing subtracts it. Flag bit 5 (#x20) ends the reaction after that step is applied.
;; Repeated final poses are separate service steps, so keep all seven entries.
;;
;; The original stores three parallel seven-byte arrays for each move:
;;   move $11: poses $9E93, deltas $9F87, flags $A07B;
;;   move $12: poses $9E9A, deltas $9F8E, flags $A082.
;; The vectors below group matching array indices into execution-order triples.

; streams : (hash/c exact-integer? (vectorof (vector/c byte? (integer-in -128 127) byte?)))
;   Seven-step knockdown animations keyed by move ID $11 or $12.
(define streams
  '#hasheq((#x11 . #(#(44 4 #x00)
                     #(45 -2 #x00)
                     #(46 8 #x00)
                     #(47 4 #x00)
                     #(47 0 #x00)
                     #(47 0 #x00)
                     #(47 0 #x20)))
           (#x12 . #(#(40 -6 #x00)
                     #(41 -10 #x00)
                     #(42 -4 #x00)
                     #(43 -5 #x00)
                     #(43 -1 #x00)
                     #(43 0 #x00)
                     #(43 0 #x20)))))

(struct reaction (move facing [x #:mutable] [pose #:mutable] [cursor #:mutable]
                       [finished? #:mutable]) #:transparent)
;; move : exact-integer?
;;   Retail reaction move number, $11 or $12.
;; facing : exact-integer?
;;   Retail facing bit: zero for normal artwork, one for mirrored artwork.
;; x : exact-integer?
;;   Horizontal body anchor in two-pixel units, before the 32-pixel screen adjustment.
;; pose : exact-integer?
;;   Current fighter pose number.
;; cursor : exact-integer?
;;   Index of the next entry in the reaction move stream.
;; finished? : boolean?
;;   Whether the animation has reached a frame carrying the terminal recovery flag.

; make-hit-reaction : shield? exact-integer? -> reaction?
;   Chooses a knockdown move from the defender's facing and incoming ball direction, preserving its
;   initial placement.
(define (make-hit-reaction defender incoming-vx)
  (define state (shield-state defender))
  (define facing (vector-ref side-bits state))
  ;; $BC5E selects one of two moves by X velocity sign XOR facing.
  (define move (+ #x11 (bitwise-xor facing (if (negative? incoming-vx) 1 0))))
  (reaction move facing (vector-ref fighter-coarse-xs state)
            (shield-fighter-frame defender) 0 #f))

; u8 : exact-integer? -> byte?
;   Wraps an integer to its low eight bits, matching Amiga byte arithmetic.
(define (u8 n) (bitwise-and n #xff))

; move-anchor : byte? exact-integer? byte? (integer-in 0 1) -> byte?
;   Forward path of $9CF6..$9DE8.
(define (move-anchor x dx span facing)
  ;; Forward path of $9CF6..$9DE8. Extents wrap before the comparisons.
  (define mirrored? (= facing 1))
  (define next (u8 (if mirrored? (- x dx) (+ x dx))))
  (define right (u8 (+ next (if mirrored? 40 span))))
  (define left (if mirrored? (u8 (- right span)) next))
  (define corrected
    (cond [(<= left 17) (if mirrored? (max 0 (- (u8 (+ 17 span)) 40)) 17)]
          [(> right 174) (if mirrored? 134 (u8 (- 174 span)))]
          [else next]))
  (if (>= corrected 208) 16 corrected))

; reaction-step! : reaction? -> void?
;   Advances one knockdown frame, applies bounded body displacement and latches the terminal flag.
(define (reaction-step! state)
  (unless (reaction-finished? state)
    (define index (reaction-cursor state))
    (define row (vector-ref (hash-ref streams (reaction-move state)) index))
    (define pose (vector-ref row 0))
    (define dx (vector-ref row 1))
    (define flags (vector-ref row 2))
    (define span (hash-ref pose-spans pose))
    (set-reaction-pose! state pose)
    (set-reaction-x! state (move-anchor (reaction-x state) dx span (reaction-facing state)))
    (set-reaction-cursor! state (add1 index))
    (when (bitwise-bit-set? flags 5) (set-reaction-finished?! state #t))))

; reaction-placement : reaction? -> fighter-placement?
;   Converts the reaction's coarse anchor and facing into a screen-space fighter placement.
(define (reaction-placement state)
  (fighter-placement (reaction-pose state) (- (* 2 (reaction-x state)) 32) 96
                     (= (reaction-facing state) 1)))
