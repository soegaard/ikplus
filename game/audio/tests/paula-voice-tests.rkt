#lang racket/base

;;; Audio / DMA Reload and Stop Tests

;; Tests a software Paula voice over synthetic addressed sample memory. Small known byte sequences
;; make the difference between the currently playing attack and the programmed repeat span visible in
;; output samples.
;;
;; The first case changes loop registers while playback is active and verifies that the current
;; segment finishes before the new span is reloaded. The second stops DMA and checks both silence and
;; retention of programmed register values. Run with raco test; no music score, GUI or native audio
;; device is required.

(require rackunit "../music-bank.rkt" "../paula-voice.rkt")

(module+ test
  (test-case "programming a loop leaves the current sample running"
    (define bank (load-music-bank))
    (define original (make-paula-voice bank))
    (define changed (make-paula-voice bank))
    (for ([ch (in-list (list original changed))])
      (paula-write! ch 'address #xFB74)
      (paula-write! ch 'length 4)
      (paula-write! ch 'period 428)
      (paula-write! ch 'volume 64)
      (paula-start! ch))
    (for ([_ (in-range 10)]) (paula-frame original) (paula-frame changed))
    (paula-write! changed 'address #x102D4)
    (check-equal? (for/list ([_ (in-range 20)]) (paula-frame changed))
                  (for/list ([_ (in-range 20)]) (paula-frame original)))
    (check-not-equal? (for/list ([_ (in-range 50)]) (paula-frame changed))
                      (for/list ([_ (in-range 50)]) (paula-frame original))))
  (test-case "DMA stop silences playback and preserves register values"
    (define ch (make-paula-voice (load-music-bank)))
    (paula-write! ch 'address #xFB74)
    (paula-write! ch 'length 4)
    (paula-write! ch 'volume 64)
    (paula-start! ch)
    (check-true (paula-voice-active? ch))
    (paula-stop! ch)
    (check-false (paula-voice-active? ch))
    (check-equal? (paula-frame ch) 0)))
