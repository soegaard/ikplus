#lang racket/base

(require json racket/file racket/runtime-path)

(provide effect-ids pal-clock output-rate
         effect-period read-sample-bank signed8->signed16
         resample-pcm prepare-effect-bank)

(define-runtime-path samples-dir "../assets/sounds/pcm")
(define effect-ids '(#x03 #x0b #x0d #x0e #x0f #x11))
(define pal-clock 3546895)
(define output-rate 48000)

(define (effect-period spawned master-tick)
  (bitwise-and (+ 420 (* -2 spawned) (bitwise-and master-tick 7)) #xffff))

(define (read-sample-bank)
  (define manifest
    (call-with-input-file (build-path samples-dir "manifest.json") read-json))
  (unless (and (equal? (hash-ref manifest 'schema_version #f) 1)
               (equal? (hash-ref manifest 'encoding #f) "signed 8-bit mono PCM"))
    (error 'read-sample-bank "unsupported sound manifest"))
  (define bank
    (for/fold ([bank (hash)]) ([sample (in-list (hash-ref manifest 'effects))])
      (define id (hash-ref sample 'id))
      (unless (and (memv id effect-ids) (not (hash-has-key? bank id)))
        (error 'read-sample-bank "unexpected or duplicate effect ID ~a" id))
      (define samples (file->bytes (build-path samples-dir (hash-ref sample 'file))))
      (unless (and (= (bytes-length samples) (hash-ref sample 'programmed_bytes))
                   (equal? (bytes->hex (sha256-bytes samples))
                           (hash-ref sample 'programmed_sha256)))
        (error 'read-sample-bank "effect ~a does not match the sample manifest" id))
      (hash-set bank id samples)))
  (unless (= (hash-count bank) (length effect-ids))
    (error 'read-sample-bank "missing bonus effects"))
  bank)

(define (bytes->hex data)
  (define digits "0123456789abcdef")
  (list->string
   (for*/list ([b (in-bytes data)] [n (in-list (list (quotient b 16) (remainder b 16)))])
     (string-ref digits n))))

(define (signed8->signed16 samples)
  (define wide (make-bytes (* 2 (bytes-length samples))))
  (for ([b (in-bytes samples)] [i (in-naturals)])
    (integer->integer-bytes (* 256 (if (< b 128) b (- b 256)))
                            2 #t (system-big-endian?) wide (* 2 i)))
  wide)

(define (resample-pcm resample-bytes samples input-rate)
  (define frames (inexact->exact (round (/ (* (quotient (bytes-length samples) 2)
                                             output-rate)
                                          input-rate))))
  (define-values (converted reported-frames)
    (resample-bytes samples (exact->inexact input-rate) output-rate 1
                    #:input-format 's16 #:output-format 's16
                    #:quality 'mq #:no-dither? #t))
  (unless (and (= (bytes-length converted) (* 2 reported-frames))
               (<= (abs (- frames reported-frames)) 1))
    (error 'resample-pcm "libsoxr returned ~a frames, expected ~a" reported-frames frames))
  (cond [(< reported-frames frames) (bytes-append converted (make-bytes 2))]
        [(> reported-frames frames) (subbytes converted 0 (* 2 frames))]
        [else converted]))

(define (prepare-effect-bank)
  (define resample-bytes (dynamic-require 'racket-audio/resampler 'resample-bytes))
  (define signed
    (for/hash ([(id data) (in-hash (read-sample-bank))])
      (values id (signed8->signed16 data))))
  (for*/hash ([(id samples) (in-hash signed)] [period (in-range 292 428)])
    (values (cons id period)
            (resample-pcm resample-bytes samples (/ pal-clock period)))))
