#lang racket/base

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

(define (make-music-mixer bank #:solo [solo #f] #:trace [trace #f]
                         #:christmas-mods [christmas-mods '()])
  (unless (or (not solo) (memv solo '(0 1 2 3 4)))
    (raise-argument-error 'make-music-mixer "#f or voice number 0..4" solo))
  (music-mixer bank (make-music-player bank)
               (for/vector ([_ (in-range 4)]) (make-paula-voice bank))
               0 0 christmas-mods #f #f 0 64 1 #f solo trace))

(define (mixer-set-music-enabled! mixer enabled?)
  (unless enabled?
    (for ([voice (in-range 4)])
      (paula-stop! (vector-ref (music-mixer-voices mixer) voice))))
  (music-player-set-enabled! (music-mixer-player mixer) enabled?))
(define (mixer-set-music-gain! mixer gain) (set-music-mixer-music-gain! mixer gain))
(define (mixer-set-paused! mixer paused?) (set-music-mixer-paused?! mixer paused?))
(define (mixer-set-christmas! mixer enabled?)
  (define scores (music-mixer-christmas-mods mixer))
  (cond
    [(and enabled? (pair? scores))
     (unless (music-mixer-christmas-playlist mixer)
       (set-music-mixer-christmas-playlist! mixer (make-mod-playlist scores)))]
    [else (set-music-mixer-christmas-playlist! mixer #f)]))

(define (mixer-music-frame mixer)
  (define holiday (music-mixer-christmas-playlist mixer))
  (if holiday (mod-playlist-frame holiday) (music-mixer-music-frame mixer)))
(define (mixer-effect-active? mixer) (and (music-mixer-effect mixer) #t))
(define (mixer-current-effect-cursor mixer) (music-mixer-effect-cursor mixer))

(define (mixer-clear-effect! mixer)
  (when (mixer-effect-active? mixer)
    (set-music-mixer-effect! mixer #f)
    (set-music-mixer-effect-cursor! mixer 0)))

(define (mixer-start-effect! mixer pcm [start-frame 0] [volume 64])
  (mixer-clear-effect! mixer)
  (when (< (* start-frame 2) (bytes-length pcm))
    (set-music-mixer-effect! mixer pcm)
    (set-music-mixer-effect-cursor! mixer start-frame)
    (set-music-mixer-effect-volume! mixer volume)))

(define (apply-music-write mixer voice register value)
  (when (music-mixer-trace mixer)
    ((music-mixer-trace mixer) (music-mixer-music-frame mixer) voice register value))
  (cond
    [(eq? register 'dma-on)
     (paula-start! (vector-ref (music-mixer-voices mixer) voice))]
    [(eq? register 'dma-off)
     (paula-stop! (vector-ref (music-mixer-voices mixer) voice))]
    [else (paula-write! (vector-ref (music-mixer-voices mixer) voice) register value)]))

(define (pcm-sample pcm frame)
  (integer-bytes->integer pcm #t (system-big-endian?) (* 2 frame) (+ 2 (* 2 frame))))

(define (bounded16 n)
  (min 32767 (max -32768 (inexact->exact (round n)))))

;; Output chunks can have arbitrary frame counts. The music service belongs
;; to the first sample of each 960-frame eligible interval.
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
