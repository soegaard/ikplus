#lang racket/base

(require skia racket/string "../game/players.rkt" "../input/players.rkt" "player-setup.rkt")

(provide draw-player-selector! draw-player-setup! draw-player-recovery!
         setup-clear-at recovery-seat-at draw-bonus-participant!)

(define (center draw text y)
  (draw text (quotient (- 320 (* 8 (string-length text))) 2) y))

(define (panel canvas y height draw)
  (with-skia ([background (make-paint #:color "#111822")])
    (draw-rect canvas 12 y 296 height background)
    (draw)))

(define (draw-player-selector! draw count pad-start? [pad-select? #f])
  (center draw (format "LEFT/RIGHT   ~a   ~a"
                       (if (= count 1) "1 PLAYER" (format "~a PLAYERS" count))
                       (if pad-start? "ENTER/START" "ENTER"))
          200)
  (center draw (if pad-select? "H/SELECT TOP 50   B BALLS   O BOMBS"
                   "H TOP 50   B BALLS   O BOMBS") 208))

(define (player-label slot)
  (format "P~a ~a" (add1 slot) (player-color slot)))

(define (row-top slot) (+ 76 (* slot 17)))

(define (setup-clear-at x y)
  (and (<= 249 x 298)
       (for/first ([slot (in-range 3)] #:when (<= (row-top slot) y (+ (row-top slot) 14))) slot)))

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

(define (short-source-name name)
  (define clean (string-trim (regexp-replace* #px"[^A-Z0-9 /+-]" (string-upcase name) " ")))
  (if (string=? clean "") "CONTROLLER" (substring clean 0 (min 17 (string-length clean)))))

(define (recovery-seat-at missing x y)
  (and (<= 16 x 304)
       (for/first ([slot (in-list missing)] #:when (<= (row-top slot) y (+ (row-top slot) 14))) slot)))

(define (draw-player-recovery! canvas draw missing selected keyboard-free?)
  (panel canvas 54 121
    (lambda ()
      (center draw "CONTROLLER LOST" 59)
      (with-skia ([highlight (make-paint #:color "#3C5068")])
        (for ([slot (in-list missing)])
          (define y (row-top slot))
          (when (= selected slot) (draw-rect canvas 16 y 288 14 highlight))
          (center draw (string-append (player-label slot) " DISCONNECTED") (+ y 2))))
      (center draw "START ON REPLACEMENT CONTROLLER" 130)
      (when keyboard-free? (center draw "ENTER JOIN WITH KEYBOARD" 143))
      (center draw (if (pair? (cdr missing)) "UP/DOWN SELECT   ESC TITLE" "ESC TITLE") 157))))

(define (draw-bonus-participant! canvas draw slot)
  (define text (string-append (player-label slot) " TURN"))
  (define width (* 8 (string-length text)))
  (with-skia ([background (make-paint #:color "#111822")])
    (draw-rect canvas (- (quotient (- 320 width) 2) 5) 29 (+ width 10) 13 background)
    (center draw text 31)))
