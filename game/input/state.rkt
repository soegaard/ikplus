#lang racket/base

;;; Input / Release Gates and Logical Controls

;; Turns sampled buttons and held keys into safe gameplay controls and fresh command edges. Focus
;; changes, reconnects and scene transitions must not turn an already held button into an unintended
;; new action.
;;
;; pad-input tracks device identity, connection generation, sample sequence, raw button bits and a
;; blocked mask. A controller must be observed neutral while focused before it is armed. Stale
;; samples are rejected, and consumed contributors remain hidden until their actual release.
;; pad-observation reports newly pressed bits and connection changes; controls is a five-boolean
;; direction/Fire snapshot with opposed directions cancelled.
;;
;; make-pad-input and the pad-input-* operations expose the per-controller latch. read-controls
;; combines the requested keyboard/pad inputs. The game-input-* functions wrap one keyboard and one
;; pad for solo play and replay fixtures; multiplayer uses the independent latches managed by
;; players.rkt.

(require "controller.rkt" "profiles.rkt" "keyboard.rkt")

(provide make-game-input game-input-press-key! game-input-release-key! game-input-clear-keys!
         game-input-focus! game-input-focused? game-input-consume! game-input-rearm!
         game-input-observe! game-input-controls game-input-pad-ready? game-input-pad-connected?
         make-pad-input pad-input-focus! pad-input-consume! pad-input-rearm!
         pad-input-observe! pad-input-ready? read-controls gameplay-keys
         (struct-out controls) (struct-out pad-observation))

