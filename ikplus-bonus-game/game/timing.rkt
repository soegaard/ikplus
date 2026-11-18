#lang racket

;;; Game / Timing
;; Defines 50 Hz service intervals and title/audio synchronization delays.
(require racket/runtime-path)
(provide step-ms title-start-after-music-ms title-audio-timeout-ms)

; step-ms : real?
;   Holds step ms for the operations in this module.
(define step-ms 20.0)

; title-start-after-music-ms : number?
;   Holds title start after music ms for the operations in this module.
(define title-start-after-music-ms (- 250.0 (* 4 step-ms)))

; title-audio-timeout-ms : real?
;   Holds title audio timeout ms for the operations in this module.
(define title-audio-timeout-ms 4000.0)
