#lang racket/base

;;; Application / User Command Boundaries

;; Checks the command coordinator independently of windows, controllers and scene models. Injected
;; callbacks record observable requests so tests can verify restart ordering and command ownership.
;; A failed input boundary must prevent replacement of the scene.
;;
;; Each test supplies a few recording callbacks and makes unused operations fail immediately.
;; Construction itself must not call any dependency. Keyboard speed/selection commands must reach
;; the scene owner, and the scenery shortcut must request the scenery owner's toggle operation.

(require rackunit
         racket/list
         "../actions.rkt")

; actions-with : (hash/c keyword? procedure?) -> game-actions?
;   Injects recording commands; every unspecified callback raises if the scenario accidentally uses
;   it.
(define (actions-with commands)
  (define-values (required allowed) (procedure-keywords make-game-actions))
  (keyword-apply
   make-game-actions
   required
   (for/list ([key (in-list required)])
     (hash-ref commands key (lambda () (lambda arguments (error 'actions-test "unexpected ~a" key)))))
   '()))

(test-case "Restart consumes input before resetting the scene"
  (define events '())
  (define actions
    (actions-with (hash '#:consume-scene-input!
                        (lambda (reason) (set! events (cons reason events)))
                        '#:restart-scene!
                        (lambda () (set! events (cons 'scene-reset events))))))
  (check-equal? events '())
  ((game-actions-dispatch-scene-action! actions) 'restart)
  (check-equal? (reverse events) '(restart scene-reset))
  (set! events '())
  ((game-actions-restart! actions))
  (check-equal? (reverse events) '(restart scene-reset)))

(test-case "A failed input boundary prevents scene replacement"
  (define reset? #f)
  (define actions
    (actions-with (hash '#:consume-scene-input!
                        (lambda (_reason) (error 'input-boundary "failed"))
                        '#:restart-scene!
                        (lambda () (set! reset? #t)))))
  (check-exn #rx"input-boundary: failed" (lambda () ((game-actions-restart! actions))))
  (check-false reset?))

(test-case "Keyboard commands request operations from their state owner"
  (define events '())
  (define actions
    (actions-with (hash '#:set-fight-speed!
                        (lambda (speed) (set! events (cons (cons 'speed speed) events)))
                        '#:select-ball!
                        (lambda (slot) (set! events (cons (cons 'ball slot) events)))
                        '#:toggle-scenery!
                        (lambda () (set! events (cons 'scenery events))))))
  ((game-actions-dispatch-scene-action! actions) 'speed 'f8)
  ((game-actions-dispatch-scene-action! actions) 'select #\2)
  ((game-actions-dispatch-scene-action! actions) 'scenery)
  (check-equal? (reverse events) '((speed . 2) (ball . 2) scenery)))
