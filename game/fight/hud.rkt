#lang racket/base

;;; Fight / HUD and Message Drawing

;; Draws the fight's score strip, belt reports and result announcements into an indexed foreground
;; buffer. It shares the original glyphs and message scripts with the fight presentation rather than
;; using platform text rendering.
;;
;; Callers supply pixel/sprite painting procedures and published fight-picture and fight-hud records.
;; Scores, level and time retain packed-BCD values; glyph placement uses logical pixels and script
;; cursor positions. Original messages contain control codes for numbers, rankings, cursor moves and
;; enlarged text. Local multiplayer messages use a separate text color and centered backing
;; rectangle.
;;
;; draw-fight-hud! paints scores, points, participant markers and status. draw-scene-message! handles
;; local results or interprets the original message script, including the speaker. draw-belt-message!
;; renders score-derived belt names. draw-glyph! is the shared bitmap character painter, with
;; replacement, outline and vertical-scaling options.

(require "bank.rkt" "../game/number.rkt" "messages.rkt" "palette-indices.rkt" "rules.rkt"
         "score.rkt" "state.rkt"
         "../game/players.rkt")

(provide draw-fight-hud! draw-scene-message! draw-belt-message! draw-glyph! local-ink-index)

;; put! writes one destination palette index. paint-sprite! draws indexed
;; masked artwork at logical screen coordinates.

