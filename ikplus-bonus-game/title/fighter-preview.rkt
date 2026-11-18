#lang racket/base

;;; Title / Fighter Preview
;; Title miniature fighter animation and original placement.

(require "bank.rkt" "planar.rkt" "../game/random.rkt")

(provide make-fighter-preview fighter-preview-reset! fighter-preview-release!
         fighter-preview-step! fighter-preview-snapshot preview-mask
         title-ai-settings response-move fighter-displaced-x)

(struct fighter (x facing pose active cursor next idle flags threat recovery?)
  #:mutable #:transparent)
;; x : exact-integer?
;;   X retained by the fighter record.
;; facing : exact-integer?
;;   Facing retained by the fighter record.
;; pose : exact-integer?
;;   Pose retained by the fighter record.
;; active : exact-integer?
;;   Active retained by the fighter record.
;; cursor : exact-integer?
;;   Cursor retained by the fighter record.
;; next : exact-integer?
;;   Next retained by the fighter record.
;; idle : exact-integer?
;;   Idle retained by the fighter record.
;; flags : exact-integer?
;;   Flags retained by the fighter record.
;; threat : exact-integer?
;;   Threat retained by the fighter record.
;; recovery? : boolean?
;;   Whether recovery.
(struct preview (fighters bank mask) #:transparent)
;; fighters : (vectorof fighter?)
;;   Fighters retained by the preview record.
;; bank : title-bank?
;;   Bank retained by the preview record.
;; mask : bytes?
;;   Mask retained by the preview record.

; capture-row-bytes : exact-integer?
;   Defines capture row bytes in the representation used by this module.
(define capture-row-bytes 40)
;; $67FA0 - $66E20. The painter still addresses its ordinary mask bank.

; capture-offset : exact-integer?
;   Defines capture offset in the representation used by this module.
(define capture-offset #x1180)

; make-fighter-preview : any/c -> preview?
;   Creates fighter preview for the supplied arguments.
(define (make-fighter-preview bank)
  (preview (build-vector 3 (lambda (_) (fighter 0 0 #x57 0 0 0 0 0 0 #f)))
           bank (make-bytes (* capture-row-bytes 88))))

; stream-byte : any/c any/c -> byte?
;   Returns stream byte for the supplied state or lookup arguments.
(define (stream-byte bank address)
  (bytes-ref (title-bank-data bank 'FighterMoveStreams) (- address #x9e0a)))

; ai-byte : any/c any/c -> byte?
;   Returns ai byte for the supplied state or lookup arguments.
(define (ai-byte bank address)
  (bytes-ref (title-bank-data bank 'FighterAI) (- address #x72a2)))

; initialize-cursors! : any/c any/c any/c -> any/c
;   Applies initialize cursors to the supplied mutable state.
(define (initialize-cursors! f bank move)
  (define start (stream-byte bank (+ #x9e0a move)))
  (set-fighter-active! f move)
  (set-fighter-cursor! f start)
  (set-fighter-next! f start)
  (set-fighter-flags! f 0)
  (set-fighter-recovery?! f #f))
;; The retained threat flag survives cursor initialization.

; force-move! : any/c any/c any/c -> any/c
;   The retained threat flag survives cursor initialization.
(define (force-move! f bank move)
  (set-fighter-idle! f move)
  (initialize-cursors! f bank move))

; fighter-preview-reset! : any/c any/c -> void?
;   Applies fighter preview reset to the supplied mutable state.
(define (fighter-preview-reset! p rng)
  (define start (title-bank-data (preview-bank p) 'FighterStart))
  (bytes-fill! (preview-mask p) 0)
  ;; Cold startup invokes the first ordinary round's initialization before
  ;; entering the title. Draw the three coarse-X jitters in its slot order.
  (for ([slot (in-range 2 -1 -1)])
    (define f (vector-ref (preview-fighters p) slot))
    (set-fighter-x! f (+ (bytes-ref start slot) (bitwise-and (random-byte! rng) 3)))
    (set-fighter-facing! f (bytes-ref start (+ slot 3)))
    (set-fighter-pose! f 0)
    (set-fighter-threat! f 0)
    (force-move! f (preview-bank p) #x1c)))

; fighter-preview-release! : any/c -> void?
;   Applies fighter preview release to the supplied mutable state.
(define (fighter-preview-release! p)
  (for ([slot (in-range 2 -1 -1)])
    (define f (vector-ref (preview-fighters p) slot))
    ;; The foreground's MOVE.B #$57,D0 carries into the next force call.
    (force-move! f (preview-bank p) (if (= slot 2) 0 #x57))
    (set-fighter-pose! f #x57)))

; choose-requested! : any/c any/c any/c any/c -> any/c
;   Chooses requested in the supplied mutable state.
(define (choose-requested! f bank rng request)
  (cond
    [(positive? request) (force-move! f bank request)]
    [else
     (define idle (u8 (add1 (fighter-idle f))))
     (set-fighter-idle! f idle)
     ;; The mode-8 port has no Amiga recent-key command in the idle selector.
     (if (and (bitwise-bit-set? idle 7) (< (bitwise-and (random-byte! rng) #x7f) 8))
         (begin
           (set-fighter-idle! f (add1 (bitwise-and (random-byte! rng) 63)))
           (initialize-cursors! f bank #x20))
         (initialize-cursors! f bank 0))]))

; title-ai-settings : any/c -> (values exact-integer? exact-integer? exact-integer? exact-integer?)
;   Returns title ai settings for the supplied state or lookup arguments.
(define (title-ai-settings tick)
  (values 5 (if (bitwise-bit-set? tick 3) 0 6)
          (if (bitwise-bit-set? tick 6) 5 1) 5))

; pair-geometry : any/c any/c -> (values number? exact-integer?)
;   Returns pair geometry for the supplied state or lookup arguments.
(define (pair-geometry acting target)
  (define (reference f) (+ (fighter-x f) (if (zero? (fighter-facing f)) 12 28)))
  (define dx (s8 (- (reference acting) (reference target))))
  (values (+ (if (negative? dx) 0 4) (* 2 (fighter-facing acting)) (fighter-facing target))
          (arithmetic-shift (abs dx) -2)))

; bounded-index : any/c any/c -> any/c
;   Returns bounded index for the supplied state or lookup arguments.
(define (bounded-index rng bound)
  (let loop ([budget 256])
    (when (zero? budget) (error 'fighter-preview-step! "AI random draw budget exhausted"))
    (define sample (random-byte! rng))
    (define wide (bitwise-and sample 31))
    (define narrow (bitwise-and sample 15))
    (cond [(< wide bound) wide] [(< narrow bound) narrow] [else (loop (sub1 budget))])))

; proactive-move : any/c any/c any/c any/c any/c -> any/c
;   Returns proactive move for the supplied state or lookup arguments.
(define (proactive-move bank rng geometry q difficulty)
  (cond
    [(positive? (ai-byte bank (+ #x72ba geometry)))
     ;; The choice is consumed even on the fixed middle-range path.
     (define index (bounded-index rng 12))
     (cond [(< q 8) (ai-byte bank (+ #x730f index))]
           [(< q 12) #x0e]
           [else (ai-byte bank (+ #x7303 index))])]
    [(>= q 10) (ai-byte bank (+ #x731b (bounded-index rng 12)))]
    [else
     (define row (ai-byte bank (+ #x73d3 q)))
     (define bound (ai-byte bank (+ #x72b4 difficulty)))
     (ai-byte bank (+ #x7367 row (bounded-index rng bound)))]))

; response-move : any/c any/c any/c any/c any/c -> any/c
;   The extracted byte window includes the class and move-list aliases and the following opcode
;   bytes that those lookups can actually read.
(define (response-move bank rng geometry target-move response-level)
  ;; The extracted byte window includes the class and move-list aliases
  ;; and the following opcode bytes that those lookups can actually read.
  (define class (s8 (ai-byte bank (+ #x72d2 target-move))))
  (define (accept threshold mask)
    (define draw (random-byte! rng))
    (and (or (< response-level 0) (>= draw (ai-byte bank (+ threshold response-level))))
         (bitwise-and draw mask)))
  (and (>= class 0)
       (let ([choice (or (and (memv target-move '(2 5 6)) (accept #x72a2 3))
                         (accept #x72a8 7))])
         (and choice
              (let ([folded (if (< geometry 4) geometry (- 7 geometry))])
                (ai-byte bank (+ #x7327 (u8 (+ (* 8 (+ (* 2 folded) class)) choice)))))))))

; update-ai! : any/c any/c any/c any/c any/c any/c any/c -> void?
;   Updates ai in the supplied mutable state.
(define (update-ai! p f slot rng difficulty response-level initiative)
  (define bank (preview-bank p))
  ;; The title sets all three round-point and hit-class bytes to zero and
  ;; has no contact pass. Every comparison ties and selects the first entry.
  ;; Target-bias bit 3 affects only the original one-human branch.
  (define target-slot (bytes-ref (title-bank-data bank 'FighterOpponents) slot))
  (define target (vector-ref (preview-fighters p) target-slot))
  (define-values (geometry q) (pair-geometry f target))
  (when (or (zero? (fighter-active f)) (bitwise-bit-set? (fighter-flags f) 4))
    (define threat? (positive? (fighter-threat target)))
    (define move
      (or (and threat? (< q 9) (response-move bank rng geometry (fighter-active target)
                                              response-level))
          (and (or (and (not threat?) (>= (fighter-idle f) 48))
                   (and (>= initiative 0) (>= (random-byte! rng) (ai-byte bank (+ #x72ae
                                                                                  initiative)))))
               (proactive-move bank rng geometry q difficulty))))
    ;; The one-shot request is consumed by setup. The next animation visit
    ;; observes its new move and zero requested move.
    (when move (choose-requested! f bank rng move))))

; fighter-displaced-x : any/c any/c any/c any/c -> any/c
;   Returns fighter displaced x for the supplied state or lookup arguments.
(define (fighter-displaced-x x facing delta span)
  (define normal? (zero? facing))
  (define anchor (u8 (if normal? (+ x delta) (- x delta))))
  (define right (u8 (if normal? (+ anchor span) (+ anchor 40))))
  (define left (if normal? anchor (u8 (- right span))))
  (define bounded
    (cond [(<= left 17) (if normal? 17 (max 0 (- (u8 (+ 17 span)) 40)))]
          [(> right 174) (if normal? (u8 (- 174 span)) 134)]
          [else anchor]))
  (if (>= bounded 208) 16 bounded))

; update-animation! : any/c any/c any/c -> any/c
;   Updates animation in the supplied mutable state.
(define (update-animation! f bank rng)
  (cond
    [(fighter-recovery? f)
     ;; Both wait bytes are zero on title entry and no title contact sets them.
     (force-move! f bank (case (fighter-pose f) [(#x27) #x23] [(#x2b) #x24] [else #x25]))]
    [else
     (set-fighter-cursor! f (fighter-next f))
     (when (or (zero? (fighter-active f))
               (>= (fighter-cursor f) (stream-byte bank (+ #x9e0b (fighter-active f)))))
       (choose-requested! f bank rng 0))
     (define i (fighter-cursor f))
     (define raw-pose (stream-byte bank (+ #x9e34 i)))
     (define pose (if (> (s8 raw-pose) #x57) #x57 raw-pose))
     (define flags (stream-byte bank (+ #xa01c i)))
     (set-fighter-pose! f pose)
     (set-fighter-flags! f flags)
     (set-fighter-threat! f (bitwise-and flags #x40))
     (when (bitwise-bit-set? flags 1)
       (set-fighter-facing! f (bitwise-xor (fighter-facing f) 1)))
     (when (bitwise-bit-set? flags 5)
       (set-fighter-recovery?! f #t))
     (define span (bytes-ref (title-bank-data bank 'FighterEdgeSpans) pose))
     (define delta (s8 (stream-byte bank (+ #x9f28 i))))
     (set-fighter-x! f (fighter-displaced-x (fighter-x f) (fighter-facing f) delta span))
     (set-fighter-next! f (u8 (add1 i)))]))

; draw-body-mask! : any/c any/c any/c -> void?
;   Draws body mask in the supplied mutable state.
(define (draw-body-mask! f bank mask)
  (define pose (vector-ref (title-bank-poses bank) (fighter-pose f)))
  (define strips (if (zero? (fighter-facing f)) (car pose) (cdr pose)))
  (define x (fighter-x f))
  (define phase (* 2 (bitwise-and x 7)))
  (define anchor (+ #x3bfc (arithmetic-shift (bitwise-and x #xf8) -2)))
  (for ([packet (in-list strips)])
    (define delta (+ anchor (strip-offset packet)))
    ;; The assembly divides the flat framebuffer byte offset by 160, then
    ;; keeps the whole remainder before converting to the 40-byte mask stride.
    (define start (- (+ (* capture-row-bytes (quotient delta 160)) (remainder delta 160))
                     capture-offset))
    (define rows (strip-rows packet))
    (for ([i (in-range 0 (bytes-length rows) 2)]
          [offset (in-naturals)])
      (define word (be16 rows i))
      (unless (zero? word)
        (define at (+ start (* capture-row-bytes offset)))
        (define shifted (arithmetic-shift word (- 16 phase)))
        (for ([j (in-range at (+ at 4))] [bits (in-range 24 -1 -8)])
          (define b (u8 (arithmetic-shift shifted (- bits))))
          (unless (zero? b)
            (bytes-set! mask j (bitwise-ior (bytes-ref mask j) b))))))))

; fighter-preview-step! : any/c any/c any/c any/c boolean? -> void?
;   Applies fighter preview step to the supplied mutable state.
(define (fighter-preview-step! p rng master-tick frame capture?)
  (define bank (preview-bank p))
  (define mask (preview-mask p))
  (bytes-fill! mask 0)
  (define-values (difficulty _target-bias response initiative) (title-ai-settings master-tick))
  (define group (arithmetic-shift frame -4))
  (for ([slot (in-range 2 -1 -1)])
    (define f (vector-ref (preview-fighters p) slot))
    (update-ai! p f slot rng difficulty response initiative)
    (update-animation! f bank rng)
    (when (and capture? (>= group slot))
      (draw-body-mask! f bank mask))))

; fighter-preview-snapshot : any/c -> list?
;   Returns fighter preview snapshot for the supplied state or lookup arguments.
(define (fighter-preview-snapshot p)
  (for/list ([f (in-vector (preview-fighters p))])
    (hasheq 'x (fighter-x f) 'facing (fighter-facing f) 'pose (fighter-pose f)
            'move (fighter-active f) 'cursor (fighter-cursor f) 'next (fighter-next f)
            'idle (fighter-idle f) 'flags (fighter-flags f) 'threat (fighter-threat f)
            'recovery (fighter-recovery? f))))
