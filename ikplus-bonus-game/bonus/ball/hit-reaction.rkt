#lang racket/base

;;; Bonus / Ball / Hit Reaction
;; Original hit-reaction animation, placement and reaction shadow rows.

(require json racket/runtime-path "shield.rkt")

(provide make-hit-reaction reaction-step! reaction-move reaction-pose
         reaction-finished? reaction-placement reaction-pose-ids reaction-shadow-rows)

; reaction-data : path?
;   Packaged knockdown move streams, pose spans and shadow masks.
(define-runtime-path reaction-data "../../assets/fighters/reactions.json")

; data : any/c
;   Decoded JSON containing original knockdown poses, shadow masks and animation streams.
(define data (call-with-input-file reaction-data read-json))

; poses : hash?
;   Pose specifications indexed by body sprite ID, including boundary spans and shadow rows.
(define poses
  (for/hash ([row (in-list (hash-ref data 'poses))])
    (values (hash-ref row 'id) row)))

; reaction-pose-ids : any/c
;   Sorted body sprite IDs needed to render the original hit reactions.
(define reaction-pose-ids (sort (hash-keys poses) <))

; reaction-shadow-rows : any/c -> any/c
;   Returns a pose's shadow row bitsets, or #f when no reaction pose has that ID.
(define (reaction-shadow-rows pose)
  (define spec (hash-ref poses pose #f))
  (and spec (list->vector (hash-ref spec 'shadow))))

; streams : hash?
;   Move IDs mapped to vectors of pose, displacement and flag triples for each reaction frame.
(define streams
  (for/hash ([row (in-list (hash-ref data 'moves))])
    (values (hash-ref row 'id)
            (list->vector
             (map vector (hash-ref row 'poses) (hash-ref row 'deltas) (hash-ref row 'flags))))))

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

; make-hit-reaction : any/c any/c -> reaction?
;   Chooses a knockdown move from the defender's facing and incoming ball direction, preserving its
;   initial placement.
(define (make-hit-reaction defender incoming-vx)
  (define state (shield-state defender))
  (define facing (vector-ref side-bits state))
  ;; $BC5E selects one of two moves by X velocity sign XOR facing.
  (define move (+ #x11 (bitwise-xor facing (if (negative? incoming-vx) 1 0))))
  (reaction move facing (vector-ref fighter-coarse-xs state)
            (shield-fighter-frame defender) 0 #f))

; u8 : any/c -> exact-integer?
;   Wraps an integer to its low eight bits, matching Amiga byte arithmetic.
(define (u8 n) (bitwise-and n #xff))

; move-anchor : any/c any/c any/c any/c -> any/c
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

; reaction-step! : any/c -> void?
;   Advances one knockdown frame, applies bounded body displacement and latches the terminal flag.
(define (reaction-step! state)
  (unless (reaction-finished? state)
    (define index (reaction-cursor state))
    (define row (vector-ref (hash-ref streams (reaction-move state)) index))
    (define pose (vector-ref row 0))
    (define dx (vector-ref row 1))
    (define flags (vector-ref row 2))
    (define span (hash-ref (hash-ref poses pose) 'span))
    (set-reaction-pose! state pose)
    (set-reaction-x! state (move-anchor (reaction-x state) dx span (reaction-facing state)))
    (set-reaction-cursor! state (add1 index))
    (when (bitwise-bit-set? flags 5) (set-reaction-finished?! state #t))))

; reaction-placement : any/c -> fighter-placement?
;   Converts the reaction's coarse anchor and facing into a screen-space fighter placement.
(define (reaction-placement state)
  (fighter-placement (reaction-pose state) (- (* 2 (reaction-x state)) 32) 96
                     (= (reaction-facing state) 1)))
