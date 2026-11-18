#lang racket/base

;;; Audio / Sample Bank
;; Load, verify and prepare original effect sample banks.

(require json racket/file racket/runtime-path)

(provide effect-ids pal-clock output-rate
         effect-period read-sample-bank signed8->signed16
         resample-pcm prepare-effect-bank)

; samples-dir : path?
;   Anchors the samples dir to this module, independent of the process working directory.
(define-runtime-path samples-dir "../assets/sounds/pcm")

; fight-samples-dir : path?
;   Anchors the fight samples dir to this module, independent of the process working directory.
(define-runtime-path fight-samples-dir "../assets/sounds/fight-pcm")

; effect-ids : list?
;   Holds effect ids for the operations in this module.
(define effect-ids '(#x03 #x0b #x0d #x0e #x0f #x11))

; fight-effect-ids : list?
;   Holds fight effect ids for the operations in this module.
(define fight-effect-ids
  (for/list ([id (in-range 18)] #:unless (memv id effect-ids)) id))

; pal-clock : exact-integer?
;   Defines pal clock in the representation used by this module.
(define pal-clock 3546895)

; output-rate : exact-integer?
;   Defines output rate in the representation used by this module.
(define output-rate 48000)

; effect-period : any/c any/c -> exact-integer?
;   Returns effect period for the supplied state or lookup arguments.
(define (effect-period spawned master-tick)
  (bitwise-and (+ 420 (* -2 spawned) (bitwise-and master-tick 7)) #xffff))

; read-bank : any/c any/c -> any/c
;   Reads bank for the supplied arguments.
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

; read-sample-bank : [#:fight? boolean?] -> any/c
;   Reads sample bank for the supplied arguments.
(define (read-sample-bank #:fight? [fight? #f])
  (define bonus (read-bank samples-dir effect-ids))
  (if fight?
      (for/fold ([out bonus]) ([(id sample) (in-hash (read-bank fight-samples-dir
                                                                fight-effect-ids))])
        (hash-set out id sample))
      bonus))

; bytes->hex : any/c -> any/c
;   Converts bytes to hex for this subsystem.
(define (bytes->hex data)
  (define digits "0123456789abcdef")
  (list->string
   (for*/list ([b (in-bytes data)] [n (in-list (list (quotient b 16) (remainder b 16)))])
     (string-ref digits n))))

; signed8->signed16 : any/c -> any/c
;   Converts signed8 to signed16 for this subsystem.
(define (signed8->signed16 samples)
  (define wide (make-bytes (* 2 (bytes-length samples))))
  (for ([b (in-bytes samples)] [i (in-naturals)])
    (integer->integer-bytes (* 256 (if (< b 128) b (- b 256)))
                            2 #t (system-big-endian?) wide (* 2 i)))
  wide)

; resample-pcm : any/c any/c any/c -> any/c
;   Returns resample pcm for the supplied state or lookup arguments.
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

; prepare-effect-bank : [#:fight? boolean?] -> any/c
;   Returns prepare effect bank for the supplied state or lookup arguments.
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
