#lang racket/base

;;; Bonus / Sound Arbitration Tests

;; Checks bonus effect selection without an audio device by inspecting queued requests and emitted
;; effect-intent values. Each scenario starts with fresh enabled latches so priority, cooldown and
;; delayed-request behavior can be measured in service ticks.
;;
;; Assertions cover pitch across spawn counts/master residues, foreground preference, retained
;; interrupt requests and reaction delays. They also exercise same-service overwrites, bomb versus
;; shield cooldowns, nonzero floor-reflection gating and desktop mute. These checks distinguish
;; request queuing from later promotion, which determines when a cry or collision sound reaches the
;; worker.
;;
;; Run with raco test; the suite validates game-side ordering rather than PCM rendering.

(require rackunit "../sound.rkt" "../../../audio/protocol.rkt")

; enabled : -> sound?
;   Creates a fresh sound-request state with sound enabled for each test.
(define (enabled) (make-sound-state #:enabled? #t))

; pop-id : sound? -> (or/c #f byte?)
;   Promotes one queued sound request and returns its effect ID, or #f when both slots are empty.
(define (pop-id s)
  (define intent (sound-program (sound-promote! s) 0 1 1))
  (and intent (effect-intent-id intent)))

(test-case "pitch uses every initialized spawn count and master-tick residue"
  (define s (enabled))
  (sound-request! s 'interrupt #x0f)
  (define promoted (sound-promote! s))
  (for* ([count (in-range 65)] [residue (in-range 8)])
    (define command (sound-program promoted count 20 (+ 248 residue)))
    (check-equal? (effect-intent-period command) (+ (- 420 (* 2 count)) residue))
    (check-equal? (effect-intent-spawn-count command) count)
    (check-equal? (effect-intent-volume command) 64)))

(test-case "foreground wins and interrupt retains its last accepted request"
  (define s (enabled))
  (sound-request! s 'interrupt #x11)
  (sound-request! s 'interrupt #x23)
  (sound-request! s 'interrupt #x12)
  (sound-request! s 'foreground #x0b)
  (sound-request! s 'foreground #x0f)
  (check-equal? (pop-id s) #x0f)
  (check-equal? (pop-id s) #x03)
  (check-false (pop-id s)))

(test-case "one tick of promotion latency, then three delay services before a cry queues"
  (define s (enabled))
  (check-false (pop-id s))
  (sound-note-first-hit! s 3)
  (check-equal? (pop-id s) #x11)
  (sound-note-reaction-pose! s #x2e)
  (for ([remaining '(2 1 0)])
    (check-false (pop-id s))
    (sound-advance-services! s)
    (check-equal? (sound-delay s) remaining))
  (check-equal? (pop-id s) #x0d)
  (check-equal? (sound-delayed-id s) #x0d)
  (check-false (pop-id s)))

(test-case "reaction reload and same-service overwrite"
  (define s (enabled))
  (sound-note-reaction-pose! s #x2a)
  (sound-advance-services! s)
  (sound-note-reaction-pose! s #x2a)
  (for ([_ (in-range 2)]) (sound-advance-services! s))
  (check-false (pop-id s))
  (sound-advance-services! s)
  (sound-note-shield! s 7 0)
  (check-equal? (pop-id s) #x0b)
  (check-false (pop-id s)))

(test-case "bomb impact reserves the delayed pair without a shield cooldown"
  (define s (enabled))
  (sound-note-bomb-hit! s 4)
  (check-equal? (sound-impact s) 50)
  (check-equal? (sound-deflection s) 0)
  (check-equal? (sound-delayed-id s) #x11)
  (check-equal? (sound-delay s) 3)
  (check-equal? (pop-id s) #x11))

(test-case "cooldowns gate nonzero floor reflections and permit direct contacts"
  (define s (enabled))
  (sound-note-floor! s 0 3)
  (check-false (pop-id s))
  (sound-note-floor! s -1 3)
  (check-equal? (sound-impact s) 10)
  (check-equal? (pop-id s) #x03)
  (for ([_ (in-range 9)]) (sound-advance-services! s))
  (sound-note-floor! s -1 3)
  (check-false (pop-id s))
  (sound-advance-services! s)
  (sound-note-floor! s -1 3)
  (check-equal? (pop-id s) #x03)
  (sound-note-shield! s 1 3)
  (check-equal? (sound-deflection s) 30)
  (check-equal? (pop-id s) #x0f)
  (sound-note-first-hit! s 3)
  (check-equal? (sound-impact s) 50)
  (check-equal? (sound-deflection s) 50)
  (sound-note-later-hit! s 2)
  (check-equal? (pop-id s) #x03))

(test-case "desktop mute discards pending requests and keeps cooldowns"
  (define s (enabled))
  (sound-note-first-hit! s 3)
  (sound-note-reaction-pose! s #x2e)
  (sound-set-enabled! s #f)
  (sound-note-shield! s 7 2)
  (check-equal? (sound-impact s) 50)
  (check-equal? (sound-deflection s) 30)
  (check-false (pop-id s))
  (check-equal? (sound-delay s) 0)
  (sound-set-enabled! s #t)
  (check-false (pop-id s)))
