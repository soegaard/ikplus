#lang racket

;;; Game / Service and Title Audio Timing

;; Centralizes wall-clock durations that must agree between the GUI scheduler and title/audio
;; startup. These exported constants are milliseconds, distinct from the integer tick counters used
;; inside game models.
;;
;; step-ms is 20.0 milliseconds, giving the 50 Hz service interval. title-start-after-music-ms
;; offsets title animation from the music-start reference so its fourth service tick occurs at 250
;; milliseconds. title-audio-timeout-ms limits how long startup waits for that audio signal before
;; allowing the title animation to proceed without synchronization.
;;
;; Consumers use these values to schedule work; this module owns no timer, audio resource or mutable
;; clock.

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
