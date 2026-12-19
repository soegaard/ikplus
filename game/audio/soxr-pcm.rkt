#lang racket/base

;;; Audio / Mono PCM Resampling

;; Converts complete effect samples before playback. The one-shot libsoxr API drains the filter
;; with the same medium-quality, no-dither settings used for the game's existing effect bank.
;; sample-bank.rkt loads this binding lazily and adjusts the returned length to the nearest frame.
;; Input and output contain native-endian, signed 16-bit mono samples. Rates are frames per second
;; and may be fractional. resample-mono-s16 returns both the converted bytes and the frame count.

(require ffi/unsafe ffi/unsafe/define "native-library.rkt")

(provide resample-mono-s16)

; libsoxr : ffi-lib?
;   Loads the published native package or the system's ABI-0 library.
(define libsoxr (load-audio-library "libsoxr" "0" "libsoxr"))

(define-ffi-definer define-soxr libsoxr)

(define-cstruct _io-spec ([input-type _int] [output-type _int] [scale _double] [reserved _pointer]
                           [flags _ulong]))
;; input-type : exact-integer?
;;   C sample format enum for the input buffer.
;; output-type : exact-integer?
;;   C sample format enum for the output buffer.
;; scale : real?
;;   Linear gain applied during conversion.
;; reserved : (or/c #f cpointer?)
;;   Internal data initialized by libsoxr.
;; flags : exact-nonnegative-integer?
;;   IO option bits, including SOXR_NO_DITHER.

(define-cstruct _quality-spec ([precision _double] [phase _double] [passband _double]
                                [stopband _double] [reserved _pointer] [flags _ulong]))
;; precision : real?
;;   Number of bits of resampling precision.
;; phase : real?
;;   Filter phase response on libsoxr's 0 to 100 scale.
;; passband : real?
;;   End of the passband as a fraction of the smaller Nyquist frequency.
;; stopband : real?
;;   Beginning of the stopband in the same units as passband.
;; reserved : (or/c #f cpointer?)
;;   Internal data initialized by libsoxr.
;; flags : exact-nonnegative-integer?
;;   Filter option bits selected by the quality recipe.

(define-soxr soxr-io-spec (_fun _int _int -> _io-spec) #:c-id soxr_io_spec)
(define-soxr soxr-quality-spec (_fun _ulong _ulong -> _quality-spec) #:c-id soxr_quality_spec)
(define-soxr soxr-oneshot
  (_fun _double _double _uint _bytes _size (consumed : (_ptr o _size))
        _bytes _size (produced : (_ptr o _size))
        _io-spec-pointer _quality-spec-pointer _pointer
        -> (failure : _string/utf-8) -> (values failure consumed produced))
  #:c-id soxr_oneshot)

; resample-mono-s16 : bytes? (and/c real? positive?) (and/c real? positive?)
;     -> (values bytes? exact-nonnegative-integer?)
;   Drains a complete sample with SOXR_INT16_I, SOXR_MQ and SOXR_NO_DITHER.
(define (resample-mono-s16 samples input-rate output-rate)
  (unless (even? (bytes-length samples))
    (raise-argument-error 'resample-mono-s16 "bytes of complete 16-bit samples" samples))
  (define frames (quotient (bytes-length samples) 2))
  (define capacity (add1 (inexact->exact (ceiling (/ (* frames output-rate) input-rate)))))
  (define converted (make-bytes (* capacity 2)))
  (define io (soxr-io-spec 3 3))
  (define quality (soxr-quality-spec 2 0))
  (set-io-spec-flags! io 8)
  (define-values (failure consumed produced)
    (soxr-oneshot (exact->inexact input-rate) (exact->inexact output-rate) 1 samples frames
                  converted capacity io quality #f))
  (when failure (error 'resample-mono-s16 "~a" failure))
  (unless (= consumed frames)
    (error 'resample-mono-s16 "consumed ~a of ~a frames" consumed frames))
  (values (subbytes converted 0 (* produced 2)) produced))
