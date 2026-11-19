#lang racket/base

;;; Audio / Verified and Resampled Effects

;; Loads the extracted original sound effects and prepares every supported pitch variant before
;; real-time playback begins. Keeping decoding and resampling out of the worker's normal write loop
;; avoids a burst of computation at each collision.
;;
;; Source samples are signed eight-bit PCM verified against manifest IDs, lengths and hashes.
;; Playback periods represent Paula clock divisors, so pitch changes the effective source rate.
;; Prepared entries are mono native-endian signed-16-bit PCM at output-rate, keyed by effect ID and
;; period. The optional fight set extends the bonus-only sample collection.
;;
;; read-sample-bank validates the source bytes. effect-period implements the bonus spawn/tick pitch
;; rule. signed8->signed16 expands samples, resample-pcm uses libsoxr and normalizes the final frame
;; count, and prepare-effect-bank builds the playback lookup. pal-clock, output-rate and effect-ids
;; expose the shared timing and sample conventions.

(require json racket/file racket/runtime-path)

(provide effect-ids pal-clock output-rate
         effect-period read-sample-bank signed8->signed16
         resample-pcm prepare-effect-bank)

; samples-dir : path?
;   Packaged signed PCM samples and metadata for ball/shield effects.
(define-runtime-path samples-dir "../assets/sounds/pcm")

; fight-samples-dir : path?
;   Packaged PCM samples needed by fight effects beyond the ball/shield set.
(define-runtime-path fight-samples-dir "../assets/sounds/fight-pcm")

; effect-ids : (listof (integer-in 0 17))
;   Original sound IDs required by the ball and shield bonus.
(define effect-ids '(#x03 #x0b #x0d #x0e #x0f #x11))

; fight-effect-ids : (listof (integer-in 0 17))
;   Remaining IDs from the original eighteen-effect bank, loaded when fight sounds are requested.
(define fight-effect-ids
  (for/list ([id (in-range 18)] #:unless (memv id effect-ids)) id))

; pal-clock : exact-integer?
;   PAL Paula sample clock in hertz, used with a period register to derive playback rate.
(define pal-clock 3546895)

; output-rate : exact-integer?
;   PCM output sample rate in frames per second.
(define output-rate 48000)

; effect-period : exact-nonnegative-integer? exact-nonnegative-integer? -> (integer-in 0 #xffff)
;   Computes the original bonus pitch period from spawned-object count and the low three master-tick
;   bits.
(define (effect-period spawned master-tick)
  (bitwise-and (+ 420 (* -2 spawned) (bitwise-and master-tick 7)) #xffff))

; read-bank : path-string? (listof (integer-in 0 17)) -> (hash/c (integer-in 0 17) bytes?)
;   Loads signed eight-bit effect samples and verifies their IDs, lengths and hashes against the
;   manifest.
(define (read-bank directory ids)
  (define manifest
    (call-with-input-file (build-path directory "manifest.json") read-json))
  (unless (and (equal? (hash-ref manifest 'schema_version #f) 1)
               (equal? (hash-ref manifest 'encoding #f) "signed 8-bit mono PCM"))
    (error 'read-sample-bank "unsupported sound manifest"))
  (define bank
    (for/fold ([bank (hash)]) ([sample (in-list (hash-ref manifest 'effects))])
      (define id (hash-ref sample 'id))
      (unless (and (memv id ids) (not (hash-has-key? bank id)))
        (error 'read-sample-bank "unexpected or duplicate effect ID ~a" id))
      (define samples (file->bytes (build-path directory (hash-ref sample 'file))))
      (unless (and (= (bytes-length samples) (hash-ref sample 'programmed_bytes))
                   (equal? (bytes->hex (sha256-bytes samples))
                           (hash-ref sample 'programmed_sha256)))
        (error 'read-sample-bank "effect ~a does not match the sample manifest" id))
      (hash-set bank id samples)))
  (unless (= (hash-count bank) (length ids))
    (error 'read-sample-bank "missing effects in ~a" directory))
  bank)

; read-sample-bank : [#:fight? boolean?] -> (hash/c (integer-in 0 17) bytes?)
;   Loads the bonus sample set, optionally adding the remaining fight effects.
(define (read-sample-bank #:fight? [fight? #f])
  (define bonus (read-bank samples-dir effect-ids))
  (if fight?
      (for/fold ([out bonus]) ([(id sample) (in-hash (read-bank fight-samples-dir
                                                                fight-effect-ids))])
        (hash-set out id sample))
      bonus))

; bytes->hex : bytes? -> string?
;   Encodes each input byte as two lowercase hexadecimal digits, preserving leading zeroes.
(define (bytes->hex data)
  (define digits "0123456789abcdef")
  (list->string
   (for*/list ([b (in-bytes data)] [n (in-list (list (quotient b 16) (remainder b 16)))])
     (string-ref digits n))))

; signed8->signed16 : bytes? -> bytes?
;   Expands signed eight-bit PCM to native-endian signed 16-bit PCM by multiplying each sample by 256.
(define (signed8->signed16 samples)
  (define wide (make-bytes (* 2 (bytes-length samples))))
  (for ([b (in-bytes samples)] [i (in-naturals)])
    (integer->integer-bytes (* 256 (if (< b 128) b (- b 256)))
                            2 #t (system-big-endian?) wide (* 2 i)))
  wide)

; resample-pcm : (-> bytes? (and/c real? positive?) (and/c real? positive?) exact-positive-integer?
;     #:input-format symbol? #:output-format symbol? #:quality symbol? #:no-dither? boolean? (values
;     bytes? exact-nonnegative-integer?)) bytes? (and/c real? positive?) -> bytes?
;   Converts mono signed sixteen-bit PCM to the output rate with libsoxr and normalizes its length to
;   the expected frame count.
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

; prepare-effect-bank : [#:fight? boolean?] -> (hash/c (cons/c (integer-in 0 17) (integer-in 292 427))
;     bytes?)
;   Precomputes output-rate PCM for each supported sound ID and pitch period so playback needs no
;   resampling.
(define (prepare-effect-bank #:fight? [fight? #f])
  (define resample-bytes (dynamic-require 'racket-audio/resampler 'resample-bytes))
  (define signed
    (for/hash ([(id data) (in-hash (read-sample-bank #:fight? fight?))])
      (values id (signed8->signed16 data))))
  (define (periods id)
    (if (memv id effect-ids) (in-range 292 428) (in-range 314 393)))
  (for*/hash ([(id samples) (in-hash signed)] [period (periods id)])
    (values (cons id period)
            (resample-pcm resample-bytes samples (/ pal-clock period)))))
