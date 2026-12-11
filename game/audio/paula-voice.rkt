#lang racket/base

;;; Audio / Paula Sample Voice

;; Models one Amiga sample channel for original music and MOD playback. The voice reads signed
;; eight-bit samples from an addressed music-bank and produces samples at the game's output rate
;; without a native audio device.
;;
;; Programmed address and word length form the next DMA reload span; cursor/end describe the span
;; already playing. Changing reload registers therefore does not truncate the current attack. Period
;; sets source-byte duration, volume is 0..64, and a countdown retains phase between output frames.
;; Rendering integrates the held source sample over each output frame and continues DMA even at zero
;; volume.
;;
;; make-paula-voice creates an inactive channel. paula-write! programs registers, paula-start! starts
;; fetching, and paula-stop! silences DMA. paula-frame produces the next output sample; active/volume
;; accessors expose state to playback and tests.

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
;; bank : music-bank?
;;   Addressed sample memory read by this emulated audio channel.
;; address : exact-integer?
;;   Word-aligned reload address in bytes.
;; length : exact-integer?
;;   Reload length in 16-bit words.
;; period : exact-integer?
;;   Paula period register; controls the playback rate.
;; volume : exact-integer?
;;   Paula volume, from 0 through 64.
;; active? : boolean?
;;   Whether DMA playback is running.
;; cursor : exact-integer?
;;   Address of the next byte to fetch.
;; end : exact-integer?
;;   Exclusive end address of the currently playing sample span.
;; current : exact-integer?
;;   Current signed 8-bit sample value, from -128 through 127.
;; countdown : exact-integer?
;;   Remaining sample duration in clock/output-rate units.

; make-paula-voice : music-bank? -> paula-voice?
;   Creates an inactive sample voice with period 428 and zero volume.
(define (make-paula-voice bank)
  (paula-voice bank 0 0 428 0 #f 0 0 0 0))

; paula-write! : paula-voice? (or/c 'address 'length 'period 'volume) exact-nonnegative-integer? ->
;     void?
;   Writes a Paula-style register, preserving phase for period and volume changes.
(define (paula-write! ch register value)
  (case register
    [(address) (set-paula-voice-address! ch (bitwise-and value (bitwise-not 1)))]
    [(length) (set-paula-voice-length! ch value)]
    [(period) (set-paula-voice-period! ch (max 1 value))]
    [(volume) (set-paula-voice-volume! ch (if (bitwise-bit-set? value 6)
                                              64 (bitwise-and value 63)))]
    [else (error 'paula-write! "unknown register ~a" register)]))

; fetch! : paula-voice? -> void?
;   Reloads an exhausted segment if needed, fetches the next signed eight-bit sample and restarts its
;   period countdown.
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

; paula-start! : paula-voice? -> void?
;   Starts an inactive voice and fetches the first sample byte from its programmed span.
(define (paula-start! ch)
  (unless (paula-voice-active? ch)
    (set-paula-voice-active?! ch #t)
    (set-paula-voice-cursor! ch 0)
    (set-paula-voice-end! ch 0)
    (fetch! ch)))

; paula-stop! : paula-voice? -> void?
;   Disables the voice and clears its held sample and countdown.
(define (paula-stop! ch)
  (set-paula-voice-active?! ch #f)
  (set-paula-voice-current! ch 0)
  (set-paula-voice-countdown! ch 0))

; paula-frame : paula-voice? -> (integer-in -32768 32767)
;   Produces one output sample while advancing DMA even when the voice volume is zero.
(define (paula-frame ch)
  (if (or (not (paula-voice-active? ch)) (zero? (paula-voice-volume ch)))
      (begin
        ;; Volume zero still lets DMA advance. Only an inactive voice stops.
        (if (paula-voice-active? ch) (advance-frame! ch #f) 0))
      (advance-frame! ch #t)))

; advance-frame! : paula-voice? boolean? -> (integer-in -32768 32767)
;   Integrates the held Paula sample over one output frame and advances source-byte boundaries.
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
