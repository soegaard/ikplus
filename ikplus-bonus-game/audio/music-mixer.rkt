#lang racket/base

;;; Audio / Music and Independent Effect Mixing

;; Combines four original IK+ or Christmas MOD music voices with a separate fifth effect voice.
;; Effects therefore do not steal the Amiga soundtrack's fourth music channel; both sources can
;; remain audible during gameplay.
;;
;; The mixer retains sequencer/Paula state, PCM frame clocks, an optional MOD playlist and a mono
;; signed-16-bit effect buffer/cursor. Original music service runs every 960 output frames at 48 kHz,
;; independent of the caller's block size. Music channels 0/3 go left and 1/2 go right; effects feed
;; both sides. Gains are applied before rounding and signed-16-bit clipping, with averaging for mono
;; output.
;;
;; make-music-mixer initializes playback. mixer-render returns any requested frame count, holding
;; cursors and emitting silence when paused. Effect start/clear operations replace only the effect
;; slot. Music enable/gain and Christmas setters control the score source; frame/cursor accessors and
;; optional solo/register tracing support diagnostics.

(require "mod-player.rkt" "music-bank.rkt" "music-sequencer.rkt" "paula-voice.rkt"
         "sample-bank.rkt")

(provide make-music-mixer music-mixer? mixer-render mixer-start-effect!
         mixer-clear-effect! mixer-effect-active? mixer-set-music-enabled!
         mixer-set-music-gain! mixer-set-paused! mixer-set-christmas! mixer-music-frame
         mixer-current-effect-cursor)