(struct controls (up? down? left? right? fire?) #:transparent)
;; up? : boolean?
;;   Active upward input after opposite directions have been cancelled.
;; down? : boolean?
;;   Active downward input after opposite directions have been cancelled.
;; left? : boolean?
;;   Active leftward input after opposite directions have been cancelled.
;; right? : boolean?
;;   Active rightward input after opposite directions have been cancelled.
;; fire? : boolean?
;;   Active keyboard Space or a controller button mapped to Fire.
(struct pad-observation (pressed profile lost? changed?) #:transparent)
;; pressed : exact-nonnegative-integer?
;;   Newly pressed, unblocked action bits from the latest accepted sample.
;; profile : (or/c #f pad-profile?)
;;   Button-to-action profile associated with the observation, or #f without a device.
;; lost? : boolean?
;;   #t when a previously selected device disappeared or was replaced by a newer connection.
;; changed? : boolean?
;;   #t when the device connection changed, including disconnection.

; gameplay-keys : (listof (or/c char? symbol?))
;   Keyboard keys consumed at scene boundaries to prevent held movement or Fire carrying into the next
;   scene.
(define gameplay-keys '(up down left right #\space))

(struct pad-input (focused? device-id generation sequence profile ready? raw blocked) #:mutable)
;; focused? : boolean?
;;   Allows controller input only while the game window is active.
;; device-id : (or/c #f exact-nonnegative-integer?)
;;   SDL instance ID of the accepted device, or #f after disconnection.
;; generation : exact-nonnegative-integer?
;;   Latest accepted connection generation, used to reject stale samples after reconnecting.
;; sequence : exact-nonnegative-integer?
;;   Latest accepted sample serial; older or duplicate samples are ignored.
;; profile : (or/c #f pad-profile?)
;;   Action mapping for the accepted controller sample.
;; ready? : boolean?
;;   #t after a neutral sample has been observed while focused, arming subsequent button presses.
;; raw : exact-nonnegative-integer?
;;   Latest sampled button bits restricted to actions supported by the profile.
;; blocked : exact-nonnegative-integer?
;;   Held bits consumed by a scene transition; each remains hidden until released.

; make-pad-input : [boolean?] -> pad-input?
;   Creates a controller latch with no device, no held buttons and a required neutral sample before
;   activation.
(define (make-pad-input [focused? #f]) (pad-input focused? #f 0 0 #f #f 0 0))

; pad-input-rearm! : pad-input? -> void?
;   Suppressed output is never evidence that the physical controls released.
(define (pad-input-rearm! pad)
  ;; Suppressed output is never evidence that the physical controls released.
  (set-pad-input-ready?! pad #f)
  (set-pad-input-raw! pad 0)
  (set-pad-input-blocked! pad 0))

; pad-input-focus! : pad-input? boolean? -> void?
;   Changes focus and rearms the controller so held buttons cannot leak across activation changes.
(define (pad-input-focus! pad focused?)
  (unless (eq? focused? (pad-input-focused? pad))
    (set-pad-input-focused?! pad focused?)
    (pad-input-rearm! pad)))

; pad-input-consume! : pad-input? -> void?
;   Blocks all currently held controller buttons until they are released.
(define (pad-input-consume! pad)
  (set-pad-input-blocked! pad (bitwise-ior (pad-input-blocked pad) (pad-input-raw pad))))

; visible-pad : (or/c #f pad-input?) -> exact-nonnegative-integer?
;   Returns held action bits only when focused and armed, excluding buttons consumed by a transition.
(define (visible-pad pad)
  (if (and pad (pad-input-focused? pad) (pad-input-ready? pad))
      (bitwise-and (pad-input-raw pad) (bitwise-not (pad-input-blocked pad)))
      0))

; no-observation : pad-observation?
;   Empty observation used when no connection change or new accepted input occurred.
(define no-observation (pad-observation 0 #f #f #f))

; pad-input-observe! : pad-input? (or/c #f controller-sample?) -> pad-observation?
;   Rejects stale samples, tracks connection changes and emits new button edges only after focus and
;   neutral-input gating.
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

; read-controls : (or/c #f (hash/c (or/c char? symbol?) (or/c 'held 'consumed))) (or/c #f pad-input?)
;     -> controls?
;   Combines the requested keyboard/controller inputs, cancels opposite directions and maps the
;   profile's Fire buttons.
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
;; keys : (hash/c (or/c char? symbol?) boolean?)
;;   Keyboard latch mapping keys to held or consumed states.
;; pad : pad-input?
;;   Controller latch used alongside the keyboard by the single-source input adapter.

; make-game-input : -> game-input?
;   Creates the solo input adapter with an empty keyboard state and a disconnected controller state.
(define (make-game-input) (game-input (make-hasheq) (make-pad-input)))

; game-input-press-key! : game-input? (or/c char? symbol?) -> boolean?
;   Records a key-down event in the solo adapter's keyboard state.
(define (game-input-press-key! input key) (press-key! (game-input-keys input) key))

; game-input-release-key! : game-input? (or/c char? symbol?) -> void?
;   Releases a key in the solo adapter's keyboard state.
(define (game-input-release-key! input key) (release-key! (game-input-keys input) key))

; game-input-clear-keys! : game-input? -> void?
;   Clears all held and release-blocked keyboard entries in the solo adapter.
(define (game-input-clear-keys! input) (hash-clear! (game-input-keys input)))

; game-input-pad-connected? : game-input? -> boolean?
;   Reports whether the solo adapter currently tracks a controller instance.
(define (game-input-pad-connected? input) (and (pad-input-device-id (game-input-pad input)) #t))

; game-input-pad-ready? : game-input? -> boolean?
;   Reports whether the solo controller has passed its connection/release readiness gate.
(define (game-input-pad-ready? input) (pad-input-ready? (game-input-pad input)))

; game-input-focused? : game-input? -> boolean?
;   Returns the solo controller's current window-focus gate.
(define (game-input-focused? input) (pad-input-focused? (game-input-pad input)))

; game-input-focus! : game-input? boolean? -> void?
;   Applies window focus changes to the solo controller's input gate.
(define (game-input-focus! input active?) (pad-input-focus! (game-input-pad input) active?))

; game-input-rearm! : game-input? -> void?
;   Requires fresh neutral controller input before the solo adapter exposes held actions again.
(define (game-input-rearm! input) (pad-input-rearm! (game-input-pad input)))

; game-input-observe! : game-input? (or/c #f controller-sample?) -> pad-observation?
;   Incorporates a controller observation into the solo adapter and returns its input-edge result.
(define (game-input-observe! input sample) (pad-input-observe! (game-input-pad input) sample))

; game-input-controls : game-input? -> controls?
;   Combines visible keyboard and controller controls for solo play, cancelling opposing directions.
(define (game-input-controls input) (read-controls (game-input-keys input) (game-input-pad input)))

; game-input-consume! : game-input? -> void?
;   Blocks currently held gameplay keys and controller buttons until release at a scene transition.
(define (game-input-consume! input)
  (consume-control-keys! (game-input-keys input) gameplay-keys)
  (pad-input-consume! (game-input-pad input)))
