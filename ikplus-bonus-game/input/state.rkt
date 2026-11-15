#lang racket/base

(require "controller.rkt" "profiles.rkt" "../title/scene-control.rkt")

(provide make-game-input game-input-press-key! game-input-release-key! game-input-clear-keys!
         game-input-focus! game-input-focused? game-input-consume! game-input-rearm!
         game-input-observe! game-input-controls game-input-pad-ready? game-input-pad-connected?
         (struct-out controls) (struct-out pad-observation))

(struct controls (up? down? left? right? fire?) #:transparent)
(struct pad-observation (pressed profile lost? changed?) #:transparent)

(struct game-input (keys focused? device-id generation sequence profile
                         pad-ready? raw-pad blocked-pad) #:mutable)
(define (make-game-input)
  (game-input (make-hasheq) #f #f 0 0 #f #f 0 0))

(define (game-input-press-key! input key) (press-key! (game-input-keys input) key))
(define (game-input-release-key! input key) (release-key! (game-input-keys input) key))
(define (game-input-clear-keys! input) (hash-clear! (game-input-keys input)))
(define (game-input-pad-connected? input) (and (game-input-device-id input) #t))

(define (game-input-rearm! input)
  ;; Suppressed output is never evidence that the physical controls released.
  (set-game-input-pad-ready?! input #f)
  (set-game-input-raw-pad! input 0)
  (set-game-input-blocked-pad! input 0))

(define (game-input-focus! input focused?)
  (unless (eq? focused? (game-input-focused? input))
    (set-game-input-focused?! input focused?)
    (game-input-rearm! input)))

(define (game-input-consume! input)
  (consume-control-keys! (game-input-keys input) '(up down left right #\space))
  (set-game-input-blocked-pad!
   input (bitwise-ior (game-input-blocked-pad input) (game-input-raw-pad input))))

(define (visible-pad input)
  (if (and (game-input-focused? input) (game-input-pad-ready? input))
      (bitwise-and (game-input-raw-pad input) (bitwise-not (game-input-blocked-pad input)))
      0))

(define no-observation (pad-observation 0 #f #f #f))

(define (game-input-observe! input sample)
  (cond
    [(not sample)
     (cond [(game-input-device-id input)
            (set-game-input-device-id! input #f)
            (set-game-input-profile! input #f)
            (game-input-rearm! input)
            (pad-observation 0 #f #t #t)]
           [else no-observation])]
    [else
     (define seq (controller-sample-sequence sample))
     (define generation (controller-sample-generation sample))
     (define id (controller-device-id (controller-sample-device sample)))
     (define fresh-connection? (> generation (game-input-generation input)))
     (cond
       [(or (<= seq (game-input-sequence input))
            (< generation (game-input-generation input))
            (and (not fresh-connection?) (not (eqv? id (game-input-device-id input)))))
        no-observation]
       [else
        (define lost? (and fresh-connection? (game-input-pad-connected? input)))
        (define previous (if fresh-connection? 0 (visible-pad input)))
        (define profile (controller-sample-profile sample))
        (define now (bitwise-and (controller-sample-buttons sample) (profile-action-mask profile)))
        (when fresh-connection?
          (set-game-input-device-id! input id)
          (set-game-input-generation! input generation)
          (game-input-rearm! input))
        (set-game-input-sequence! input seq)
        (set-game-input-profile! input profile)
        (set-game-input-raw-pad! input now)
        (set-game-input-blocked-pad! input (bitwise-and (game-input-blocked-pad input) now))
        (when (and (game-input-focused? input) (zero? now))
          (set-game-input-pad-ready?! input #t))
        (pad-observation (bitwise-and (visible-pad input) (bitwise-not previous))
                         profile lost? fresh-connection?)])]))

(define (game-input-controls input)
  (define keys (game-input-keys input))
  (define pad (visible-pad input))
  (define (pressed? key button) (or (shield-key-down? keys key) (pad-pressed? pad button)))
  (define up? (pressed? 'up pad-up))
  (define down? (pressed? 'down pad-down))
  (define left? (pressed? 'left pad-left))
  (define right? (pressed? 'right pad-right))
  (define profile (game-input-profile input))
  (controls (and up? (not down?)) (and down? (not up?))
            (and left? (not right?)) (and right? (not left?))
            (or (shield-key-down? keys #\space)
                (and profile (pad-pressed? pad (pad-profile-fire profile))))))
