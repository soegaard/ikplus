#lang racket/base

;;; Audio / racket-audio Output Adapter

;; Opens the native PCM sink and supplies the block-format operations needed by the audio worker.
;; Device-specific details stay here rather than in the sequencer or game model.
;;
;; pcm-backend packages write/close callbacks, driver identity, channel count and startup-buffer
;; duration. Output is native-endian signed 16-bit PCM at the shared output rate, preferably stereo
;; with mono fallback. pcm-block-ms and pcm-block-frames define the normal 10 ms submission unit.
;; File output receives a finalized WAV length on close because the underlying file sink can leave a
;; placeholder header.
;;
;; open-pcm-backend creates the racket-audio sink. scale-pcm-block copies a mono effect range,
;; applies gain, duplicates it for stereo when requested and optionally pads the final block. The
;; backend's close callback releases the device and finalizes file output.

(require racket/file "sample-bank.rkt")

(provide (struct-out pcm-backend) open-pcm-backend pcm-block-frames
         pcm-block-ms scale-pcm-block)

(struct pcm-backend (write! close! driver channels prime-ms) #:transparent)
;; write! : (-> bytes? any/c)
;;   Submits signed 16-bit PCM bytes to the output device.
;; close! : (-> any/c)
;;   Closes the device and finalizes any WAV output file.
;; driver : symbol?
;;   Selected libao driver, such as macosx, wav or default.
;; channels : (or/c 1 2)
;;   Number of interleaved PCM channels.
;; prime-ms : real?
;;   Device startup buffer duration in milliseconds; zero for unprimed output.

; pcm-block-ms : exact-integer?
;   Duration of one normal audio-worker output block in milliseconds.
(define pcm-block-ms 10)

; pcm-block-frames : exact-positive-integer?
;   Number of PCM frames in a ten-millisecond block at the configured output rate.
(define pcm-block-frames (quotient (* output-rate pcm-block-ms) 1000))

;; libao's file sink leaves a maximum-length WAV header on this host.
;; The PCM is complete, so set the actual RIFF/data lengths after close.

; finish-wave-file! : path-string? -> (or/c void? exact-nonnegative-integer?)
;   libao's file sink leaves a maximum-length WAV header on this host.
(define (finish-wave-file! path)
  (define length (file-size path))
  (define data-start
    (call-with-input-file path
      (lambda (in)
        (define header (read-bytes 12 in))
        (and (bytes? header) (= (bytes-length header) 12)
             (equal? (subbytes header 0 4) #"RIFF")
             (equal? (subbytes header 8 12) #"WAVE")
             (let loop ()
               (define tag (read-bytes 4 in))
               (define size (read-bytes 4 in))
               (cond
                 [(or (eof-object? tag) (eof-object? size)) #f]
                 [(equal? tag #"data") (file-position in)]
                 [else
                  (define next (+ (file-position in)
                                  (integer-bytes->integer size #f #f)
                                  (modulo (integer-bytes->integer size #f #f) 2)))
                  (and (<= next length)
                       (begin (file-position in next) (loop)))]))))))
  (when data-start
    (unless (< length (expt 2 32))
      (error 'finish-wave-file! "WAV exceeds the 4 GiB RIFF limit"))
    (call-with-output-file path #:exists 'update
      (lambda (out)
        (file-position out 4)
        (write-bytes (integer->integer-bytes (- length 8) 4 #f #f) out)
        (file-position out (- data-start 4))
        (write-bytes (integer->integer-bytes (- length data-start) 4 #f #f) out)))))

; open-pcm-backend : [#:file (or/c #f path-string?)] [#:buffer-ms exact-positive-integer?] ->
;     pcm-backend?
;   Opens a racket-audio PCM sink, preferring stereo and falling back to mono, with callbacks for
;   writing and closing it.
(define (open-pcm-backend #:file [file #f] #:buffer-ms [buffer-ms 100])
  (define open (dynamic-require 'racket-audio/libao 'ao-open-pcm))
  (define write! (dynamic-require 'racket-audio/libao 'ao-write-pcm!))
  (define close! (dynamic-require 'racket-audio/libao 'ao-close-pcm!))
  (define get-driver (dynamic-require 'racket-audio/libao 'ao-pcm-driver))
  (define prime-ms (dynamic-require 'racket-audio/libao 'ao-pcm-prime-ms))
  (define stereo (open output-rate 2 #:file file #:buffer-ms buffer-ms))
  (define channels (if stereo 2 1))
  (define device (or stereo (open output-rate 1 #:file file #:buffer-ms buffer-ms)))
  (unless device (error 'open-pcm-backend "could not open the audio device"))
  (pcm-backend (lambda (data) (write! device data))
               (lambda ()
                 (close! device)
                 (when file (finish-wave-file! file)))
               (get-driver device) channels (prime-ms device)))

;; Copy up to one mono block, applying gain and duplicating frames for stereo.
;; Playback counts complete frames. The live stream can pad its final block.

; scale-pcm-block : bytes? exact-nonnegative-integer? exact-nonnegative-integer? (or/c 1 2) (real-in 0
;     1) [#:pad? boolean?] -> bytes?
;   Copy up to one mono block, applying gain and duplicating frames for stereo.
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
