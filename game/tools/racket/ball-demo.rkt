#lang racket

;;; Tools / Racket / Ball Trajectory Export

;; Runs the deterministic ball world without a window and writes its motion to CSV for plotting or
;; comparison. From the game directory, run racket tools/racket/ball-demo.rkt [ticks] [seed] and
;; redirect standard output to a file. Defaults are 800 services and seed 6536 ($1988).
;;
;; Each service advances the world once at 50 Hz, then emits one row per live ball. Rows contain the
;; service tick and seconds, slot, reconstructed display-pixel x/y, raw fixed-point velocities,
;; sprite variant, animation phase, flags and bounce count. Pixel coordinates are presentation
;; values; vx_raw and vy_raw retain the world's original arithmetic units.
;;
;; This script has no public library API. Its top-level loop stops at the requested limit or when the
;; world finishes, writes a header before the rows, and sends the final tick/spawn/finished/hit
;; summary to standard error so it does not corrupt the CSV stream.

(require "../../bonus/ball/world.rkt")

;; Usage:
;;   racket tools/racket/ball-demo.rkt [ticks=800] [random-seed=6536] > trajectories.csv
;; All x/y output values are reconstructed original display pixel positions.

; argv : (vectorof string?)
;   Positional command-line arguments specifying tick limit and optional random seed.
(define argv (current-command-line-arguments))

; ticks : exact-nonnegative-integer?
;   Number of ball-world services to simulate, defaulting to 800.
(define ticks (if (positive? (vector-length argv))
                  (or (string->number (vector-ref argv 0)) 800)
                  800))

; seed : exact-integer?
;   Deterministic spawn seed from the second argument, defaulting to $1988.
(define seed (if (> (vector-length argv) 1)
                 (or (string->number (vector-ref argv 1)) #x1988)
                 #x1988))

; w : world?
;   Ball simulation whose spawns and motion are printed by this command-line demo.
(define w (make-world #:seed seed))
(displayln "tick,time_seconds,slot,x,y,vx_raw,vy_raw,sprite,phase,flags,bounces")
(for ([n (in-range ticks)] #:break (world-finished? w))
  (world-step! w)
  (for ([b (in-list (world-snapshot w))])
    (printf "~a,~a,~a,~a,~a,~a,~a,~a,~a,~a,~a\n"
            (world-frame w)
            (/ (world-frame w) PAL-HZ)
            (hash-ref b 'slot) (hash-ref b 'x) (hash-ref b 'y)
            (hash-ref b 'vx-raw) (hash-ref b 'vy-raw)
            (hash-ref b 'sprite) (hash-ref b 'phase)
            (hash-ref b 'flags) (hash-ref b 'bounces))))

(fprintf (current-error-port)
         "ticks=~a, spawned=~a, finished=~a, hit=~a\n"
         (world-frame w) (world-spawned w)
         (world-finished? w) (world-hit? w))
