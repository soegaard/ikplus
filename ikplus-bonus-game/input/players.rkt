#lang racket/base

(require racket/vector "actions.rkt" "controller.rkt" "state.rkt" "../title/scene-control.rkt")

(provide make-player-input player-input-focused? player-input-focus!
         player-input-press-key! player-input-release-key! player-input-clear-keys!
         player-input-consume! player-input-rearm! player-input-observe!
         player-input-controls player-input-pad-ready?
         source-slot missing-source-slots set-player-source remove-player-sources
         controller-action-for-players controller-action-for-attract
         (struct-out source-edge) (struct-out input-batch))

(struct player-input (keys pads focused? generation) #:mutable)
(struct source-edge (id observation) #:transparent)
(struct input-batch (edges lost changed?) #:transparent)

(define (make-player-input) (player-input (make-hasheq) (make-hasheqv) #f 0))

(define (player-input-press-key! input key) (press-key! (player-input-keys input) key))
(define (player-input-release-key! input key) (release-key! (player-input-keys input) key))
(define (player-input-clear-keys! input) (hash-clear! (player-input-keys input)))

(define (consume-keys! input)
  (define keys (player-input-keys input))
  (consume-control-keys! keys (hash-keys keys)))

(define (player-input-focus! input active? #:consume-keys? [consume-keys? #f])
  (set-player-input-focused?! input active?)
  (unless active?
    (if consume-keys?
        (consume-keys! input)
        (player-input-clear-keys! input)))
  (for ([pad (in-hash-values (player-input-pads input))])
    (pad-input-focus! pad active?)))

(define (player-input-rearm! input)
  (for ([pad (in-hash-values (player-input-pads input))]) (pad-input-rearm! pad)))

(define (player-input-consume! input)
  (consume-keys! input)
  (for ([pad (in-hash-values (player-input-pads input))]) (pad-input-consume! pad)))

(define (player-input-pad-ready? input id)
  (define pad (hash-ref (player-input-pads input) id #f))
  (and pad (pad-input-ready? pad)))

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
                       (hash-ref! pads id (lambda () (make-pad-input (player-input-focused? input)))))
                     (define event (pad-input-observe! pad sample))
                     (set-player-input-generation! input (max generation (player-input-generation input)))
                     (when (pad-observation-changed? event) (set! changed? #t))]
               #:when (positive? (pad-observation-pressed event)))
      (source-edge id event)))
  (input-batch edges lost changed?))

;; Supplying a solo pad combines it with the single keyboard state. Local
;; multiplayer passes one source per slot, including #f for computer slots.
(define (player-input-controls input source [solo-pad #f])
  (read-controls (and (eq? source 'keyboard) (player-input-keys input))
                 (hash-ref (player-input-pads input)
                           (if (eq? source 'keyboard) solo-pad source) #f)))

(define (source-slot sources source)
  (and source (vector-member source sources)))

(define (missing-source-slots count sources)
  (for/list ([slot (in-range count)] #:unless (vector-ref sources slot)) slot))

(define (set-player-source sources slot source)
  (when (and (source-slot sources source) (not (eqv? (vector-ref sources slot) source)))
    (raise-arguments-error 'set-player-source "source already assigned" "source" source))
  (define copy (vector-copy sources))
  (vector-set! copy slot source)
  (vector->immutable-vector copy))

(define (remove-player-sources sources lost)
  (for/fold ([current sources]) ([id (in-list lost)])
    (define slot (source-slot current id))
    (if slot (set-player-source current slot #f) current)))

(define (controller-action-for-players edges sources scene paused?)
  ;; Find the highest priority action against one pre-dispatch pause state.
  ;; The batch is ordered by SDL instance ID to break simultaneous ties.
  (define requests
    (for/list ([edge (in-list edges)]
               #:when (source-slot sources (source-edge-id edge))
               #:do [(define action (controller-scene-action (source-edge-observation edge) scene paused?))]
               #:when action)
      (cons action (source-edge-id edge))))
  (or (assq 'title requests) (and (pair? requests) (car requests))))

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
