#lang racket/base

;;; Title / Player Assignment and Recovery Panels

;; Draws the local player-count selector, device assignments and missing-controller recovery prompts
;; over the game's logical canvas. It shares the white/red/blue slot convention with player-setup and
;; the input assignment layer.
;;
;; Panels use native 320-pixel screen coordinates and fixed-width text. Source labels are normalized
;; and shortened to the supported font, while row geometry is shared with pointer hit tests. Recovery
;; highlights the selected missing slot; bonus presentation can identify whose turn is active.
;;
;; draw-player-selector!, draw-player-setup! and draw-player-recovery! paint the corresponding model
;; views. setup-clear-at and recovery-seat-at convert logical mouse coordinates into row/slot
;; selections. draw-bonus-participant! adds a centered turn label without changing assignment or
;; campaign state.

(require skia racket/string "../game/players.rkt" "../input/players.rkt" "player-setup.rkt")

(provide draw-player-selector! draw-player-setup! draw-player-recovery!
         setup-clear-at recovery-seat-at draw-bonus-participant!)

; center : (-> string? exact-integer? exact-integer? void?) string? exact-integer? -> void?
;   Draws fixed-width eight-pixel text centered within the 320-pixel screen.
(define (center draw text y)
  (draw text (quotient (- 320 (* 8 (string-length text))) 2) y))

; panel : canvas? real? real? (-> void?) -> void?
;   Paints a dark inset panel and invokes its content-drawing callback.
(define (panel canvas y height draw)
  (with-skia ([background (make-paint #:color "#111822")])
    (draw-rect! canvas 12 y 296 height background)
    (draw)))

; draw-player-selector! : (-> string? exact-integer? exact-integer? void?) (integer-in 1 3) boolean?
;     [boolean?] -> void?
;   Shows the selected human count and available keyboard/controller shortcuts below the title.
(define (draw-player-selector! draw count pad-start? [pad-select? #f])
  (center draw (format "LEFT/RIGHT   ~a   ~a"
                       (if (= count 1) "1 PLAYER" (format "~a PLAYERS" count))
                       (if pad-start? "ENTER/START" "ENTER"))
          200)
  (center draw (if pad-select? "H/SELECT TOP 50   B BALLS   O BOMBS"
                   "H TOP 50   B BALLS   O BOMBS") 208))

; player-label : (integer-in 0 2) -> string?
;   Combines a one-based player number with its white, red or blue fighter label.
(define (player-label slot)
  (format "P~a ~a" (add1 slot) (player-color slot)))

; row-top : (integer-in 0 2) -> exact-integer?
;   Returns the screen Y coordinate of a player's assignment or recovery row.
(define (row-top slot) (+ 76 (* slot 17)))

; setup-clear-at : real? real? -> (or/c #f (integer-in 0 2))
;   Hit-tests a native screen coordinate against the three assignment Clear buttons.
(define (setup-clear-at x y)
  (and (<= 249 x 298)
       (for/first ([slot (in-range 3)] #:when (<= (row-top slot) y (+ (row-top slot) 14))) slot)))

; draw-player-setup! : canvas? (-> string? exact-integer? exact-integer? void?) player-setup? (->
;     (or/c 'keyboard exact-positive-integer?) string?) symbol? -> void?
;   Draws input assignments and context-sensitive join/start guidance for the requested human count.
(define (draw-player-setup! canvas draw setup source-name pad-status)
  (define count (player-setup-count setup))
  (define sources (player-setup-sources setup))
  (panel canvas 54 121
         (lambda ()
           (center draw (format "~a PLAYERS" count) 59)
           (for ([source (in-vector sources)] [slot (in-naturals)])
             (define y (+ 2 (row-top slot)))
             (draw (player-label slot) 22 y)
             (draw (cond [source (short-source-name (source-name source))]
                         [(>= slot count) "COMPUTER"]
                         [else "PRESS A OR START"]) 105 y)
             (when source (draw "CLEAR" 253 y)))
           (center draw
                   (cond [(player-setup-ready? setup)
                          (if (source-slot sources 'keyboard) "ENTER/START PLAY" "START PLAY")]
                         [(eq? pad-status 'off) "CONTROLLERS OFF"]
                         [(eq? pad-status 'unavailable) "SDL CONTROLLERS UNAVAILABLE"]
                         [(not (source-slot sources 'keyboard)) "ENTER JOIN WITH KEYBOARD"]
                         [(eq? pad-status 'connected) "PRESS A OR START TO JOIN"]
                         [else "CONNECT A SUPPORTED CONTROLLER"])
                   135)
           (center draw "ESC BACK" 154))))

; short-source-name : string? -> string?
;   Uppercases and limits a device name to seventeen supported font characters, using CONTROLLER if
;   none remain.
(define (short-source-name name)
  (define clean (string-trim (regexp-replace* #px"[^A-Z0-9 /+-]" (string-upcase name) " ")))
  (if (string=? clean "") "CONTROLLER" (substring clean 0 (min 17 (string-length clean)))))

; recovery-seat-at : (listof (integer-in 0 2)) real? real? -> (or/c #f (integer-in 0 2))
;   Hit-tests a native screen coordinate against the disconnected-player rows.
(define (recovery-seat-at missing x y)
  (and (<= 16 x 304)
       (for/first ([slot (in-list missing)] #:when (<= (row-top slot) y (+ (row-top slot)
                                                                           14))) slot)))

; draw-player-recovery! : canvas? (-> string? exact-integer? exact-integer? void?) (listof (integer-in
;     0 2)) (integer-in 0 2) boolean? -> void?
;   Shows missing devices, highlights the selected replacement slot and lists rejoin controls.
(define (draw-player-recovery! canvas draw missing selected keyboard-free?)
  (panel canvas 54 121
         (lambda ()
           (center draw "CONTROLLER LOST" 59)
           (with-skia ([highlight (make-paint #:color "#3C5068")])
             (for ([slot (in-list missing)])
               (define y (row-top slot))
               (when (= selected slot) (draw-rect! canvas 16 y 288 14 highlight))
               (center draw (string-append (player-label slot) " DISCONNECTED") (+ y 2))))
           (center draw "START ON REPLACEMENT CONTROLLER" 130)
           (when keyboard-free? (center draw "ENTER JOIN WITH KEYBOARD" 143))
           (center draw (if (pair? (cdr missing)) "UP/DOWN SELECT   ESC TITLE" "ESC TITLE") 157))))

; draw-bonus-participant! : canvas? (-> string? exact-integer? exact-integer? void?) (integer-in 0 2)
;     -> void?
;   Draws a centered turn label identifying the active human bonus participant.
(define (draw-bonus-participant! canvas draw slot)
  (define text (string-append (player-label slot) " TURN"))
  (define width (* 8 (string-length text)))
  (with-skia ([background (make-paint #:color "#111822")])
    (draw-rect! canvas (- (quotient (- 320 width) 2) 5) 29 (+ width 10) 13 background)
    (center draw text 31)))
