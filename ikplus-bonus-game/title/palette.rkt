#lang racket/base

;;; Title / Working, Visible and Raster Colors

;; Implements title color fades, cycling and copper-style scanline wipes separately from planar
;; bitmap drawing. This preserves the original distinction between palette values being prepared and
;; colors already visible in a frame.
;;
;; A title-palette contains sixteen working and visible RGB12 words, an RGBA lookup buffer, eight
;; decoded wipe bands and counters for fades/help-stream rotations. Publication copies working
;; colors; direct writes update both immediately. Fades move channel components toward a target on
;; admitted visits, puzzle colors rotate under master-bit timing, and the help stream controls
;; delayed rotations.
;;
;; make-title-palette/reset initialize state. palette-install!, palette-direct! and palette-publish!
;; implement the two update paths. Fade, wipe, puzzle and help operations advance their respective
;; effects. palette-write-rgba! converts a planar frame using visible colors and optional per-row
;; wipe palettes.

(require "bank.rkt" "planar.rkt")

(provide make-title-palette palette-reset! palette-publish! palette-install!
         palette-direct! palette-set-wipe! palette-fade! palette-write-rgba!
         palette-cycle-puzzle! palette-start-help! palette-step-help!
         title-palette-current title-palette-visible title-palette-wipe
         title-palette-fade-counter title-palette-help-cursor
         title-palette-help-cycles title-palette-help-steps title-palette-help-delay)