(struct music-mixer (bank player voices
                          [music-frame #:mutable] [next-service #:mutable]
                          christmas-mods [christmas-playlist #:mutable]
                          [effect #:mutable] [effect-cursor #:mutable]
                          [effect-volume #:mutable] [music-gain #:mutable]
                          [paused? #:mutable] solo trace) #:transparent)
;; bank : music-bank?
;;   Addressed sample and score data for the original IK+ soundtrack.
;; player : music-player?
;;   Original IK+ score sequencer, also holding the music-enabled setting.
;; voices : (vectorof paula-voice?)
;;   Four emulated Paula channels for the original soundtrack.
;; music-frame : exact-nonnegative-integer?
;;   Original soundtrack position in output PCM frames.
;; next-service : exact-nonnegative-integer?
;;   Output PCM frame at which the next 50 Hz score service is due.
;; christmas-mods : (listof mod-score?)
;;   Parsed seasonal tunes in playback order; empty when no playlist is loaded.
;; christmas-playlist : (or/c #f mod-playlist?)
;;   Active seasonal player; #f while the original soundtrack is selected.
;; effect : (or/c #f bytes?)
;;   Mono signed 16-bit native-endian effect PCM; #f when no effect is playing.
;; effect-cursor : exact-nonnegative-integer?
;;   Index of the next effect PCM frame, with two bytes per frame.
;; effect-volume : exact-nonnegative-integer?
;;   Effect volume on Paula's 0 through 64 scale, before application gain.
;; music-gain : real?
;;   Multiplier applied to music separately from the effect and master gains.
;; paused? : boolean?
;;   Whether rendering emits silence without advancing music or effects.
;; solo : (or/c #f (integer-in 0 4))
;;   Isolated voice: 0 through 3 for music, 4 for effects, or #f for the complete mix.
;; trace : (or/c #f (-> exact-nonnegative-integer? (integer-in 0 3) symbol?
;;     exact-nonnegative-integer? any/c))
;;   Callback accepting PCM frame, voice, register and value; #f disables register tracing.

; make-music-mixer : music-bank? [#:solo (or/c #f (integer-in 0 4))] [#:trace (or/c #f (->
;     exact-nonnegative-integer? (integer-in 0 3) symbol? exact-nonnegative-integer? any/c))]
;     [#:christmas-mods (listof mod-score?)] -> music-mixer?
;   Creates four music voices and an independent effect slot, optionally retaining seasonal scores and
;   a solo-voice diagnostic selection.
(define (make-music-mixer bank #:solo [solo #f] #:trace [trace #f]
                          #:christmas-mods [christmas-mods '()])
  (unless (or (not solo) (memv solo '(0 1 2 3 4)))
    (raise-argument-error 'make-music-mixer "#f or voice number 0..4" solo))
  (music-mixer bank (make-music-player bank)
               (for/vector ([_ (in-range 4)]) (make-paula-voice bank))
               0 0 christmas-mods #f #f 0 64 1 #f solo trace))

; mixer-set-music-enabled! : music-mixer? boolean? -> void?
;   Enables the sequencer or disables it and stops all four music voices.
(define (mixer-set-music-enabled! mixer enabled?)
  (unless enabled?
    (for ([voice (in-range 4)])
      (paula-stop! (vector-ref (music-mixer-voices mixer) voice))))
  (music-player-set-enabled! (music-mixer-player mixer) enabled?))

; mixer-set-music-gain! : music-mixer? (real-in 0 1) -> void?
;   Changes the scalar applied to music independently of effect volume.
(define (mixer-set-music-gain! mixer gain) (set-music-mixer-music-gain! mixer gain))

; mixer-set-paused! : music-mixer? boolean? -> void?
;   Sets whether rendering emits silence while holding the music and effect cursors.
(define (mixer-set-paused! mixer paused?) (set-music-mixer-paused?! mixer paused?))

; mixer-set-christmas! : music-mixer? boolean? -> void?
;   Starts the seasonal playlist if available, or clears it to restore the original sequencer.
(define (mixer-set-christmas! mixer enabled?)
  (define scores (music-mixer-christmas-mods mixer))
  (cond
    [(and enabled? (pair? scores))
     (unless (music-mixer-christmas-playlist mixer)
       (set-music-mixer-christmas-playlist! mixer (make-mod-playlist scores)))]
    [else (set-music-mixer-christmas-playlist! mixer #f)]))

; mixer-music-frame : music-mixer? -> exact-nonnegative-integer?
;   Returns the PCM position of the active music source, including completed seasonal tunes.
(define (mixer-music-frame mixer)
  (define holiday (music-mixer-christmas-playlist mixer))
  (if holiday (mod-playlist-frame holiday) (music-mixer-music-frame mixer)))

; mixer-effect-active? : music-mixer? -> boolean?
;   Reports whether an effect PCM buffer is currently installed.
(define (mixer-effect-active? mixer) (and (music-mixer-effect mixer) #t))

; mixer-current-effect-cursor : music-mixer? -> exact-nonnegative-integer?
;   Returns the next PCM frame index in the active effect buffer.
(define (mixer-current-effect-cursor mixer) (music-mixer-effect-cursor mixer))

; mixer-clear-effect! : music-mixer? -> void?
;   Removes the active effect buffer and resets its cursor.
(define (mixer-clear-effect! mixer)
  (when (mixer-effect-active? mixer)
    (set-music-mixer-effect! mixer #f)
    (set-music-mixer-effect-cursor! mixer 0)))

; mixer-start-effect! : music-mixer? bytes? [exact-nonnegative-integer?] [(integer-in 0 64)] -> void?
;   Replaces the effect slot with the supplied PCM, frame offset and volume if the offset has not
;   passed the buffer's end.
(define (mixer-start-effect! mixer pcm [start-frame 0] [volume 64])
  (mixer-clear-effect! mixer)
  (when (< (* start-frame 2) (bytes-length pcm))
    (set-music-mixer-effect! mixer pcm)
    (set-music-mixer-effect-cursor! mixer start-frame)
    (set-music-mixer-effect-volume! mixer volume)))

; apply-music-write : music-mixer? (integer-in 0 3) symbol? exact-nonnegative-integer? -> void?
;   Optionally traces a sequencer register write, then applies it to the selected Paula voice.
(define (apply-music-write mixer voice register value)
  (when (music-mixer-trace mixer)
    ((music-mixer-trace mixer) (music-mixer-music-frame mixer) voice register value))
  (cond
    [(eq? register 'dma-on)
     (paula-start! (vector-ref (music-mixer-voices mixer) voice))]
    [(eq? register 'dma-off)
     (paula-stop! (vector-ref (music-mixer-voices mixer) voice))]
    [else (paula-write! (vector-ref (music-mixer-voices mixer) voice) register value)]))

; pcm-sample : bytes? exact-nonnegative-integer? -> (integer-in -32768 32767)
;   Reads one signed sixteen-bit native-endian sample from a mono PCM buffer.
(define (pcm-sample pcm frame)
  (integer-bytes->integer pcm #t (system-big-endian?) (* 2 frame) (+ 2 (* 2 frame))))

; bounded16 : real? -> (integer-in -32768 32767)
;   Rounds a mixed sample and clamps it to the signed sixteen-bit output range.
(define (bounded16 n)
  (min 32767 (max -32768 (inexact->exact (round n)))))

;; Output chunks can have arbitrary frame counts. The music service belongs
;; to the first sample of each 960-frame eligible interval.

; mixer-render : music-mixer? exact-nonnegative-integer? (or/c 1 2) (real-in 0 1) -> bytes?
;   Output chunks can have arbitrary frame counts.
(define (mixer-render mixer frames channels master-gain)
  (define output (make-bytes (* frames channels 2)))
  (define voices (music-mixer-voices mixer))
  (define player (music-mixer-player mixer))
  (define holiday (music-mixer-christmas-playlist mixer))
  (define enabled? (music-player-enabled? player))
  (unless (memv channels '(1 2)) (error 'mixer-render "invalid channel count"))
  (unless (music-mixer-paused? mixer)
    (for ([index (in-range frames)])
      (define-values (c0 c1 c2 c3)
        (cond
          [(not enabled?) (values 0 0 0 0)]
          [holiday (mod-playlist-next-frame! holiday)]
          [else
           (when (= (music-mixer-music-frame mixer) (music-mixer-next-service mixer))
             (music-service! player
                             (lambda (voice register value)
                               (apply-music-write mixer voice register value)))
             (set-music-mixer-next-service! mixer (+ 960 (music-mixer-next-service mixer))))
           (values (paula-frame (vector-ref voices 0))
                   (paula-frame (vector-ref voices 1))
                   (paula-frame (vector-ref voices 2))
                   (paula-frame (vector-ref voices 3)))]))
      (define effect? (mixer-effect-active? mixer))
      (define effect-sample
        (if effect?
            (let* ([pcm (music-mixer-effect mixer)]
                   [cursor (music-mixer-effect-cursor mixer)]
                   [sample (pcm-sample pcm cursor)])
              (set-music-mixer-effect-cursor! mixer (add1 cursor))
              (when (>= (* 2 (add1 cursor)) (bytes-length pcm))
                (mixer-clear-effect! mixer))
              (* sample (/ (music-mixer-effect-volume mixer) 64)))
            0))
      (define solo (music-mixer-solo mixer))
      (define effect-output
        (if (or (not solo) (= solo 4)) effect-sample 0))
      (define actual-left
        (+ (* (music-mixer-music-gain mixer)
              (+ (if (or (not solo) (= solo 0)) c0 0)
                 (if (or (not solo) (= solo 3)) c3 0)))
           effect-output))
      (define actual-right
        (+ (* (music-mixer-music-gain mixer)
              (+ (if (or (not solo) (= solo 1)) c1 0)
                 (if (or (not solo) (= solo 2)) c2 0)))
           effect-output))
      (if (= channels 2)
          (begin
            (integer->integer-bytes (bounded16 (* master-gain actual-left))
                                    2 #t (system-big-endian?) output (* index 4))
            (integer->integer-bytes (bounded16 (* master-gain actual-right))
                                    2 #t (system-big-endian?) output (+ (* index 4) 2)))
          (integer->integer-bytes
           (bounded16 (* master-gain (/ (+ actual-left actual-right) 2)))
           2 #t (system-big-endian?) output (* index 2)))
      (when (and enabled? (not holiday))
        (set-music-mixer-music-frame! mixer (add1 (music-mixer-music-frame mixer))))))
  output)
