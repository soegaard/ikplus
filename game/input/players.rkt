#lang racket/base

;;; Input / Per-Player Device Ownership

;; Keeps one keyboard latch and independent controller latches, then samples only the source assigned
;; to each human fighter. This is what prevents the keyboard from also controlling a controller-owned
;; bonus turn in local multiplayer.
;;
;; The assignment vector uses 'keyboard, a controller instance ID or #f per slot. A player-input
;; holds the latches and focus/generation gates. Polling returns an input-batch containing per-device
;; source-edge observations, lost IDs and a connection-change flag. Identical GUIDs still produce
;; distinct players because ownership uses connection instance IDs.
;;
;; player-input-observe! incorporates a poll; player-input-controls reads one assigned source, with
;; an optional keyboard/pad combination for solo play. Focus, consume and rearm operations require
;; releases across transitions. Source helpers validate assignments and remove lost devices.
;; controller-action-for-players and controller-action-for-attract arbitrate simultaneous commands
;; against one pre-dispatch state, giving a return-to-title request priority.

(require racket/vector "actions.rkt" "controller.rkt" "state.rkt" "keyboard.rkt")

(provide make-player-input player-input-focused? player-input-focus!
         player-input-press-key! player-input-release-key! player-input-clear-keys!
         player-input-consume! player-input-rearm! player-input-observe!
         player-input-controls player-input-pad-ready?
         source-slot missing-source-slots set-player-source remove-player-sources
         controller-action-for-players controller-action-for-attract
         (struct-out source-edge) (struct-out input-batch))

