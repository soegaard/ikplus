#lang racket/base

;;; Input / Players
;; Per-player device ownership, input sampling and recovery.

(require racket/vector "actions.rkt" "controller.rkt" "state.rkt" "keyboard.rkt")

(provide make-player-input player-input-focused? player-input-focus!
         player-input-press-key! player-input-release-key! player-input-clear-keys!
         player-input-consume! player-input-rearm! player-input-observe!
         player-input-controls player-input-pad-ready?
         source-slot missing-source-slots set-player-source remove-player-sources
         controller-action-for-players controller-action-for-attract
         (struct-out source-edge) (struct-out input-batch))

(struct player-input (keys pads focused? generation) #:mutable)
;; Fields are listed in constructor order.
;; keys: Keys retained by the player input record.
;; pads: Pads retained by the player input record.
;; focused?: Whether focused; updated only when the owning model changes it.
;; generation: Generation identifying the current state/publication.
;; Mutable fields belong to the component that created the record.
(struct source-edge (id observation) #:transparent)
;; Fields are listed in constructor order.
;; id: Id retained by the source edge record.
;; observation: Observation retained by the source edge record.
(struct input-batch (edges lost changed?) #:transparent)
;; Fields are listed in constructor order.
;; edges: Edges retained by the input batch record.
;; lost: Lost retained by the input batch record.
;; changed?: Whether changed; updated only when the owning model changes it.

; make-player-input : -> player-input?
;   Creates player input for the supplied arguments.
(define (make-player-input) (player-input (make-hasheq) (make-hasheqv) #f 0))

; player-input-press-key! : any/c any/c -> any/c
;   Applies player input press key to the supplied mutable state.
(define (player-input-press-key! input key) (press-key! (player-input-keys input) key))

; player-input-release-key! : any/c any/c -> any/c
;   Applies player input release key to the supplied mutable state.
(define (player-input-release-key! input key) (release-key! (player-input-keys input) key))

; player-input-clear-keys! : any/c -> any/c
;   Applies player input clear keys to the supplied mutable state.
(define (player-input-clear-keys! input) (hash-clear! (player-input-keys input)))

; consume-keys! : any/c -> any/c
;   Applies consume keys to the supplied mutable state.
(define (consume-keys! input)
  (define keys (player-input-keys input))
  (consume-control-keys! keys (hash-keys keys)))

; player-input-focus! : any/c boolean? [#:consume-keys? boolean?] -> void?
;   Applies player input focus to the supplied mutable state.
(define (player-input-focus! input active? #:consume-keys? [consume-keys? #f])
  (set-player-input-focused?! input active?)
  (unless active?
    (if consume-keys?
        (consume-keys! input)
        (player-input-clear-keys! input)))
  (for ([pad (in-hash-values (player-input-pads input))])
    (pad-input-focus! pad active?)))

; player-input-rearm! : any/c -> void?
;   Applies player input rearm to the supplied mutable state.
(define (player-input-rearm! input)
  (for ([pad (in-hash-values (player-input-pads input))]) (pad-input-rearm! pad)))

; player-input-consume! : any/c -> void?
;   Applies player input consume to the supplied mutable state.
(define (player-input-consume! input)
  (consume-keys! input)
  (for ([pad (in-hash-values (player-input-pads input))]) (pad-input-consume! pad)))

; player-input-pad-ready? : any/c any/c -> any/c
;   Tests whether player input pad ready holds for the supplied state.
(define (player-input-pad-ready? input id)
  (define pad (hash-ref (player-input-pads input) id #f))
  (and pad (pad-input-ready? pad)))

; player-input-observe! : any/c any/c -> input-batch?
;   Applies player input observe to the supplied mutable state.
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

; player-input-controls : any/c any/c [any/c] -> any/c
;   Supplying a solo pad combines it with the single keyboard state.
(define (player-input-controls input source [solo-pad #f])
  (read-controls (and (eq? source 'keyboard) (player-input-keys input))
                 (hash-ref (player-input-pads input)
                           (if (eq? source 'keyboard) solo-pad source) #f)))

; source-slot : any/c any/c -> any/c
;   Returns source slot for the supplied state or lookup arguments.
(define (source-slot sources source)
  (and source (vector-member source sources)))

; missing-source-slots : any/c any/c -> list?
;   Returns missing source slots for the supplied state or lookup arguments.
(define (missing-source-slots count sources)
  (for/list ([slot (in-range count)] #:unless (vector-ref sources slot)) slot))

; set-player-source : any/c any/c any/c -> vector?
;   Updates player source for the supplied arguments.
(define (set-player-source sources slot source)
  (when (and (source-slot sources source) (not (eqv? (vector-ref sources slot) source)))
    (raise-arguments-error 'set-player-source "source already assigned" "source" source))
  (define copy (vector-copy sources))
  (vector-set! copy slot source)
  (vector->immutable-vector copy))

; remove-player-sources : any/c any/c -> any/c
;   Returns remove player sources for the supplied state or lookup arguments.
(define (remove-player-sources sources lost)
  (for/fold ([current sources]) ([id (in-list lost)])
    (define slot (source-slot current id))
    (if slot (set-player-source current slot #f) current)))

; controller-action-for-players : any/c any/c any/c boolean? -> any/c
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

; controller-action-for-attract : any/c -> any/c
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
