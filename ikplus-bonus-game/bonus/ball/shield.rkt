#lang racket

;;; Ball Bonus / Shield Pose State Machine

;; Implements the original seven-state shield selector and the paired fighter/shield placements used
;; by drawing and collision. Direction input is interpreted relative to the previous side, so
;; vertical-only movement preserves a left/right stance rather than selecting an unrelated absolute
;; pose.
;;
;; shield stores a transition-table row 0..6. The joystick nibble maps through nine input commands
;; into the seven-by-nine transition table; high-bit entries encode side-relative results. Separate
;; tables select body pose, mirroring, shield view and anchors. Coarse X uses two-pixel units with
;; the original 32-pixel screen correction; visible shield artwork also has view-specific padding.
;;
;; make-shield initializes the retail pose and shield-step! applies one direction nibble.
;; held-fighter-placement and held-shield-placement package pixel coordinates for renderers and
;; collision masks. Individual coordinate/view accessors and the exported original tables support
;; validation; joystick-nibble re-exports the shared boolean encoder.

(require "../../input/encoding.rkt")

;; IK+ retail Amiga shield direction/pose selector.
;; All eight tables below are bytes from the unpacked 68000 executable:
;; input remap $C4BE, transition matrix $C4CE, pose-dependent values
;; $C50D, $C514, $C51B, $C522, $C529, and $C530.
;; Runtime $C3EC dispatches these; drawing is handled separately by $B97A.

(provide (struct-out shield)
         (struct-out fighter-placement) (struct-out shield-placement)
         held-fighter-placement held-shield-placement shield-art-x-offset
         make-shield shield-step!
         joystick-nibble shield-screen-x shield-screen-y shield-view-index
         shield-fighter-frame shield-fighter-screen-x
         shield-fighter-screen-y shield-fighter-mirrored?
         shield-table-state-count
         input-codes transitions views coarse-xs coarse-ys
         fighter-coarse-xs fighter-poses side-bits)

