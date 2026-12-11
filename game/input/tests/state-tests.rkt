#lang racket/base

;;; Input / Held State and Fresh Edge Tests

;; Tests input normalization and release gating with constructed samples and the recorded NES30 USB
;; observations. Logical direction/Fire snapshots are checked separately from the fresh edges used
;; for menus and pause commands.
;;
;; Cases cover the Amiga bit encodings, opposed directions, independent keyboard/pad releases and
;; separate Fire contributors. Transition tests ensure one press toggles pause once, Select sees the
;; pre-existing pause state, and attach/reconnect/focus changes require observed neutral input. The
;; recorded fixture then checks that physical NES30 directions and buttons produce the expected held
;; controls and commands.
;;
;; Run with raco test; the recording is replayed as data and does not open a native controller.

(require json rackunit racket/file racket/list racket/runtime-path
         "fixtures.rkt" "../actions.rkt" "../controller.rkt" "../profiles.rkt" "../state.rkt")

(test-case "Amiga bits match directions and Fire for either input source"
  (for ([source '(keyboard controller)])
    (define input (make-game-input))
    (define feed (make-input-feed input source))
    (for ([mask (in-range 32)])
      (feed mask)
      (define c (game-input-controls input))
      (define directions (bitwise-and mask #xf))
      (define horizontal (bitwise-and directions #xc))
      (define vertical (bitwise-and directions #x3))
      (define active (+ (if (= horizontal #xc) 0 horizontal)
                        (if (= vertical #x3) 0 vertical)))
      (define shield (- #xf active))
      (check-equal? (controls-shield-nibble c) shield)
      (check-equal? (controls-fight-code c) (+ shield (bitwise-and mask #x10))))))

(test-case "Keyboard and controller release independently, with per-axis cancellation"
  (define input (make-game-input))
  (define pad (make-input-feed input 'controller))
  (game-input-press-key! input 'left)
  (game-input-press-key! input #\space)
  (pad (pad-mask 'left 'east))
  (pad 0)
  (check-equal? (controls-fight-code (game-input-controls input)) #x1b)
  (pad (pad-mask 'left 'up 'east))
  (game-input-release-key! input 'left)
  (game-input-release-key! input #\space)
  (check-equal? (controls-fight-code (game-input-controls input)) #x1a)
  (game-input-press-key! input 'right)
  (check-equal? (controls-fight-code (game-input-controls input)) #x1e))

(test-case "Title Fire and Start are consumed separately and Fire aliases do not block each other"
  (define input (make-game-input))
  (define feed (make-input-feed input 'controller))
  (define pressed (pad-mask 'start 'south 'right))
  (check-eq? (controller-scene-action (feed pressed) 'title #t) 'play)
  (game-input-press-key! input #\space)
  (game-input-consume! input)
  (check-false (controller-scene-action (feed pressed) 'fight #f))
  (check-equal? (controls-fight-code (game-input-controls input)) #xf)
  (check-false (game-input-press-key! input #\space))
  (feed (bitwise-ior pressed pad-east))
  (check-equal? (controls-fight-code (game-input-controls input)) #x1f)
  (feed pressed)
  (check-equal? (controls-fight-code (game-input-controls input)) #xf)
  (feed 0)
  (feed (pad-mask 'south 'right))
  (check-equal? (controls-fight-code (game-input-controls input)) #x17)
  ;; The next transition (or restart) also suppresses these held controls.
  (game-input-consume! input)
  (feed (pad-mask 'south 'right))
  (check-equal? (controls-fight-code (game-input-controls input)) #xf))

(test-case "One press toggles pause once; Select requires an already paused scene"
  (define input (make-game-input))
  (define feed (make-input-feed input 'controller))
  (define combo (pad-mask 'start 'back))
  (check-eq? (controller-scene-action (feed combo) 'bonus #f) 'pause)
  (game-input-consume! input)
  (for ([i (in-range 5)])
    (check-false (controller-scene-action (feed combo) 'bonus #t)))
  (feed 0)
  (check-eq? (controller-scene-action (feed combo) 'bonus #t) 'title)
  (feed 0)
  (check-eq? (controller-scene-action (feed pad-start) 'bomb #t) 'pause)
  (feed 0)
  (check-false (controller-scene-action (feed pad-south) 'bonus #f))
  (feed 0)
  (check-false (controller-scene-action (feed pad-back) 'title #f))
  (check-eq? (controller-scene-action (feed combo) 'fight #f) 'pause))

(test-case "Attach, reconnect and activation require observed neutral before scheduling actions"
  (define input (make-game-input))
  (game-input-focus! input #t)
  (define held (pad-mask 'start 'down 'south))
  (define (observe i [b held])
    (controller-scene-action (game-input-observe! input (nes30-sample i b)) 'fight #f))
  (check-false (observe 1))
  (check-false (game-input-pad-ready? input))
  (check-equal? (controls-fight-code (game-input-controls input)) #xf)
  (check-false (observe 2 0))
  (check-true (game-input-pad-ready? input))
  (check-eq? (observe 3) 'pause)
  (check-false (observe 3))
  (game-input-focus! input #f)
  (check-false (observe 4 0))
  (check-false (observe 5))
  (game-input-focus! input #t)
  (check-false (observe 6))
  (check-false (game-input-pad-ready? input))
  (check-false (observe 7 0))
  (check-eq? (observe 8) 'pause)
  (define lost (game-input-observe! input #f))
  (check-true (pad-observation-lost? lost))
  (check-false (controller-scene-action lost 'fight #t))
  (check-false (pad-observation-lost? (game-input-observe! input #f)))
  (define new-device (struct-copy controller-device nes30 [id 2]))
  ;; Late input from the previous connection cannot re-arm the controller.
  (check-false (observe 9 0))
  (check-false (game-input-pad-connected? input))
  (define (reconnected seq buttons)
    (game-input-observe! input (nes30-sample seq buttons #:device new-device
                                             #:generation 2)))
  (check-true (pad-observation-changed? (reconnected 10 held)))
  (check-false (game-input-pad-ready? input))
  (reconnected 11 0)
  (check-false (observe 12))
  (check-equal? (controls-fight-code (game-input-controls input)) #xf)
  (check-eq? (controller-scene-action (reconnected 13 held) 'fight #t) 'pause))

; nes30-record : path?
;   Saved NES30 USB observations used to check input normalization and release gating.
(define-runtime-path nes30-record "fixtures/nes30-usb.json")

; wired-observations : jsexpr?
;   Decoded NES30 USB diagnostic recording used to replay physical button and direction changes.
(define wired-observations (call-with-input-file nes30-record read-json))
(test-case "Recorded NES30 controls produce the expected held bits and menu actions"
  (define input (make-game-input))
  (define feed (make-input-feed input 'controller))
  (define wanted '(15 14 6 7 5 13 9 11 10 31 31 15 15))
  (for ([row (in-list (hash-ref wired-observations 'cases))] [code (in-list wanted)])
    (feed 0)
    (define pressed (apply pad-mask (map string->symbol (hash-ref row 'mapped))))
    (define event (feed pressed))
    (check-equal? (controls-fight-code (game-input-controls input)) code (hash-ref
                                                                          row 'physical))
    (check-eq? (controller-scene-action event 'fight #t)
               (case (string->symbol (hash-ref row 'physical))
                 [(Start) 'pause] [(Select) 'title] [(A B) 'pause-fire] [else #f]))))