(struct player-input (keys pads focused? generation) #:mutable)
;; keys : (hash/c (or/c char? symbol?) boolean?)
;;   Shared keyboard latch; scene transitions mark held keys consumed until release.
;; pads : (hash/c exact-integer? pad-input?)
;;   Hash from SDL instance IDs to independently armed controller latches.
;; focused? : boolean?
;;   Window-focus flag propagated to existing and newly discovered controller latches.
;; generation : exact-nonnegative-integer?
;;   Highest connection generation seen, preventing stale samples from recreating removed devices.
(struct source-edge (id observation) #:transparent)
;; id : exact-nonnegative-integer?
;;   SDL instance ID that produced this new action edge.
;; observation : pad-observation?
;;   Newly pressed buttons and profile for the source device.
(struct input-batch (edges lost changed?) #:transparent)
;; edges : (listof source-edge?)
;;   New action edges from the controllers observed in this polling batch.
;; lost : (listof exact-nonnegative-integer?)
;;   SDL instance IDs present previously but missing from the latest sample list.
;; changed? : boolean?
;;   #t if any device was connected, replaced or removed in this batch.

; make-player-input : -> player-input?
;   Creates empty keyboard and controller latches in an unfocused state.
(define (make-player-input) (player-input (make-hasheq) (make-hasheqv) #f 0))

; player-input-press-key! : player-input? (or/c char? symbol?) -> boolean?
;   Records a key-down edge, returning #f for repeated presses of an already latched key.
(define (player-input-press-key! input key) (press-key! (player-input-keys input) key))

; player-input-release-key! : player-input? (or/c char? symbol?) -> void?
;   Removes a key from the shared keyboard latch.
(define (player-input-release-key! input key) (release-key! (player-input-keys input) key))

; player-input-clear-keys! : player-input? -> void?
;   Clears all keyboard state, including consumed keys.
(define (player-input-clear-keys! input) (hash-clear! (player-input-keys input)))

; consume-keys! : player-input? -> void?
;   Marks every currently latched key consumed until its release event.
(define (consume-keys! input)
  (define keys (player-input-keys input))
  (consume-control-keys! keys (hash-keys keys)))

; player-input-focus! : player-input? boolean? [#:consume-keys? boolean?] -> void?
;   Propagates focus to controllers and clears or consumes keyboard state on focus loss.
(define (player-input-focus! input active? #:consume-keys? [consume-keys? #f])
  (set-player-input-focused?! input active?)
  (unless active?
    (if consume-keys?
        (consume-keys! input)
        (player-input-clear-keys! input)))
  (for ([pad (in-hash-values (player-input-pads input))])
    (pad-input-focus! pad active?)))

; player-input-rearm! : player-input? -> void?
;   Requires every known controller to return to neutral before accepting further input.
(define (player-input-rearm! input)
  (for ([pad (in-hash-values (player-input-pads input))]) (pad-input-rearm! pad)))

; player-input-consume! : player-input? -> void?
;   Blocks held keyboard and controller actions until release at a scene boundary.
(define (player-input-consume! input)
  (consume-keys! input)
  (for ([pad (in-hash-values (player-input-pads input))]) (pad-input-consume! pad)))

; player-input-pad-ready? : player-input? (or/c #f exact-positive-integer?) -> boolean?
;   Reports whether the named controller has passed its neutral-input arming gate.
(define (player-input-pad-ready? input id)
  (define pad (hash-ref (player-input-pads input) id #f))
  (and pad (pad-input-ready? pad)))

; player-input-observe! : player-input? (listof controller-sample?) -> input-batch?
;   Updates independent device latches, removes missing devices and returns new action edges plus
;   connection changes.
(define (player-input-observe! input samples)
  (define pads (player-input-pads input))
  (define previous-generation (player-input-generation input))
  (define live
    (for/hasheqv ([sample (in-list samples)])
      (values (controller-sample-id sample) #t)))
  (define lost (for/list ([id (in-hash-keys pads)] #:unless (hash-ref live id #f)) id))
  (for ([id (in-list lost)]) (hash-remove! pads id))
  (define changed? (pair? lost))
  (define edges
    (for/list ([sample (in-list samples)]
               #:do [(define id (controller-sample-id sample))
                     (define generation (controller-sample-generation sample))]
               #:when (or (hash-has-key? pads id) (> generation previous-generation))
               #:do [(define pad
                       (hash-ref! pads id (lambda () (make-pad-input (player-input-focused?
                                                                      input)))))
                     (define event (pad-input-observe! pad sample))
                     (set-player-input-generation! input (max generation
                                                              (player-input-generation input)))
                     (when (pad-observation-changed? event) (set! changed? #t))]
               #:when (positive? (pad-observation-pressed event)))
      (source-edge id event)))
  (input-batch edges lost changed?))

;; Supplying a solo pad combines it with the single keyboard state. Local
;; multiplayer passes one source per slot, including #f for computer slots.

; player-input-controls : player-input? (or/c #f 'keyboard exact-positive-integer?) [(or/c #f
;     exact-positive-integer?)] -> controls?
;   Supplying a solo pad combines it with the single keyboard state.
(define (player-input-controls input source [solo-pad #f])
  (read-controls (and (eq? source 'keyboard) (player-input-keys input))
                 (hash-ref (player-input-pads input)
                           (if (eq? source 'keyboard) solo-pad source) #f)))

; source-slot : (vectorof (or/c #f 'keyboard exact-positive-integer?)) (or/c #f 'keyboard
;     exact-positive-integer?) -> (or/c #f exact-nonnegative-integer?)
;   Finds the human slot assigned to an input source, or returns #f if unassigned.
(define (source-slot sources source)
  (and source (vector-member source sources)))

; missing-source-slots : (integer-in 1 3) (vectorof (or/c #f 'keyboard exact-positive-integer?)) ->
;     (listof (integer-in 0 2))
;   Lists human slots without an assigned keyboard or controller source.
(define (missing-source-slots count sources)
  (for/list ([slot (in-range count)] #:unless (vector-ref sources slot)) slot))

; set-player-source : (vectorof (or/c #f 'keyboard exact-positive-integer?)) (integer-in 0 2) (or/c #f
;     'keyboard exact-positive-integer?) -> (vectorof (or/c #f 'keyboard exact-positive-integer?))
;   Returns an immutable assignment vector with one slot changed, rejecting a device already assigned
;   elsewhere.
(define (set-player-source sources slot source)
  (when (and (source-slot sources source) (not (eqv? (vector-ref sources slot) source)))
    (raise-arguments-error 'set-player-source "source already assigned" "source" source))
  (define copy (vector-copy sources))
  (vector-set! copy slot source)
  (vector->immutable-vector copy))

; remove-player-sources : (vectorof (or/c #f 'keyboard exact-positive-integer?)) (listof
;     exact-positive-integer?) -> (vectorof (or/c #f 'keyboard exact-positive-integer?))
;   Clears assignments for disconnected controller IDs while preserving the other players' sources.
(define (remove-player-sources sources lost)
  (for/fold ([current sources]) ([id (in-list lost)])
    (define slot (source-slot current id))
    (if slot (set-player-source current slot #f) current)))

; controller-action-for-players : (listof source-edge?) (vectorof (or/c #f 'keyboard
;     exact-positive-integer?)) symbol? boolean? -> (or/c #f (cons/c symbol? exact-positive-integer?))
;   Find the highest priority action against one pre-dispatch pause state.
(define (controller-action-for-players edges sources scene paused?)
  ;; Find the highest priority action against one pre-dispatch pause state.
  ;; The batch is ordered by SDL instance ID to break simultaneous ties.
  (define requests
    (for/list ([edge (in-list edges)]
               #:when (source-slot sources (source-edge-id edge))
               #:do [(define action (controller-scene-action (source-edge-observation edge)
                                                             scene paused?))]
               #:when action)
      (cons action (source-edge-id edge))))
  (or (assq 'title requests) (and (pair? requests) (car requests))))

; controller-action-for-attract : (listof source-edge?) -> (or/c #f (cons/c (or/c 'title 'play)
;     exact-positive-integer?))
;   Polling provides instance order.
(define (controller-action-for-attract edges)
  ;; Polling provides instance order. A return takes priority over any start.
  (define start #f)
  (or (for/or ([edge (in-list edges)])
        (define id (source-edge-id edge))
        (case (controller-attract-action (source-edge-observation edge))
          [(title) (cons 'title id)]
          [(play) (unless start (set! start (cons 'play id))) #f]
          [else #f]))
      start))