(struct shield (state) #:mutable #:transparent)
;; state : (integer-in 0 6)
;;   Current row of the seven-state retail shield transition table.
(struct fighter-placement (pose x y mirrored?) #:transparent)
;; pose : exact-integer?
;;   Body sprite ID used by both drawing and collision-mask lookup.
;; x : exact-integer?
;;   Left edge of the fighter's sprite canvas in logical screen pixels.
;; y : exact-integer?
;;   Top edge of the fighter's sprite canvas in logical screen pixels.
;; mirrored? : boolean?
;;   Whether to reflect the body sprite and its collision coverage horizontally.
(struct shield-placement (view x y) #:transparent)
;; view : (integer-in 0 2)
;;   Shield artwork selector: 0 left edge, 1 front face, 2 right edge.
;; x : exact-integer?
;;   Left edge of the visible shield artwork in logical screen pixels.
;; y : exact-integer?
;;   Top edge of the visible shield artwork in logical screen pixels.

; shield-table-state-count : exact-integer?
;   Number of entries in the original shield pose and transition tables, including the central front
;   pose.
(define shield-table-state-count 7)

;; $C4BE: low four bits of hardware joystick byte -> 0..8 input command.

; input-codes : (vectorof (integer-in 0 8))
;   Maps the four direction bits to one of nine shield transition commands.
(define input-codes '#(0 0 0 0 0 6 4 5 0 2 0 1 0 8 7 3))

;; $C4CE: 7 previous shield poses, 9 possible joystick commands each.
;; High-bit entries ($80/$82) preserve the existing left/right side while
;; selecting the upper or lower shield position.

; transitions : (vectorof byte?)
;   Nine transition bytes per shield state; high-bit entries encode a pose relative to the current
;   side.
(define transitions
  '#(#x00 #x01 #x01 #x00 #x04 #x03 #x03 #x00 #x01
          #x00 #x01 #x02 #x01 #x03 #x03 #x03 #x00 #x02
          #x01 #x01 #x02 #x02 #x03 #x03 #x06 #x01 #x02
          #x00 #x01 #x02 #x03 #x04 #x05 #x06 #x80 #x82
          #x00 #x03 #x03 #x04 #x04 #x05 #x05 #x04 #x05
          #x03 #x03 #x03 #x05 #x04 #x05 #x06 #x04 #x06
          #x03 #x03 #x02 #x06 #x05 #x05 #x06 #x05 #x06))

;; $C50D chooses one of three shield bitmap-source variants (0, 1, 2).
;; $C514/$C522 set the coarse sprite x and y positions; the renderer converts
;; x to double-width game pixels and adds 96 to y. Those are BLIT origins, not
;; the left edges of the visible, tightly cropped shield PNGs (see below).

; views : (vectorof (integer-in 0 2))
;   Shield artwork selector for each of the seven shield states.
(define views '#(0 0 0 1 2 2 2))

; coarse-xs : (vectorof byte?)
;   Horizontal shield anchors in two-pixel units, indexed by shield state.
(define coarse-xs '#(88 88 88 88 104 104 104))

; coarse-ys : (vectorof byte?)
;   Vertical shield offsets in pixels relative to screen row 96, indexed by shield state.
(define coarse-ys '#(32 53 74 53 32 53 74))

; side-bits : (vectorof (integer-in 0 1))
;   Fighter mirroring flags by shield state, also used to resolve relative-side transitions.
(define side-bits '#(1 1 1 1 0 0 0)) ; $C529 -> $683+d2

;; Original $B9AE-$B9FA draws 16-pixel-wide source columns from the
;; bonus/UI bitmap (file offset $1C45C, loaded at runtime with +$600):
;;
;;   view 0: A0=$225B4 -> atlas (192,146), visible x 192..195  (+ 0)
;;   view 1: A0=$225B8 -> atlas (224,146), visible x 228..255  (+ 4)
;;   view 2: A0=$225B6 -> atlas (208,146), visible x 220..223  (+12)
;;
;; View 1 blits a second 16-pixel column at destination x+16. Our extracted
;; PNGs trim transparent borders, so their draw/collision positions must
;; include the discarded *source-column* padding. This was the Stage 3
;; right-facing shield alignment bug; left-facing placement was already right.

; visible-x-offsets : (vectorof exact-nonnegative-integer?)
;   Pixel offsets from each shield view's blitter anchor to the visible artwork.
(define visible-x-offsets '#(0 4 12))

; shield-art-x-offset : (integer-in 0 2) -> exact-nonnegative-integer?
;   Returns the visible artwork's horizontal offset from its blitter anchor for a shield view.
(define (shield-art-x-offset view) (vector-ref visible-x-offsets view))

;; These were also written by $C3EC, but Stage 2 did not use them:
;; $C51B selects the fighter's horizontal sprite origin ($680+d2).
;; $C530 selects the *actual 80x100 retail fighter pose* ($67D+d2).
;; The original renderer at $93C8 uses the mirrored sprite-pointer table
;; $57820 when side-bits is 1; otherwise it uses $48220.

; fighter-coarse-xs : (vectorof byte?)
;   Horizontal body anchors in two-pixel units, indexed by shield state.
(define fighter-coarse-xs '#(72 72 72 72 88 88 88))

; fighter-poses : (vectorof byte?)
;   Body sprite IDs corresponding to the seven held-shield states.
(define fighter-poses '#(24 35 34 58 24 35 34))

;; Both original bitmap painters compensate for a four-byte destination
;; offset: the fighter renderer starts at $3BFC = 96*160 - 4, and the
;; generic bonus/shield renderer subtracts four bytes at $1BB5C.
;; One byte covers eight horizontal pixels of a bitplane, so the source
;; tables' coarse x positions are 32 screen pixels to the right of the
;; actual output coordinates.  Do not bake this adjustment into the PNGs.

; retail-blit-x-adjustment : exact-integer?
;   Pixel offset subtracted from doubled Amiga anchors to obtain visible screen X coordinates.
(define retail-blit-x-adjustment 32)

; make-shield : -> shield?
;   $B7A2-$B7B2 initializes the pose byte to 3 before calling $C3EC.
(define (make-shield)
  ;; $B7A2-$B7B2 initializes the pose byte to 3 before calling $C3EC.
  (shield 3))

; shield-step! : shield? (integer-in 0 15) -> shield?
;   Resolves a direction nibble through the original transition tables and updates the held-shield
;   state.
(define (shield-step! s nibble)
  (unless (and (exact-integer? nibble) (<= 0 nibble 15))
    (raise-argument-error 'shield-step! "integer in [0,15]" nibble))
  (define previous (shield-state s))
  (define command (vector-ref input-codes nibble))
  (define encoded (vector-ref transitions (+ (* previous 9) command)))
  (define next
    (if (>= encoded #x80)
        (+ (* 4 (bitwise-xor 1 (vector-ref side-bits previous)))
           (bitwise-and encoded #x03))
        encoded))
  (unless (< next shield-table-state-count)
    (error 'shield-step! "invalid original shield lookup result: ~a" next))
  (set-shield-state! s next)
  s)

; shield-screen-x : shield? -> exact-integer?
;   Converts the current shield anchor and artwork padding to a logical screen X coordinate.
(define (shield-screen-x s)
  (define state (shield-state s))
  (- (+ (* 2 (vector-ref coarse-xs state))
        (vector-ref visible-x-offsets (vector-ref views state)))
     retail-blit-x-adjustment))

; shield-screen-y : shield? -> exact-integer?
;   Adds the current shield's vertical offset to its screen-row-96 origin.
(define (shield-screen-y s)
  (+ 96 (vector-ref coarse-ys (shield-state s))))

; shield-view-index : shield? -> (integer-in 0 2)
;   Selects left-edge, front-face or right-edge shield artwork for the current state.
(define (shield-view-index s)
  (vector-ref views (shield-state s)))

; shield-fighter-frame : shield? -> (or/c 24 35 34 58)
;   Returns the body sprite ID paired with the current held-shield pose.
(define (shield-fighter-frame s)
  (vector-ref fighter-poses (shield-state s)))

; shield-fighter-screen-x : shield? -> exact-integer?
;   The 80-wide PNGs retain original sprite padding.
(define (shield-fighter-screen-x s)
  ;; The 80-wide PNGs retain original sprite padding.  Mirroring is across
  ;; the full 80 pixels; this adjustment shifts both orientations equally.
  (- (* 2 (vector-ref fighter-coarse-xs (shield-state s)))
     retail-blit-x-adjustment))

; shield-fighter-screen-y : shield? -> exact-integer?
;   Vertical component of $3BFC is 96 scanlines of 160 bytes each; the four-byte horizontal
;   correction is applied above.
(define (shield-fighter-screen-y _s)
  ;; Vertical component of $3BFC is 96 scanlines of 160 bytes each;
  ;; the four-byte horizontal correction is applied above.
  96)

; shield-fighter-mirrored? : shield? -> boolean?
;   Reports whether the current held-shield pose uses a horizontally reflected fighter sprite.
(define (shield-fighter-mirrored? s)
  (not (zero? (vector-ref side-bits (shield-state s)))))

; held-fighter-placement : shield? -> fighter-placement?
;   Packages the body pose, screen coordinates and mirroring for rendering and collision lookup.
(define (held-fighter-placement s)
  (fighter-placement (shield-fighter-frame s) (shield-fighter-screen-x s)
                     (shield-fighter-screen-y s) (shield-fighter-mirrored? s)))

; held-shield-placement : shield? -> shield-placement?
;   Packages the shield view and visible screen coordinates for rendering and collision lookup.
(define (held-shield-placement s)
  (shield-placement (shield-view-index s) (shield-screen-x s) (shield-screen-y s)))