(struct title-palette
  (current visible colors bands first-band-row
           [wipe #:mutable] [fade-counter #:mutable] [help-cursor #:mutable]
           [help-cycles #:mutable] [help-steps #:mutable] [help-delay #:mutable])
  #:transparent)
;; current : (vectorof exact-nonnegative-integer?)
;;   Working sixteen-color palette modified by stage transitions, fades and color cycling.
;; visible : (vectorof exact-nonnegative-integer?)
;;   Published sixteen-color palette used when converting the current screen to RGBA.
;; colors : bytes?
;;   Reusable sixty-four-byte RGBA lookup buffer expanded from twelve-bit palette words.
;; bands : (vectorof (vectorof exact-nonnegative-integer?))
;;   Eight copper-derived palettes for the scanline wipe, each replacing the first eight colors.
;; first-band-row : exact-integer?
;;   Screen-relative row of the first copper color band before a wipe offset is applied.
;; wipe : (or/c #f exact-integer?)
;;   Current first wipe-band row, or #f when the published palette applies uniformly.
;; fade-counter : exact-integer?
;;   Counter used to pace incremental movement of palette channels toward a fade target.
;; help-cursor : exact-integer?
;;   Next position in the help color stream, terminating at position 154.
;; help-cycles : exact-integer?
;;   Full eight-color rotations still requested by the current stream command.
;; help-steps : exact-integer?
;;   Individual color shifts remaining in the current eight-step rotation.
;; help-delay : exact-integer?
;;   Countdown controlling when the help stream advances or rotates its colors.

; make-title-palette : title-bank? -> title-palette?
;   Decodes copper wipe bands and allocates zeroed working, visible and RGBA palettes.
(define (make-title-palette bank)
  (define copper (title-bank-data bank 'TitleWipeCopper))
  (define start-line (bytes-ref copper 38)) ; DIWSTRT high byte
  (define bands
    (for/vector ([band (in-range 8)])
      (for/vector ([color (in-range 8)])
        (be16 copper (+ 50 (* 36 band) (* color 4))))))
  (title-palette (make-vector 16 0) (make-vector 16 0) (make-bytes 64)
                 bands (- (bytes-ref copper 44) start-line) #f 0 0 0 0 0))

; palette-reset! : title-palette? (vectorof (integer-in 0 #xffff)) -> void?
;   Restores both palettes to the supplied black palette and clears wipe, fade and help-animation
;   progress.
(define (palette-reset! p black)
  (vector-copy! (title-palette-current p) 0 black)
  (vector-copy! (title-palette-visible p) 0 black)
  (set-title-palette-wipe! p #f)
  (set-title-palette-fade-counter! p 0)
  (set-title-palette-help-delay! p 0)
  (palette-start-help! p))

; palette-publish! : title-palette? (vectorof (integer-in 0 #xffff)) -> (or/c #f #t exact-integer?)
;   Copies working colors into the visible palette, disables the wipe and reports whether presentation
;   changed.
(define (palette-publish! p words)
  (define visible (title-palette-visible p))
  (define changed? (or (title-palette-wipe p) (not (equal? words visible))))
  ;; The VBlank entry first restores the plain Copper list.
  (set-title-palette-wipe! p #f)
  (vector-copy! visible 0 words)
  changed?)

; palette-install! : title-palette? (vectorof (integer-in 0 #xffff)) [exact-nonnegative-integer?]
;     [exact-nonnegative-integer?] [exact-nonnegative-integer?] -> void?
;   Copies a selected range of palette words into the working palette without publishing them.
(define (palette-install! p words [start 0] [end (vector-length words)] [dest 0])
  (vector-copy! (title-palette-current p) dest words start end))

; palette-direct! : title-palette? (integer-in 0 15) (integer-in 0 #xffff) -> void?
;   Writes one color into both working and visible palettes immediately.
(define (palette-direct! p index word)
  (vector-set! (title-palette-visible p) index word)
  (vector-set! (title-palette-current p) index word))

; palette-set-wipe! : title-palette? exact-integer? -> void?
;   Enables the scanline wipe at the copper-derived first row plus the requested offset.
(define (palette-set-wipe! p offset)
  (set-title-palette-wipe! p (+ offset (title-palette-first-band-row p))))

;; Return true on the admitted visit that finds no differing RGB components.

; palette-fade! : title-palette? (vectorof (integer-in 0 #xffff)) exact-integer? -> boolean?
;   Return true on the admitted visit that finds no differing RGB components.
(define (palette-fade! p target interval)
  (define counter (bitwise-and (add1 (title-palette-fade-counter p)) #xf))
  (set-title-palette-fade-counter! p counter)
  (and (>= counter (s16 interval))
       (let ([current (title-palette-current p)])
         (set-title-palette-fade-counter! p 0)
         (define changed? #f)
         (for ([to (in-vector target)] [i (in-naturals)])
           (define from (vector-ref current i))
           (define word
             (for/fold ([word from]) ([unit (in-list '(1 16 256))])
               (define mask (* #xf unit))
               (define a (bitwise-and from mask))
               (define b (bitwise-and to mask))
               (cond [(= a b) word]
                     [else (set! changed? #t) (if (< a b) (+ word unit) (- word unit))])))
           (vector-set! current i word))
         (not changed?))))

; palette-cycle-puzzle! : title-palette? exact-nonnegative-integer? -> void?
;   Rotates colors 9 through 15 once every four master ticks.
(define (palette-cycle-puzzle! p master-tick)
  (when (zero? (bitwise-and master-tick 3))
    (define words (title-palette-current p))
    (define last (vector-ref words 15))
    (for ([i (in-range 15 9 -1)]) (vector-set! words i (vector-ref words (sub1 i))))
    (vector-set! words 9 last)))

; palette-start-help! : title-palette? -> void?
;   Rewinds the help color-stream cursor and clears pending rotations.
(define (palette-start-help! p)
  (set-title-palette-help-cursor! p 0)
  (set-title-palette-help-cycles! p 0)
  (set-title-palette-help-steps! p 0))

; palette-step-help! : title-palette? (vectorof (integer-in 0 #xffff)) (vectorof (integer-in 0
;     #xffff)) -> boolean?
;   Advances the delayed help color stream or its requested rotations, reporting completion at the end
;   of the stream.
(define (palette-step-help! p prefix stream)
  (define delay (u16 (sub1 (bitwise-and (title-palette-help-delay p) #xf))))
  (set-title-palette-help-delay! p delay)
  (and (zero? delay)
       (let ([cursor (title-palette-help-cursor p)]
             [cycles (title-palette-help-cycles p)]
             [words (title-palette-current p)])
         (set-title-palette-help-delay! p 3)
         (cond
           [(>= cursor 154) #t]
           [(positive? cycles)
            (define first (vector-ref words 8))
            (for ([i (in-range 8 15)]) (vector-set! words i (vector-ref words (add1 i))))
            (vector-set! words 15 first)
            (define steps (u16 (sub1 (title-palette-help-steps p))))
            (set-title-palette-help-steps! p steps)
            (when (zero? steps)
              (set-title-palette-help-cycles! p (sub1 cycles))
              (when (> cycles 1) (set-title-palette-help-steps! p 8)))
            #f]
           [else
            (set-title-palette-help-cursor! p (add1 cursor))
            (for ([i (in-range (- cursor 7) (add1 cursor))] [out (in-range 8 16)])
              (vector-set! words out (if (negative? i) (vector-ref prefix (+ i 8))
                                         (vector-ref stream i))))
            (define command (arithmetic-shift (vector-ref words 15) -12))
            (when (positive? command)
              (set-title-palette-help-cycles! p command)
              (set-title-palette-help-steps! p 8))
            #f]))))

; write-colors! : bytes? (vectorof (integer-in 0 #xffff)) -> void?
;   Expands twelve-bit RGB words to opaque eight-bit-per-channel RGBA entries.
(define (write-colors! rgba words)
  (for ([word (in-vector words)] [i (in-range 0 (* 4 (vector-length words)) 4)])
    (bytes-set! rgba i (* 17 (bitwise-and #xf (arithmetic-shift word -8))))
    (bytes-set! rgba (+ i 1) (* 17 (bitwise-and #xf (arithmetic-shift word -4))))
    (bytes-set! rgba (+ i 2) (* 17 (bitwise-and #xf word)))
    (bytes-set! rgba (+ i 3) 255)))

; palette-write-rgba! : title-palette? bytes? bytes? -> void?
;   Converts a planar title frame using the visible colors and any scanline-dependent copper wipe
;   bands.
(define (palette-write-rgba! p screen dst)
  (define colors (title-palette-colors p))
  (define first-row (title-palette-wipe p))
  (write-colors! colors (title-palette-visible p))
  (define (begin-row! y)
    (define band (- y first-row))
    (when (>= band 0)
      ;; The last group persists below its WAIT. If it starts above the
      ;; viewport, apply the most recent group on the first visible row.
      (when (or (zero? y) (< band 8))
        (write-colors! colors (vector-ref (title-palette-bands p) (min 7 band))))))
  (write-planar-rgba! dst screen colors (if first-row begin-row! void)))
