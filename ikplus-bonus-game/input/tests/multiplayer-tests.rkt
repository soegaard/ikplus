#lang racket/base

;;; Input / Multiplayer Assignment Tests

;; Checks device ownership, command arbitration and recovery with several simulated controllers,
;; including devices sharing a GUID. Connection instance IDs and per-device latches must keep their
;; controls distinct from one another and from the keyboard.
;;
;; The fixtures arm neutral devices, assign sources and feed held/action masks across scene changes.
;; Tests verify independent fighter codes, a single pre-dispatch pause state for simultaneous
;; commands, explicit rejoining after loss and a fresh Start press after the final player joins.
;; Attract-mode cases distinguish demo navigation from human campaign commands.
;;
;; Run with raco test; all device observations are injected and no native controller access is
;; needed.

(require "../scene-actions.rkt")

(require rackunit "fixtures.rkt" "../actions.rkt" "../controller.rkt" "../players.rkt"
         "../profiles.rkt" "../../title/player-setup.rkt" "../keyboard.rkt")

; sample : exact-positive-integer? exact-nonnegative-integer? [exact-nonnegative-integer?] ->
;     controller-sample?
;   These devices share a GUID, but each has its own state.
(define (sample id sequence [mask 0])
  ;; These devices share a GUID, but each has its own state.
  (nes30-sample sequence mask #:device (struct-copy controller-device nes30 [id id])
                #:generation id))

; input-fixture : -> player-input?
;   Creates focused player input with three controllers observed in their neutral state.
(define (input-fixture)
  (define input (make-player-input))
  (player-input-focus! input #t)
  (player-input-observe! input (for/list ([id '(1 2 3)]) (sample id 1)))
  input)

; codes : player-input? (vectorof (or/c #f 'keyboard exact-positive-integer?)) -> (vectorof
;     (integer-in 0 31))
;   Converts each assigned source's controls into the original five-bit fight input code.
(define (codes input sources)
  (for/vector ([source (in-vector sources)])
    (controls-fight-code (player-input-controls input source))))

(test-case "Keyboard and identical pads drive distinct players across a scene boundary"
  (define input (input-fixture))
  (define sources '#(1 keyboard 2))
  (define right+fire (pad-mask 'right 'south))
  (player-input-press-key! input 'left)
  (player-input-observe! input (list (sample 1 2 right+fire) (sample 2 2 pad-up) (sample 3
                                                                                         2 pad-down)))
  (check-equal? (codes input sources) '#(23 11 14))
  (player-input-observe! input (list (sample 1 3) (sample 2 3 pad-up) (sample 3 3
                                                                              pad-down)))
  (check-equal? (codes input sources) '#(15 11 14))
  (player-input-consume! input)
  (check-equal? (codes input sources) '#(15 15 15))
  (player-input-observe! input (list (sample 1 4 right+fire) (sample 2 2 pad-down) (sample
                                                                                    3 4 pad-up)))
  (check-equal? (codes input sources) '#(23 15 15) "a stale release cannot unblock P3")
  (player-input-observe! input (list (sample 1 5) (sample 2 5) (sample 3 5)))
  (player-input-observe! input (list (sample 1 6) (sample 2 6 pad-up) (sample 3 6)))
  (check-equal? (codes input sources) '#(15 15 14)))

(test-case "Start and Select share the same pre-dispatch pause state"
  (define input (input-fixture))
  (define sources '#(1 keyboard 2))
  (define (command batch paused?)
    (controller-action-for-players (input-batch-edges batch) sources 'fight paused?))
  (define first
    (player-input-observe! input (list (sample 1 2 pad-start) (sample 2 2 pad-back) (sample
                                                                                     3 2 pad-start))))
  (check-equal? (command first #f) '(pause . 1))
  (check-equal? (command first #t) '(title . 2))
  (player-input-observe! input (list (sample 1 3) (sample 2 3) (sample 3 3)))
  (define both
    (player-input-observe! input (list (sample 1 4 pad-start) (sample 2 4 pad-start)
                                       (sample 3 4 pad-back))))
  (check-equal? (command both #t) '(pause . 1))
  (player-input-consume! input)
  (check-false
   (command (player-input-observe! input (list (sample 1 5 pad-start) (sample 2 5 pad-start)))
            #f)))

(test-case "Lost input cannot rejoin until a new connection is neutral and presses Start"
  (define input (input-fixture))
  (define original '#(1 keyboard 2))
  (define loss (player-input-observe! input (list (sample 3 2 pad-start))))
  (define missing (remove-player-sources original (input-batch-lost loss)))
  (check-equal? (missing-source-slots 3 missing) '(0 2))
  (check-exn exn:fail:contract? (lambda () (set-player-source missing 2 'keyboard)))
  (define reconnect
    (player-input-observe! input (list (sample 1 4 pad-start) (sample 3 4)
                                       (sample 4 4 pad-start) (sample 5 4 pad-start))))
  (check-equal? (input-batch-edges reconnect) '())
  ;; Two identical controllers can reclaim their seats in either arrival order.
  (define rebound (set-player-source (set-player-source missing 2 4) 0 5))
  (player-input-observe! input (list (sample 3 5) (sample 4 5) (sample 5 5)))
  (player-input-observe! input (list (sample 3 6 pad-up) (sample 4 6 pad-right) (sample 5 6
                                                                                        pad-left)))
  (check-equal? (codes input rebound) '#(11 15 7))
  (player-input-focus! input #f)
  (check-equal? (codes input rebound) '#(15 15 15))
  (player-input-focus! input #t)
  (define still-held
    (player-input-observe! input (list (sample 3 7) (sample 4 7) (sample 5 7 pad-start))))
  (check-equal? (input-batch-edges still-held) '()))

(test-case "The final join and a fresh start are separate actions"
  (define setup (make-player-setup 3 9))
  (define-values (first start-first?) (player-setup-act setup 9 'confirm))
  (check-eq? first setup)
  (check-false start-first?)
  (define-values (second _) (player-setup-act first 'keyboard 'join))
  (define-values (full joined-start?) (player-setup-act second 12 'confirm))
  (check-equal? (player-setup-sources full) '#(9 keyboard 12))
  (check-true (player-setup-ready? full))
  (check-false joined-start?)
  (define-values (_full start?) (player-setup-act full 12 'confirm))
  (check-true start?)
  (define-values (_extra extra-start?) (player-setup-act full 5 'confirm))
  (check-false extra-start?)
  (define-values (cleared _cleared-start?) (player-setup-act full 9 'clear))
  (define-values (filled _filled-start?) (player-setup-act cleared 5 'join))
  (check-equal? (player-setup-sources filled) '#(5 keyboard 12)))

(test-case "Fresh demo starts and returns are distinct from human fight and manual score actions"
  (check-eq? (scene-key-action 'fight #\return #t #:attract? #t) 'play)
  (check-eq? (scene-key-action 'highscores #\space #f #:attract? #t) 'play)
  (check-false (scene-key-action 'fight #\space #f))
  (check-eq? (scene-key-action 'highscores #\space #f) 'leave-score-browser)
  (define input (input-fixture))
  (define (command batch) (controller-action-for-attract (input-batch-edges batch)))
  (check-equal? (command (player-input-observe! input (list (sample 1 2 pad-start)
                                                            (sample 2 2 pad-start)
                                                            (sample 3 2 pad-back))))
                '(title . 3))
  (player-input-consume! input)
  (check-false (command (player-input-observe! input (list (sample 1 3 pad-start)
                                                           (sample 2 3 pad-start)
                                                           (sample 3 3 pad-back)))))
  (player-input-observe! input (list (sample 1 4) (sample 2 4) (sample 3 4)))
  (check-equal? (command (player-input-observe! input (list (sample 1 5 pad-south)
                                                            (sample 2 5 pad-east)
                                                            (sample 3 5))))
                '(play . 1))
  (player-input-consume! input)
  (check-false (command (player-input-observe! input (list (sample 1 6 (pad-mask
                                                                        'south 'east))
                                                           (sample 2 6 pad-east)
                                                           (sample 3 6)))))
  (player-input-press-key! input #\return)
  (player-input-focus! input #f #:consume-keys? #t)
  (player-input-focus! input #t)
  (check-false (player-input-press-key! input #\return))
  (player-input-release-key! input #\return)
  (check-true (player-input-press-key! input #\return))
  (check-false (command (player-input-observe! input (list (sample 4 7 pad-east)))))
  (player-input-observe! input (list (sample 4 8)))
  (check-equal? (command (player-input-observe! input (list (sample 4 9 pad-east))))
                '(play . 4)))
