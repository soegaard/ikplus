#lang racket/base

;;; Bonus / Ball / Hit Reaction
;; Original hit-reaction animation, placement and reaction shadow rows.

(require json racket/runtime-path "shield.rkt")

(provide make-hit-reaction reaction-step! reaction-move reaction-pose
         reaction-finished? reaction-placement reaction-pose-ids reaction-shadow-rows)

; reaction-data : path?
;   Anchors the reaction data to this module, independent of the process working directory.
(define-runtime-path reaction-data "../../assets/fighters/reactions.json")

; data : any/c
;   Holds data for the operations in this module.
(define data (call-with-input-file reaction-data read-json))

; poses : hash?
;   Holds poses for the operations in this module.
(define poses
  (for/hash ([row (in-list (hash-ref data 'poses))])
    (values (hash-ref row 'id) row)))

; reaction-pose-ids : any/c
;   Holds reaction pose ids for the operations in this module.
(define reaction-pose-ids (sort (hash-keys poses) <))

; reaction-shadow-rows : any/c -> any/c
;   Returns reaction shadow rows for the supplied state or lookup arguments.
(define (reaction-shadow-rows pose)
  (define spec (hash-ref poses pose #f))
  (and spec (list->vector (hash-ref spec 'shadow))))

; streams : hash?
;   Holds streams for the operations in this module.
(define streams
  (for/hash ([row (in-list (hash-ref data 'moves))])
    (values (hash-ref row 'id)
            (list->vector
             (map vector (hash-ref row 'poses) (hash-ref row 'deltas) (hash-ref row 'flags))))))

(struct reaction (move facing [x #:mutable] [pose #:mutable] [cursor #:mutable]
                       [finished? #:mutable]) #:transparent)
;; Fields are listed in constructor order.
;; move: Move retained by the reaction record.
;; facing: Facing retained by the reaction record.
;; x: X in the coordinate system of this record’s producer.
;; pose: Pose retained by the reaction record.
;; cursor: Cursor retained by the reaction record.
;; finished?: Whether finished; updated only when the owning model changes it.
;; Mutable fields belong to the component that created the record.

; make-hit-reaction : any/c any/c -> reaction?
;   Creates hit reaction for the supplied arguments.
(define (make-hit-reaction defender incoming-vx)
  (define state (shield-state defender))
  (define facing (vector-ref side-bits state))
  ;; $BC5E selects one of two moves by X velocity sign XOR facing.
  (define move (+ #x11 (bitwise-xor facing (if (negative? incoming-vx) 1 0))))
  (reaction move facing (vector-ref fighter-coarse-xs state)
            (shield-fighter-frame defender) 0 #f))

; u8 : any/c -> exact-integer?
;   Returns u8 for the supplied state or lookup arguments.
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
;   Applies reaction step to the supplied mutable state.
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
;   Returns reaction placement for the supplied state or lookup arguments.
(define (reaction-placement state)
  (fighter-placement (reaction-pose state) (- (* 2 (reaction-x state)) 32) 96
                     (= (reaction-facing state) 1)))
