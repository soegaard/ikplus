#lang racket/base

(require "music-bank.rkt" "sample-bank.rkt")

(provide make-paula-voice paula-write! paula-start! paula-stop!
         paula-frame paula-voice-active? paula-voice-volume)

;; Programmed location/length are reloaded only after the currently playing
;; span ends. Period and volume writes take effect without resetting phase.
(struct paula-voice (bank [address #:mutable] [length #:mutable]
                          [period #:mutable] [volume #:mutable]
                          [active? #:mutable] [cursor #:mutable]
                          [end #:mutable] [current #:mutable]
                          [countdown #:mutable]) #:transparent)

(define (make-paula-voice bank)
  (paula-voice bank 0 0 428 0 #f 0 0 0 0))

(define (paula-write! ch register value)
  (case register
    [(address) (set-paula-voice-address! ch (bitwise-and value (bitwise-not 1)))]
    [(length) (set-paula-voice-length! ch value)]
    [(period) (set-paula-voice-period! ch (max 1 value))]
    [(volume) (set-paula-voice-volume! ch (if (bitwise-bit-set? value 6)
                                              64 (bitwise-and value 63)))]
    [else (error 'paula-write! "unknown register ~a" register)]))

(define (fetch! ch)
  (when (>= (paula-voice-cursor ch) (paula-voice-end ch))
    (define start (paula-voice-address ch))
    (define size (* 2 (paula-voice-length ch)))
    (when (zero? size) (error 'fetch! "zero-length music sample"))
    (set-paula-voice-cursor! ch start)
    (set-paula-voice-end! ch (+ start size)))
  (define raw (music-byte (paula-voice-bank ch) (paula-voice-cursor ch)))
  (set-paula-voice-current! ch (if (< raw 128) raw (- raw 256)))
  (set-paula-voice-cursor! ch (add1 (paula-voice-cursor ch)))
  (set-paula-voice-countdown! ch (* (paula-voice-period ch) output-rate)))

(define (paula-start! ch)
  (unless (paula-voice-active? ch)
    (set-paula-voice-active?! ch #t)
    (set-paula-voice-cursor! ch 0)
    (set-paula-voice-end! ch 0)
    (fetch! ch)))

(define (paula-stop! ch)
  (set-paula-voice-active?! ch #f)
  (set-paula-voice-current! ch 0)
  (set-paula-voice-countdown! ch 0))

(define (paula-frame ch)
  (if (or (not (paula-voice-active? ch)) (zero? (paula-voice-volume ch)))
      (begin
        ;; Volume zero still lets DMA advance. Only an inactive voice stops.
        (if (paula-voice-active? ch) (advance-frame! ch #f) 0))
      (advance-frame! ch #t)))

(define (advance-frame! ch audible?)
  (let loop ([remaining pal-clock] [area 0])
    (if (zero? remaining)
        (if audible?
            (quotient (* 4 (paula-voice-volume ch) area) pal-clock)
            0)
        (let* ([span (min remaining (paula-voice-countdown ch))]
               [new-area (+ area (* span (paula-voice-current ch)))])
          (set-paula-voice-countdown! ch (- (paula-voice-countdown ch) span))
          (when (zero? (paula-voice-countdown ch)) (fetch! ch))
          (loop (- remaining span) new-area)))))
