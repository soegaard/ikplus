#lang racket/base

;;; Input / State
;; Held controls, consumption, focus, release gates and connection generations.

(require "controller.rkt" "profiles.rkt" "keyboard.rkt")

(provide make-game-input game-input-press-key! game-input-release-key! game-input-clear-keys!
         game-input-focus! game-input-focused? game-input-consume! game-input-rearm!
         game-input-observe! game-input-controls game-input-pad-ready? game-input-pad-connected?
         make-pad-input pad-input-focus! pad-input-consume! pad-input-rearm!
         pad-input-observe! pad-input-ready? read-controls gameplay-keys
         (struct-out controls) (struct-out pad-observation))

(struct controls (up? down? left? right? fire?) #:transparent)
;; Fields are listed in constructor order.
;; up?: Whether up; updated only when the owning model changes it.
;; down?: Whether down; updated only when the owning model changes it.
;; left?: Whether left; updated only when the owning model changes it.
;; right?: Whether right; updated only when the owning model changes it.
;; fire?: Whether fire; updated only when the owning model changes it.
(struct pad-observation (pressed profile lost? changed?) #:transparent)
;; Fields are listed in constructor order.
;; pressed: Pressed retained by the pad observation record.
;; profile: Profile retained by the pad observation record.
;; lost?: Whether lost; updated only when the owning model changes it.
;; changed?: Whether changed; updated only when the owning model changes it.

; gameplay-keys : list?
;   Holds gameplay keys for the operations in this module.
(define gameplay-keys '(up down left right #\space))

(struct pad-input (focused? device-id generation sequence profile ready? raw blocked) #:mutable)
;; Fields are listed in constructor order.
;; focused?: Whether focused; updated only when the owning model changes it.
;; device-id: Device id retained by the pad input record.
;; generation: Generation identifying the current state/publication.
;; sequence: Sequence retained by the pad input record.
;; profile: Profile retained by the pad input record.
;; ready?: Whether ready; updated only when the owning model changes it.
;; raw: Raw retained by the pad input record.
;; blocked: Blocked retained by the pad input record.
;; Mutable fields belong to the component that created the record.

; make-pad-input : [boolean?] -> pad-input?
;   Creates pad input for the supplied arguments.
(define (make-pad-input [focused? #f]) (pad-input focused? #f 0 0 #f #f 0 0))

; pad-input-rearm! : any/c -> any/c
;   Suppressed output is never evidence that the physical controls released.
(define (pad-input-rearm! pad)
  ;; Suppressed output is never evidence that the physical controls released.
  (set-pad-input-ready?! pad #f)
  (set-pad-input-raw! pad 0)
  (set-pad-input-blocked! pad 0))

; pad-input-focus! : any/c boolean? -> void?
;   Applies pad input focus to the supplied mutable state.
(define (pad-input-focus! pad focused?)
  (unless (eq? focused? (pad-input-focused? pad))
    (set-pad-input-focused?! pad focused?)
    (pad-input-rearm! pad)))

; pad-input-consume! : any/c -> any/c
;   Applies pad input consume to the supplied mutable state.
(define (pad-input-consume! pad)
  (set-pad-input-blocked! pad (bitwise-ior (pad-input-blocked pad) (pad-input-raw pad))))

; visible-pad : any/c -> exact-integer?
;   Returns visible pad for the supplied state or lookup arguments.
(define (visible-pad pad)
  (if (and pad (pad-input-focused? pad) (pad-input-ready? pad))
      (bitwise-and (pad-input-raw pad) (bitwise-not (pad-input-blocked pad)))
      0))

; no-observation : pad-observation?
;   Holds no observation for the operations in this module.
(define no-observation (pad-observation 0 #f #f #f))

; pad-input-observe! : any/c any/c -> any/c
;   Applies pad input observe to the supplied mutable state.
(define (pad-input-observe! pad sample)
  (cond
    [(not sample)
     (cond [(pad-input-device-id pad)
            (set-pad-input-device-id! pad #f)
            (set-pad-input-profile! pad #f)
            (pad-input-rearm! pad)
            (pad-observation 0 #f #t #t)]
           [else no-observation])]
    [else
     (define seq (controller-sample-sequence sample))
     (define generation (controller-sample-generation sample))
     (define id (controller-device-id (controller-sample-device sample)))
     (define fresh-connection? (> generation (pad-input-generation pad)))
     (cond
       [(or (<= seq (pad-input-sequence pad))
            (< generation (pad-input-generation pad))
            (and (not fresh-connection?) (not (eqv? id (pad-input-device-id pad)))))
        no-observation]
       [else
        (define lost? (and fresh-connection? (pad-input-device-id pad) #t))
        (define previous (if fresh-connection? 0 (visible-pad pad)))
        (define profile (controller-sample-profile sample))
        (define fire-mask (pad-profile-fire profile))
        (define held-fire? (and (not fresh-connection?) (pad-pressed? (pad-input-raw pad)
                                                                      fire-mask)))
        (define now (bitwise-and (controller-sample-buttons sample) (profile-action-mask profile)))
        (when fresh-connection?
          (set-pad-input-device-id! pad id)
          (set-pad-input-generation! pad generation)
          (pad-input-rearm! pad))
        (set-pad-input-sequence! pad seq)
        (set-pad-input-profile! pad profile)
        (set-pad-input-raw! pad now)
        (set-pad-input-blocked! pad (bitwise-and (pad-input-blocked pad) now))
        (when (and (pad-input-focused? pad) (zero? now))
          (set-pad-input-ready?! pad #t))
        (define pressed (bitwise-and (visible-pad pad) (bitwise-not previous)))
        ;; A second physical Fire button doesn't create a new Fire press.
        ;; Include held buttons blocked by a scene change until release.
        (pad-observation (if held-fire? (bitwise-and pressed (bitwise-not fire-mask)) pressed)
                         profile lost? fresh-connection?)])]))

; read-controls : any/c any/c -> controls?
;   Reads controls for the supplied arguments.
(define (read-controls keys pad)
  (define buttons (visible-pad pad))
  (define (key-down? key) (and keys (shield-key-down? keys key)))
  (define (pressed? key button) (or (key-down? key) (pad-pressed? buttons button)))
  (define up? (pressed? 'up pad-up))
  (define down? (pressed? 'down pad-down))
  (define left? (pressed? 'left pad-left))
  (define right? (pressed? 'right pad-right))
  (controls (and up? (not down?)) (and down? (not up?))
            (and left? (not right?)) (and right? (not left?))
            (or (key-down? #\space)
                (and pad (pad-input-profile pad)
                     (pad-pressed? buttons (pad-profile-fire (pad-input-profile pad)))))))

;; The original single-player input interface is also used by replay fixtures.
(struct game-input (keys pad))
;; Fields are listed in constructor order.
;; keys: Keys retained by the game input record.
;; pad: Pad retained by the game input record.

; make-game-input : -> game-input?
;   The original single-player input interface is also used by replay fixtures.
(define (make-game-input) (game-input (make-hasheq) (make-pad-input)))

; game-input-press-key! : any/c any/c -> any/c
;   The original single-player input interface is also used by replay fixtures.
(define (game-input-press-key! input key) (press-key! (game-input-keys input) key))

; game-input-release-key! : any/c any/c -> any/c
;   The original single-player input interface is also used by replay fixtures.
(define (game-input-release-key! input key) (release-key! (game-input-keys input) key))

; game-input-clear-keys! : any/c -> any/c
;   The original single-player input interface is also used by replay fixtures.
(define (game-input-clear-keys! input) (hash-clear! (game-input-keys input)))

; game-input-pad-connected? : any/c -> any/c
;   The original single-player input interface is also used by replay fixtures.
(define (game-input-pad-connected? input) (and (pad-input-device-id (game-input-pad input)) #t))

; game-input-pad-ready? : any/c -> any/c
;   The original single-player input interface is also used by replay fixtures.
(define (game-input-pad-ready? input) (pad-input-ready? (game-input-pad input)))

; game-input-focused? : any/c -> any/c
;   The original single-player input interface is also used by replay fixtures.
(define (game-input-focused? input) (pad-input-focused? (game-input-pad input)))

; game-input-focus! : any/c boolean? -> any/c
;   The original single-player input interface is also used by replay fixtures.
(define (game-input-focus! input active?) (pad-input-focus! (game-input-pad input) active?))

; game-input-rearm! : any/c -> any/c
;   The original single-player input interface is also used by replay fixtures.
(define (game-input-rearm! input) (pad-input-rearm! (game-input-pad input)))

; game-input-observe! : any/c any/c -> any/c
;   The original single-player input interface is also used by replay fixtures.
(define (game-input-observe! input sample) (pad-input-observe! (game-input-pad input) sample))

; game-input-controls : any/c -> any/c
;   The original single-player input interface is also used by replay fixtures.
(define (game-input-controls input) (read-controls (game-input-keys input) (game-input-pad input)))

; game-input-consume! : any/c -> any/c
;   The original single-player input interface is also used by replay fixtures.
(define (game-input-consume! input)
  (consume-control-keys! (game-input-keys input) gameplay-keys)
  (pad-input-consume! (game-input-pad input)))
