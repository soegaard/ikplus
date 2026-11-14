#lang racket/base

(require rackunit "music-bank.rkt" "music-mixer.rkt")

(module+ test
  (define bank (load-music-bank))
  (test-case "rendered music is independent of PCM block boundaries"
    (define whole (make-music-mixer bank))
    (define split (make-music-mixer bank))
    (define expected (mixer-render whole 1920 2 1/4))
    (define actual
      (apply bytes-append
             (for/list ([_ (in-range 4)])
               (mixer-render split 480 2 1/4))))
    (check-equal? actual expected)
    (check-equal? (mixer-music-frame whole) 1920)
    (check-equal? (mixer-music-frame split) 1920))

  (test-case "fifth effect voice leaves all four music voices uninterrupted"
    (define plain (make-music-mixer bank))
    (define layered (make-music-mixer bank))
    ;; Voice 3 is already sounding by this point in the shipped score.
    (mixer-render plain 5760 2 1/4)
    (mixer-render layered 5760 2 1/4)
    (define pcm (make-bytes (* 2 480)))
    (for ([i (in-range 480)])
      (integer->integer-bytes 12000 2 #t (system-big-endian?) pcm (* 2 i)))
    (mixer-start-effect! layered pcm)
    (define without (mixer-render plain 480 2 1/4))
    (define with (mixer-render layered 480 2 1/4))
    (check-false (mixer-effect-active? layered))
    (check-equal? (mixer-music-frame layered) (mixer-music-frame plain))
    (check-true
     (for/or ([i (in-range 0 (bytes-length without) 4)])
       (not (zero? (integer-bytes->integer without #t (system-big-endian?)
                                           i (+ i 2))))))
    (for ([i (in-range 0 (bytes-length with) 2)])
      (check-equal?
       (integer-bytes->integer with #t (system-big-endian?) i (+ i 2))
       (+ 3000 (integer-bytes->integer without #t (system-big-endian?) i (+ i 2)))))
    ;; The fourth music voice remained in phase and is still audible.
    (check-equal? (mixer-render layered 480 2 1/4)
                  (mixer-render plain 480 2 1/4))
    (define solo3 (make-music-mixer bank #:solo 3))
    (define solo3-with-effect (make-music-mixer bank #:solo 3))
    (mixer-render solo3 5760 2 1/4)
    (mixer-render solo3-with-effect 5760 2 1/4)
    (mixer-start-effect! solo3-with-effect pcm)
    (define fourth-voice (mixer-render solo3 480 2 1/4))
    (check-true (for/or ([value (in-bytes fourth-voice)]) (not (zero? value))))
    (check-equal? (mixer-render solo3-with-effect 480 2 1/4) fourth-voice))

  (test-case "pause freezes the song and writes silence"
    (define mixer (make-music-mixer bank))
    (mixer-render mixer 480 2 1/4)
    (define before (mixer-music-frame mixer))
    (mixer-set-paused! mixer #t)
    (check-equal? (mixer-render mixer 480 2 1/4) (make-bytes 1920))
    (check-equal? (mixer-music-frame mixer) before)
    (mixer-set-paused! mixer #f)
    (mixer-render mixer 480 2 1/4)
    (check-equal? (mixer-music-frame mixer) (+ before 480)))

  (test-case "solo voices preserve playback state and stereo channel routing"
    (define normal (make-music-mixer bank))
    (for ([voice (in-range 4)])
      (define solo (make-music-mixer bank #:solo voice))
      (define pcm (mixer-render solo 4800 2 1/4))
      (check-equal? (mixer-music-frame solo) 4800)
      (for ([index (in-range 4800)])
        (define other (if (memv voice '(0 3)) 1 0))
        (check-equal? (integer-bytes->integer pcm #t (system-big-endian?)
                                              (* 2 (+ (* 2 index) other))
                                              (+ 2 (* 2 (+ (* 2 index) other)))) 0)))
    (check-equal? (mixer-music-frame normal) 0))

  (test-case "effect replacement and end occur at exact output frames"
    (define mixer (make-music-mixer bank))
    (mixer-set-music-gain! mixer 0)
    (define pcm (make-bytes 4))
    (integer->integer-bytes 16000 2 #t (system-big-endian?) pcm 0)
    (integer->integer-bytes -16000 2 #t (system-big-endian?) pcm 2)
    (mixer-render mixer 127 2 1)
    (mixer-start-effect! mixer pcm)
    (define played (mixer-render mixer 3 2 1))
    (check-equal? (for/list ([i (in-range 0 12 2)])
                    (integer-bytes->integer played #t (system-big-endian?) i (+ i 2)))
                  '(16000 16000 -16000 -16000 0 0))
    (check-false (mixer-effect-active? mixer)))

  (test-case "music-off leaves the independent effect voice audible"
    (define mixer (make-music-mixer bank #:solo 4))
    (define pcm (make-bytes 4))
    (integer->integer-bytes 8000 2 #t (system-big-endian?) pcm 0)
    (integer->integer-bytes 4000 2 #t (system-big-endian?) pcm 2)
    (mixer-start-effect! mixer pcm)
    (mixer-set-music-enabled! mixer #f)
    (define first (mixer-render mixer 1 2 1))
    (check-equal? (for/list ([i (in-list '(0 2))])
                    (integer-bytes->integer first #t (system-big-endian?) i (+ i 2)))
                  '(8000 8000))
    (check-equal? (mixer-music-frame mixer) 0)
    (mixer-set-music-enabled! mixer #t)
    (define second (mixer-render mixer 1 2 1))
    (check-equal? (for/list ([i (in-list '(0 2))])
                    (integer-bytes->integer second #t (system-big-endian?) i (+ i 2)))
                  '(4000 4000))
    (check-equal? (mixer-music-frame mixer) 1)))
