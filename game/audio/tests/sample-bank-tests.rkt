#lang racket/base

;;; Audio / Effect Conversion and Resampling Tests

;; Checks the original effect ranges and the PCM conversion boundary used before playback. Known
;; signed samples verify eight-to-sixteen-bit expansion, gain scaling, stereo duplication and padding
;; of a final output block.
;;
;; The ordinary tests are device-free. Native cases check fractional Paula source rates and the
;; final frame count after draining libsoxr, and read back a libao WAV containing a short tail.
;;
;; Run with raco test for the default checks; the native smoke workflow enables the optional
;; resampling path with the game's audio dependencies.

(require rackunit racket/file "../sample-bank.rkt" "../pcm-backend.rkt")

(test-case "the bank contains the six programmed hardware ranges"
  (define bank (read-sample-bank))
  (check-equal? (sort (hash-keys bank) <) effect-ids)
  (check-equal? (map (lambda (id) (bytes-length (hash-ref bank id))) effect-ids)
                '(3864 2716 6064 5148 6032 2256)))

; signed-samples : bytes? -> (listof (integer-in -32768 32767))
;   Decodes native-endian sixteen-bit PCM into a list of signed sample values.
(define (signed-samples data)
  (for/list ([i (in-range 0 (bytes-length data) 2)])
    (integer-bytes->integer data #t (system-big-endian?) i (+ i 2))))

(test-case "signed expansion and a final stereo block with separate gain"
  (define data (signed8->signed16 (bytes 128 255 0 1 127)))
  (check-equal? (signed-samples data) '(-32768 -256 0 256 32512))
  (check-equal? (signed-samples (scale-pcm-block data 3 4 2 1/4))
                '(64 64 8128 8128))
  (check-equal? (signed-samples (scale-pcm-block data 3 4 2 1/4 #:pad? #t))
                '(64 64 8128 8128 0 0 0 0)))

;; Exercise both installed native libraries without requiring a physical audio output.
(when (getenv "IKPLUS_TEST_NATIVE_AUDIO")
  (test-case "fractional Paula rates and drained soxr durations"
    (define impulse (make-bytes 400))
    (integer->integer-bytes 16384 2 #t (system-big-endian?) impulse 200)
    (define ratio (/ output-rate (/ pal-clock 423)))
    (define rendered (signed-samples (resample-pcm impulse (/ pal-clock 423))))
    (define maximum (apply max rendered))
    (define peak (for/first ([s (in-list rendered)] [i (in-naturals)] #:when (= s
                                                                                maximum)) i))
    (check-true (> maximum 9000))
    (check-true (<= (abs (- peak (round (* 100 ratio)))) 1))
    (define bank (read-sample-bank))
    (define prepared (prepare-effect-bank))
    (check-equal? (hash-count prepared) (* 6 136))
    (for* ([id (in-list effect-ids)] [period (in-range 292 428)])
      (define expected (round (/ (* (bytes-length (hash-ref bank id)) output-rate period)
                                 pal-clock)))
      (check-equal? (bytes-length (hash-ref prepared (cons id period))) (* 2 expected))))

  (test-case "libao writes a stereo WAV with a partial final block"
    (define directory (make-temporary-file "ikplus-wav-~a" 'directory))
    (dynamic-wind
      void
      (lambda ()
        (define path (build-path directory "native.wav"))
        (define stream (open-pcm-backend #:file path))
        (define full (make-bytes (* pcm-block-frames 4) 1))
        (define tail (make-bytes (* 97 4) 2))
        (dynamic-wind
          void
          (lambda ()
            (check-equal? (pcm-backend-channels stream) 2)
            ((pcm-backend-write! stream) full)
            ((pcm-backend-write! stream) tail))
          (pcm-backend-close! stream))
        (define wav (file->bytes path))
        (define samples (bytes-append full tail))
        (define sample-start (- (bytes-length wav) (bytes-length samples)))
        (check-equal? (subbytes wav 0 4) #"RIFF")
        (check-equal? (subbytes wav 8 12) #"WAVE")
        (check-equal? (integer-bytes->integer wav #f #f 4 8) (- (bytes-length wav) 8))
        (check-equal? (subbytes wav (- sample-start 8) (- sample-start 4)) #"data")
        (check-equal? (integer-bytes->integer wav #f #f (- sample-start 4) sample-start)
                      (bytes-length samples))
        (check-equal? (subbytes wav sample-start) samples))
      (lambda () (delete-directory/files directory)))))
