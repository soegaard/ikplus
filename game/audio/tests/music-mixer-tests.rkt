#lang racket/base

;;; Audio / PCM Mixing and Playlist Tests

;; Checks the final software mix using original score data and packaged Christmas MODs, without
;; sending PCM to hardware. Results are signed-16-bit frame sequences, allowing exact comparisons
;; across different render block sizes.
;;
;; Tests verify that the fifth effect voice leaves all four music channels running, that pause holds
;; cursors while writing silence, and that solo selection preserves stereo routing and playback
;; state. Effect replacement/end boundaries, independent music disable and Christmas switching are
;; checked at exact output frames. The complete seasonal playlist is also exercised across tune
;; boundaries and wrapping.
;;
;; Run with raco test; deterministic PCM comparisons catch both sequencing and channel/gain
;; regressions.

(require rackunit racket/runtime-path
         "../effects-worker.rkt" "../mod-player.rkt" "../music-bank.rkt" "../music-mixer.rkt")

; assets : path?
;   Packaged asset root supplying MOD fixtures for mixer tests.
(define-runtime-path assets "../../assets")

(module+ test

  ; bank : music-bank?
  ;   Original addressed score and sample bank shared by the music test cases.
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
    (check-equal? (mixer-music-frame mixer) 1))

  (test-case "Christmas soundtrack switches without interrupting an effect"
    (define holiday (list (load-mod (build-path assets "rudolph.mod"))))
    (define mixer (make-music-mixer bank #:christmas-mods holiday))
    (define original (make-music-mixer bank))
    (check-equal? (mixer-render mixer 480 2 1/4) (mixer-render original 480 2 1/4))
    (define effect (make-bytes 4))
    (integer->integer-bytes 8000 2 #t (system-big-endian?) effect 0)
    (integer->integer-bytes 4000 2 #t (system-big-endian?) effect 2)
    (mixer-start-effect! mixer effect)
    (mixer-set-christmas! mixer #t)
    (define clean (make-music-mixer bank #:christmas-mods holiday))
    (mixer-set-christmas! clean #t)
    (define christmas-with-effect (mixer-render mixer 1 2 1/4))
    (define christmas-only (mixer-render clean 1 2 1/4))
    (for ([offset (in-list '(0 2))])
      (check-equal? (integer-bytes->integer christmas-with-effect #t (system-big-endian?)
                                            offset (+ offset 2))
                    (+ 2000 (integer-bytes->integer christmas-only #t (system-big-endian?)
                                                    offset (+ offset 2)))))
    (check-equal? (mixer-current-effect-cursor mixer) 1)
    (mixer-clear-effect! mixer)
    (mixer-set-christmas! mixer #t)
    (check-equal? (mixer-render mixer 479 2 1/4) (mixer-render clean 479 2 1/4))
    (check-equal? (mixer-music-frame mixer) 480)
    (mixer-set-christmas! mixer #f)
    (check-equal? (mixer-render mixer 480 2 1/4) (mixer-render original 480 2 1/4))
    (mixer-set-christmas! mixer #t)
    (check-equal? (mixer-render mixer 1 2 1/4) christmas-only))

  (test-case "The shipped Christmas playlist cycles across exact PCM frame boundaries"
    (define scores (load-christmas-mods))
    (check-equal? (length scores) 3)
    (define mixer (make-music-mixer bank #:christmas-mods scores))
    (define preview-frames 480)
    (define lead-frames 17)
    (define openings
      (for/list ([name (in-list '("rudolph.mod" "jingle-bells.mod"
                                                "good-king-wenceslas.mod"))])
        (define score (load-mod (build-path assets name)))
        (define solo (make-music-mixer bank #:christmas-mods (list score)))
        (mixer-set-christmas! solo #t)
        (define pcm (mixer-render solo preview-frames 2 1/4))
        (check-true (for/or ([byte (in-bytes pcm)]) (not (zero? byte))))
        pcm))
    ;; At 48 kHz, the modules play 3,462 ticks at 175 BPM and 4,608
    ;; ticks each at 134 and 159 BPM. Round the end up to an output frame.
    (define lengths '(2373943 4126568 3477736))
    (mixer-set-christmas! mixer #t)
    (check-equal? (mixer-render mixer preview-frames 2 1/4) (car openings))
    (for ([length (in-list lengths)]
          [next-opening (in-list (append (cdr openings) (list (car openings))))])
      (define skip (- length preview-frames lead-frames))
      (for ([frame (in-range 0 skip 8192)])
        (mixer-render mixer (min 8192 (- skip frame)) 2 1/4))
      (define position (mixer-music-frame mixer))
      (mixer-set-christmas! mixer #t)
      (mixer-set-paused! mixer #t)
      (check-equal? (mixer-render mixer (* 2 lead-frames) 2 1/4) (make-bytes (* 8
                                                                                lead-frames)))
      (check-equal? (mixer-music-frame mixer) position)
      (mixer-set-paused! mixer #f)
      (define chunk (mixer-render mixer (+ lead-frames preview-frames) 2 1/4))
      (check-equal? (subbytes chunk (* 4 lead-frames)) next-opening))
    (check-equal? (mixer-music-frame mixer) (+ (apply + lengths) preview-frames))))
