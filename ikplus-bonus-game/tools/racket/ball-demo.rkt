#lang racket

;;; Tools / Racket / Ball Demo
;; Command-line demonstration of deterministic ball motion.
(require "../../bonus/ball/world.rkt")

;; Usage:
;;   racket demo.rkt [ticks=800] [random-seed=6536] > trajectories.csv
;; All x/y output values are reconstructed original display pixel positions.

; argv : any/c
;   Positional command-line arguments specifying tick limit and optional random seed.
(define argv (current-command-line-arguments))

; ticks : any/c
;   Number of ball-world services to simulate, defaulting to 800.
(define ticks (if (positive? (vector-length argv))
                  (or (string->number (vector-ref argv 0)) 800)
                  800))

; seed : any/c
;   Deterministic spawn seed from the second argument, defaulting to $1988.
(define seed (if (> (vector-length argv) 1)
                 (or (string->number (vector-ref argv 1)) #x1988)
                 #x1988))

; w : any/c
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
