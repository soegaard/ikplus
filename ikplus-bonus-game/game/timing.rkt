#lang racket

;;; Game / Timing
;; Defines 50 Hz service intervals and title/audio synchronization delays.
(require racket/runtime-path)
(provide step-ms title-start-after-music-ms title-audio-timeout-ms)

; step-ms : real?
;   Milliseconds per 50 Hz simulation tick.
(define step-ms 20.0)

; title-start-after-music-ms : number?
;   Delay from the music-start reference to title animation start, placing its fourth tick at 250
;   milliseconds.
(define title-start-after-music-ms (- 250.0 (* 4 step-ms)))

; title-audio-timeout-ms : real?
;   Maximum wait for audio startup before the title animation starts without its synchronization
;   signal.
(define title-audio-timeout-ms 4000.0)
