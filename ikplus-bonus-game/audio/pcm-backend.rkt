#lang racket/base

(require "sample-bank.rkt")

(provide (struct-out pcm-backend) open-pcm-backend pcm-block-frames
         pcm-block-ms scale-pcm-block)

(struct pcm-backend (write! close! driver channels prime-ms) #:transparent)
(define pcm-block-ms 10)
(define pcm-block-frames (quotient (* output-rate pcm-block-ms) 1000))

(define (open-pcm-backend #:file [file #f])
  (define open (dynamic-require 'racket-audio/libao 'ao-open-pcm))
  (define write! (dynamic-require 'racket-audio/libao 'ao-write-pcm!))
  (define close! (dynamic-require 'racket-audio/libao 'ao-close-pcm!))
  (define get-driver (dynamic-require 'racket-audio/libao 'ao-pcm-driver))
  (define prime-ms (dynamic-require 'racket-audio/libao 'ao-pcm-prime-ms))
  (define mono (open output-rate 1 #:file file))
  (define channels (if mono 1 2))
  (define device (or mono (and (not file) (open output-rate 2))))
  (unless device (error 'open-pcm-backend "could not open the audio device"))
  (pcm-backend (lambda (data) (write! device data))
               (lambda () (close! device))
               (get-driver device) channels (prime-ms device)))

;; Copy up to one mono block, applying gain and duplicating frames for stereo.
;; Playback counts complete frames. The live stream can pad its final block.
(define (scale-pcm-block source start frames channels gain #:pad? [pad? #f])
  (define actual (min frames (- (quotient (bytes-length source) 2) start)))
  (define data (make-bytes (* 2 channels (if pad? frames actual))))
  (define big? (system-big-endian?))
  (for ([index (in-range actual)])
    (define i (* 2 (+ start index)))
    (define sample (* gain (integer-bytes->integer source #t big? i (+ i 2))))
    (define value (inexact->exact (round sample)))
    (for ([channel (in-range channels)])
      (integer->integer-bytes value 2 #t big? data (* 2 (+ (* index channels) channel)))))
  data)
