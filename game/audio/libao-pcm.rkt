#lang racket/base

;;; Audio / Direct libao PCM

;; Opens a libao device for the audio place, which already schedules the PCM blocks. The native
;; library comes from the platform audio package or the operating system. pcm-backend.rkt loads
;; this module on first use so muted gameplay and model tests do not load a sound driver.
;;
;; libao-pcm owns one device and a reusable nonmoving C transfer buffer. Each write submits
;; complete interleaved frames of native-endian signed 16-bit samples. Core Audio's buffer_time
;; option sets the reserve that the worker primes at startup. Other drivers use their normal
;; buffering. The WAV driver uses the same write and close calls as live output.
;;
;; open-libao-pcm returns #f if a driver rejects the channel format. libao-pcm-write! may block
;; until the device accepts the block. libao-pcm-close! releases the device and is idempotent.

(require ffi/unsafe
         ffi/unsafe/atomic
         ffi/unsafe/define
         ffi/unsafe/global
         "native-library.rkt")

(provide open-libao-pcm libao-pcm-write! libao-pcm-close! libao-pcm-driver libao-pcm-prime-ms)

;;; Native bindings

; libao : ffi-lib?
;   Loads the Windows bundle's DLL or the version-4 Unix library.
(define libao (load-audio-library "libao" "4" "libao-1.2.2"))

(define-ffi-definer define-libao libao)