; draw-glyph! : (-> exact-integer? exact-integer? byte? void?) bytes? exact-positive-integer?
;     exact-nonnegative-integer? exact-integer? exact-integer? byte? [#:replace? boolean?] [#:scale-y
;     exact-positive-integer?] [#:outline? boolean?] -> void?
;   put! writes one destination palette index.
(define (draw-glyph! put! font rows code x y color
                     #:replace? [replace? #f] #:scale-y [scale-y 1] #:outline? [outline? #f])
  (for ([row (in-range rows)])
    (define bits (bytes-ref font (+ (* rows code) row)))
    (define edge (bitwise-xor bits (bitwise-ior bits (arithmetic-shift bits 1)
                                                (arithmetic-shift bits -1))))
    (for ([dx (in-range 8)])
      (define mask (arithmetic-shift #x80 (- dx)))
      (define ink
        (cond [(flag? bits mask) color]
              [(and outline? (flag? edge mask)) 15]
              [replace? 0]
              [else #f]))
      (when ink
        (for ([dy (in-range scale-y)])
          (put! (+ x dx) (+ y (* row scale-y) dy) ink))))))

; draw-fight-hud! : fight-bank? fight-display? (-> exact-integer? exact-integer? byte? void?) (->
;     symbol? exact-integer? exact-integer? void?) boolean? -> void?
;   Draws round points, cumulative scores, human markers, level, time/status and speed using the
;   original HUD font and sprites.
(define (draw-fight-hud! bank frame put! paint-sprite! paused?)
  (define h (fight-display-hud frame))
  (define p (fight-display-picture frame))
  (define font (bank-bytes bank 'hud_font))
  (define (cell code column color)
    (draw-glyph! put! font 8 code (* 8 (remainder column 40)) (* 8 (quotient column 40))
                 color #:replace? #t))
  (define (two-digits bcd column color)
    (cell (arithmetic-shift bcd -4) column color)
    (cell (bitwise-and bcd 15) (add1 column) color))
  (for ([points (in-list (fight-hud-points h))]
        [score (in-list (fight-hud-scores h))] [slot (in-naturals)])
    (define pip-origin (bank-u8 bank 'hud-columns (+ #x7d38 slot)))
    (for ([pip (in-range 6)])
      (cell #x0c (+ pip-origin pip)
            (bank-u8 bank 'pips (+ (if (< pip (s8 points)) #x7cc6 #x7cc9) slot))))
    (define column (bank-u8 bank 'hud-columns (+ #x7d3b slot)))
    (define color (bank-u8 bank 'hud-columns (+ #x7d41 slot)))
    (define seen? #f)
    (for ([digit (in-range 6)])
      (define nibble (bitwise-and (arithmetic-shift score (* -4 (- 5 digit))) 15))
      (when (positive? nibble) (set! seen? #t))
      (cell (if (or seen? (= digit 5)) nibble #x0a) (+ column digit) color)))
  (for ([slot (in-range 2)])
    (define active? (and (positive? (list-ref (fight-hud-humans h) slot))
                         (not (bitwise-bit-set? (list-ref (fight-hud-markers h) slot) 2))))
    (paint-sprite! (if active? (if (= slot 0) 'player-0 'player-1) 'player-2)
                   (if (= slot 0) 48 128) 0))
  (when (positive? (list-ref (fight-hud-humans h) 2))
    (if (bitwise-bit-set? (list-ref (fight-hud-markers h) 2) 2)
        (paint-sprite! 'player-2 208 0)
        (begin (cell #x20 26 5) (cell 3 27 5)))) ; P3 sits just after the blue pips.
  (cell #x1c 28 12)
  (cell #x26 29 12)
  (two-digits (fight-hud-round h) 68 12)
  (define demo? (andmap zero? (fight-hud-humans h)))
  (define bonus? (eq? (fight-hud-phase h) 'bonus))
  (define status (cond [paused? #"PAUSE"] [bonus? #"BONUS"] [demo? #"DEMO "] [else #"TIME="]))
  (define status-color
    (cond [paused? (if (bitwise-bit-set? (fight-hud-master h) 4) 5 15)]
          [bonus? 6]
          [demo? 3] [else 6]))
  (for ([c (in-bytes status)] [column (in-range 32 37)])
    (cell (if (= c 32) 10 (- c #x30)) column status-color))
  (define time (fight-hud-time h))
  (unless bonus?
    (two-digits time 38
                (if (and (not paused?) (eq? (fight-hud-phase h) 'fight) (< time 6))
                    (bank-u8 bank 'time-warning
                             (+ #x6bb8 (if (bitwise-bit-set? (fight-picture-counter p) 2) 1 0)))
                    6)))
  (paint-sprite! 'fixed-badge 256 10)
  (paint-sprite! (string->symbol (format "speed-~a" (fight-hud-speed h))) 288 10))

; draw-local-line! : fight-bank? (-> exact-integer? exact-integer? byte? void?) string? exact-integer?
;     -> void?
;   Centers a local message on a black backing rectangle using the HUD font and dedicated text color.
(define (draw-local-line! bank put! text y)
  (define width (* 8 (string-length text)))
  (define left (quotient (- 320 width) 2))
  (define font (bank-bytes bank 'hud_font))
  (for* ([x (in-range (- left 4) (+ left width 4))]
         [row (in-range (- y 2) (+ y 10))])
    (put! x row 0))
  (for ([c (in-string text)] [x (in-naturals)])
    (define code (if (char=? c #\space) #x0a (- (char->integer c) #x30)))
    (draw-glyph! put! font 8 code (+ left (* x 8)) y local-ink-index)))

; draw-scene-message! : fight-bank? fight-picture? (-> exact-integer? exact-integer? byte? void?) (->
;     symbol? exact-integer? exact-integer? void?) (-> byte? exact-integer? void?) -> void?
;   Draws a local multiplayer result or delegates an original message to the scripted message
;   renderer.
(define (draw-scene-message! bank picture put! paint-sprite! paint-speaker!)
  (define id (fight-picture-message picture))
  (cond
    [(local-result? id)
     (define leaders (local-result-leaders id))
     (draw-local-line! bank put! (if (null? (cdr leaders))
                                     (string-append (player-color (car leaders)) " WINS")
                                     "DRAW")
                       82)]
    [else (draw-retail-message! bank picture put! paint-sprite! paint-speaker!)]))

; draw-retail-message! : fight-bank? fight-picture? (-> exact-integer? exact-integer? byte? void?) (->
;     symbol? exact-integer? exact-integer? void?) (-> byte? exact-integer? void?) -> void?
;   Interprets an original message script, including ranked names, numbers and doubled text, and
;   paints its speaker and decorations.
(define (draw-retail-message! bank picture put! paint-sprite! paint-speaker!)
  (define id (fight-picture-message picture))
  (define speaker (fight-picture-speaker picture))
  (when (and id speaker)
    (define record (bank-bytes bank (string->symbol (format "message-~a" id))))
    (define width (+ 2 (bytes-ref record 0)))
    (define speaker-column (speaker-view-column speaker))
    (define left (message-left-column speaker-column width))
    (define x-border-left (+ (* 8 left) 7))
    (define x-border-right (* 8 (+ left width -1)))
    (for ([row (in-range 21)])
      (define y (+ 117 row))
      (put! x-border-left y 4)
      (put! x-border-right y 4)
      (unless (or (zero? row) (= row 20))
        (put! (sub1 x-border-left) y 4)
        (put! (add1 x-border-right) y 4))
      (for ([x (in-range (add1 x-border-left) x-border-right)]) (put! x y 4)))
    (paint-sprite! 'message-pointer (+ 6 (* 8 speaker-column)) 138)
    (define font (bank-bytes bank 'scene_font))
    (define names (bank-bytes bank 'message-names))
    (define color (bytes-ref record 1))
    (define new-column (+ left 1))
    (define line 0)
    (define column new-column)
    (define doubled? #f)
    (define saved-line 0)
    (define (emit code ink)
      (define offset (+ 2 (* line 4)))
      (define y (quotient (integer-bytes->integer (bank-bytes bank 'line_offsets)
                                                  #f #t offset (+ offset 2)) 160))
      (draw-glyph! put! font 5 (- code #x30) (* 8 column) y ink
                   #:scale-y (if doubled? 2 1))
      (set! column (add1 column)))
    (define (rank-name rank)
      (define slot (list-ref (fight-picture-standings picture) rank))
      (define offset (+ 6 (bytes-ref names (+ 3 slot))))
      (define ink (bytes-ref names (+ 21 slot)))
      (for ([i (in-range offset (+ offset (bytes-ref names slot)))])
        (emit (bytes-ref names i) ink)))
    (for ([at (in-range 3 (bytes-length record))]
          #:break (= (bytes-ref record at) #x9b))
      (define token (bytes-ref record at))
      (cond
        [(<= 1 token 9) (set! column (+ column token))]
        [(<= #x0a token #x0c) (rank-name (- token #x0a))]
        [(<= #x30 token #x5e) (emit token color)]
        [else
         (case token
           [(#x9a)
            (set! doubled? #t)
            (when (= at 3) (set! saved-line line) (set! line 3))]
           [(#x9c)
            (when (< line 3) (set! line (add1 line)) (set! column new-column))]
           [(#x9d)
            (define value (fight-picture-message-number picture))
            (define tens (arithmetic-shift value -4))
            (emit (if (zero? tens) #x40 (+ #x30 tens)) color)
            (emit (+ #x30 (bitwise-and value 15)) color)]
           [(#x9e)
            (set! doubled? #f)
            (when (= at 3) (set! line saved-line))])]))
    (paint-speaker! (speaker-view-pose speaker) (+ 20 (* 4 speaker-column)))
    (for ([mark (in-list (speaker-view-decorations speaker))])
      (define phase (car mark))
      (define x (- (* 2 (u8 (+ (* 4 speaker-column) 14 (cadr mark)))) 32))
      (define y (+ 140 (caddr mark)))
      (paint-sprite! (string->symbol (format "decoration-~a" phase)) x y))))

; draw-belt-message! : fight-bank? fight-display? (-> exact-integer? exact-integer? byte? void?) ->
;     void?
;   Draws all three local players' belt names or an original auxiliary belt message.
(define (draw-belt-message! bank frame put!)
  (define id (fight-picture-aux-id (fight-display-picture frame)))
  (cond
    [(eq? id 'local-belts)
     (for ([score (in-list (fight-hud-scores (fight-display-hud frame)))] [slot (in-naturals)])
       (define name (bytes->string/latin-1 (belt-name bank score)))
       (draw-local-line! bank put!
                         (string-append (player-color slot) " " (regexp-replace* #rx"<" name " "))
                         (+ 38 (* slot 14))))]
    [else (draw-retail-belt-message! bank frame put! id)]))

; draw-retail-belt-message! : fight-bank? fight-display? (-> exact-integer? exact-integer? byte?
;     void?) (or/c #f byte?) -> void?
;   Interprets an original auxiliary text script with cursor movement and score-derived belt-name
;   substitutions.
(define (draw-retail-belt-message! bank frame put! id)
  (when id
    (define script (bank-bytes bank (string->symbol (format "aux-~a" id))))
    (define color (bytes-ref script 0))
    (define x 0)
    (define y 121)
    (define font (bank-bytes bank 'scene_font))
    (define (emit code)
      (draw-glyph! put! font 5 (- code #x30) x y color #:outline? #t)
      (set! x (+ x 8)))
    (for ([i (in-range 1 (bytes-length script))] #:break (= (bytes-ref script i) #x9b))
      (define token (bytes-ref script i))
      (cond
        [(<= 0 token #x14) (set! x (+ x (* 8 token)))]
        [(= token #x20) (set! x (+ x 8))]
        [(= token #x9c) (set! x 0) (set! y (+ y 8))]
        [(memv token '(#x9f #xa0))
         (define total (list-ref (fight-hud-scores (fight-display-hud frame)) (- token #x9f)))
         (for ([c (in-bytes (belt-name bank total))]) (emit (if (= c #x3c) #x40 c)))]
        [(<= #x30 token #x5f) (emit token)]))))