; _device : ctype?
;   Represents a nullable handle returned by a libao stream open call.
(define _device (_cpointer/null 'ikplus-libao-device))

; _option : ctype?
;   Represents a nullable libao driver-option list.
(define _option (_cpointer/null 'ikplus-libao-option))

(define-cstruct _sample-format ([bits _int] [rate _int] [channels _int] [byte-format _int]
                                [matrix _pointer]))
;; bits : exact-positive-integer?
;;   Bits in each signed PCM sample.
;; rate : exact-positive-integer?
;;   Number of output frames per second.
;; channels : (or/c 1 2)
;;   Number of interleaved samples per frame.
;; byte-format : exact-integer?
;;   libao's byte-order flag, set to AO_FMT_NATIVE for the worker's PCM.
;; matrix : (or/c #f cpointer?)
;;   Optional C string giving the channel layout, or #f for the driver default.

(define-libao ao-initialize (_fun -> _void) #:c-id ao_initialize)
(define-libao ao-default-driver-id (_fun -> _int) #:c-id ao_default_driver_id)
(define-libao ao-driver-id (_fun _string/utf-8 -> _int) #:c-id ao_driver_id)
(define-libao ao-open-live (_fun _int _sample-format-pointer _option -> _device)
  #:c-id ao_open_live)
(define-libao ao-open-file (_fun _int _string/utf-8 _int _sample-format-pointer _option -> _device)
  #:c-id ao_open_file)
(define-libao ao-append-option
  (_fun (options : (_ptr io _option)) _string/utf-8 _string/utf-8
        -> (ok : _int) -> (values ok options))
  #:c-id ao_append_option)
(define-libao ao-free-options (_fun _option -> _void) #:c-id ao_free_options)
(define-libao ao-play (_fun #:blocking? #t _device _pointer _uint32 -> _int) #:c-id ao_play)
(define-libao ao-close (_fun #:blocking? #t _device -> _int) #:c-id ao_close)

; initialize-libao! : -> void?
;   Loads the native driver table once. Devices close independently of the process-wide table.
(define (initialize-libao!)
  (define marker (get-ffi-obj "ao_initialize" libao _fpointer))
  (call-as-atomic
   (lambda ()
     (unless (register-process-global #"ikplus-libao-initializing" marker)
       (ao-initialize)
       (register-process-global #"ikplus-libao-ready" marker))))
  (define deadline (+ (current-inexact-monotonic-milliseconds) 5000))
  (let wait-for-driver-table ()
    (unless (register-process-global #"ikplus-libao-ready" #f)
      (when (>= (current-inexact-monotonic-milliseconds) deadline)
        (error 'open-libao-pcm "libao driver initialization did not finish"))
      (sleep 0.001)
      (wait-for-driver-table))))

;; Keep the driver table for the life of the process. A worker closing its own device must not
;; unload the drivers underneath another audio place.
(initialize-libao!)

;;; PCM device

(struct libao-pcm ([device #:mutable] driver channels prime-ms [buffer #:mutable]
                   [capacity #:mutable]))
;; device : (or/c #f cpointer?)
;;   Native libao handle, cleared when the stream closes.
;; driver : (or/c 'wav 'macosx 'default)
;;   Output driver category used by the audio clock and file probe.
;; channels : (or/c 1 2)
;;   Samples in each output frame.
;; prime-ms : exact-nonnegative-integer?
;;   Initial Core Audio reserve in milliseconds, or zero for other drivers.
;; buffer : (or/c #f cpointer?)
;;   Nonmoving PCM transfer storage retained across writes.
;; capacity : exact-nonnegative-integer?
;;   Number of bytes available in the transfer storage.

; open-libao-pcm : exact-positive-integer? (or/c 1 2) (or/c #f path-string?)
;     (integer-in 100 1000) -> (or/c #f libao-pcm?)
;   Opens one stream at the requested frame rate, using a WAV file when a path is supplied.
(define (open-libao-pcm rate channels file buffer-ms)
  (unless (and (exact-integer? buffer-ms) (<= 100 buffer-ms 1000))
    (raise-argument-error 'open-libao-pcm "(integer-in 100 1000)" buffer-ms))
  (define driver-id (if file (ao-driver-id "wav") (ao-default-driver-id)))
  (when (negative? driver-id)
    (error 'open-libao-pcm "no libao ~a driver is available" (if file "WAV" "default output")))
  (define driver (cond [file 'wav]
                       [(= driver-id (ao-driver-id "macosx")) 'macosx]
                       [else 'default]))
  (define prime-ms (if (eq? driver 'macosx) buffer-ms 0))
  ;; AO_FMT_NATIVE is 4. A null channel matrix lets libao choose the normal mono/stereo layout.
  (define format (make-sample-format 16 rate channels 4 #f))
  (define options #f)
  (define device
    (dynamic-wind
      void
      (lambda ()
        (when (positive? prime-ms)
          (define-values (ok option-list)
            (ao-append-option #f "buffer_time" (number->string prime-ms)))
          (set! options option-list)
          (when (zero? ok)
            (error 'open-libao-pcm "could not set the Core Audio buffer size")))
        (if file
            (ao-open-file driver-id (path->string (path->complete-path file)) 0 format options)
            (ao-open-live driver-id format options)))
      (lambda () (when options (ao-free-options options)))))
  (and device (libao-pcm device driver channels prime-ms #f 0)))

; libao-pcm-write! : libao-pcm? bytes? -> void?
;   Copies complete frames into nonmoving storage before the blocking native write.
(define (libao-pcm-write! pcm samples)
  (define device (libao-pcm-device pcm))
  (unless device (error 'libao-pcm-write! "PCM device is closed"))
  (define size (bytes-length samples))
  (unless (and (zero? (remainder size (* 2 (libao-pcm-channels pcm)))) (<= size #xffffffff))
    (raise-argument-error 'libao-pcm-write! "at most 2^32-1 bytes of complete PCM frames" samples))
  (when (positive? size)
    (when (> size (libao-pcm-capacity pcm))
      (set-libao-pcm-buffer! pcm (malloc size 'atomic-interior))
      (set-libao-pcm-capacity! pcm size))
    (memcpy (libao-pcm-buffer pcm) samples size)
    (when (zero? (ao-play device (libao-pcm-buffer pcm) size))
      (error 'libao-pcm-write! "libao playback failed"))))

; libao-pcm-close! : libao-pcm? -> void?
;   Releases the device and drops the PCM transfer storage.
(define (libao-pcm-close! pcm)
  (define device (libao-pcm-device pcm))
  (when device
    (set-libao-pcm-device! pcm #f)
    (ao-close device)
    (set-libao-pcm-buffer! pcm #f)
    (set-libao-pcm-capacity! pcm 0)))
