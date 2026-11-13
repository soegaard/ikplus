#lang racket/base

(require racket/match racket/place racket/runtime-path
         "protocol.rkt")

(provide make-effects-engine effects-start! effects-reset! effects-submit!
         effects-trace! effects-close!
         effects-engine-status effects-engine-generation effects-engine-worker)

(define-runtime-path worker-path "effects-worker.rkt")

(struct effects-engine (start-worker report desired wake
                                     status worker closed? generation sequence gain tracing?)
  #:mutable)

(define (make-effects-engine #:start-worker [start-worker
                                             (lambda ()
                                               (unless (place-enabled?)
                                                 (error 'ikplus "Racket places are unavailable"))
                                               (dynamic-place worker-path 'start-effects-worker))]
                             #:report [report void]
                             #:gain [gain 1/4])
  (unless (and (real? gain) (<= 0 gain 1))
    (raise-argument-error 'make-effects-engine "real number between 0 and 1" gain))
  (effects-engine start-worker report (playback-state 0 gain #f #f) (make-semaphore)
                  'idle #f #f 0 0 gain #f))

;; Only the GUI (or a headless client) publishes desired state. Coalesce
;; changes here and allow only one unacknowledged message to the place.
(define (wake! engine)
  (define signal (effects-engine-wake engine))
  (unless (sync/timeout 0 (semaphore-peek-evt signal))
    (semaphore-post signal)))

(define (publish! engine play)
  (set-effects-engine-desired!
   engine (playback-state (effects-engine-generation engine)
                          (effects-engine-gain engine) play
                          (effects-engine-tracing? engine)))
  (wake! engine))

(define (effects-start! engine)
  (when (and (not (effects-engine-closed? engine))
             (let ([worker (effects-engine-worker engine)])
               (or (not worker) (thread-dead? worker))))
    (set-effects-engine-status! engine 'starting)
    (set-effects-engine-worker! engine (thread (lambda () (supervise engine))))))

(define (effects-reset! engine)
  (set-effects-engine-generation! engine (add1 (effects-engine-generation engine)))
  (publish! engine #f))

(define (effects-submit! engine intent due-ms)
  (when (eq? (effects-engine-status engine) 'ready)
    (define sequence (add1 (effects-engine-sequence engine)))
    (set-effects-engine-sequence! engine sequence)
    (publish! engine
              (play-effect (effects-engine-generation engine) sequence intent due-ms))))

(define (effects-trace! engine tracing?)
  (set-effects-engine-tracing?! engine tracing?)
  (publish! engine (playback-state-play (effects-engine-desired engine))))

(define (effects-close! engine)
  (unless (effects-engine-closed? engine)
    (set-effects-engine-closed?! engine #t)
    (set-effects-engine-status! engine 'stopped)
    (effects-reset! engine)))

(define (supervise engine)
  (define report (effects-engine-report engine))
  (define (unavailable! reason)
    (unless (or (effects-engine-closed? engine)
                (eq? (effects-engine-status engine) 'unavailable))
      (set-effects-engine-status! engine 'unavailable)
      (report 'unavailable reason)))
  (with-handlers ([exn:fail? (lambda (e) (unavailable! (exn-message e)))])
    (define worker ((effects-engine-start-worker engine)))
    (define dead (place-dead-evt worker))
    (define wake (effects-engine-wake engine))
    (define acknowledged? #t)
    (define sent #f)
    (define deadline #f)
    (define ready? #f)
    (define (receive! message)
      (match message
        [(list 'ready driver channels)
         (set! ready? #t)
         (unless (effects-engine-closed? engine)
           (set-effects-engine-status! engine 'ready)
           (report 'ready (list driver channels)))]
        ['accepted (set! acknowledged? #t)]
        [(list 'unavailable reason)
         (set! ready? #f)
         (unavailable! reason)]
        [(? audio-output-event? event)
         (when (and (not (effects-engine-closed? engine))
                    (effects-engine-tracing? engine)
                    (= (play-effect-generation (audio-output-event-play event))
                       (effects-engine-generation engine)))
           (report 'event event))]
        [_ (error 'effects-engine "unexpected worker message ~e" message)]))
    (dynamic-wind
      void
      (lambda ()
        (let loop ()
          (define desired (effects-engine-desired engine))
          (cond
            [(effects-engine-closed? engine)
             (unless deadline
               (set! deadline (+ 1500 (current-inexact-monotonic-milliseconds)))
               (place-channel-put worker 'shutdown))]
            [(and ready? acknowledged? (not (eq? sent desired)))
             (set! sent desired)
             (set! acknowledged? #f)
             (place-channel-put worker desired)])
          (define next
            (sync (handle-evt worker (lambda (message) (cons 'message message)))
                  (handle-evt dead (lambda (_) 'dead))
                  (handle-evt wake (lambda (_) 'wake))
                  (if deadline
                      (handle-evt (alarm-evt deadline #t) (lambda (_) 'timeout))
                      never-evt)))
          (match next
            [(cons 'message message) (receive! message) (loop)]
            ['wake (loop)]
            ['dead
             ;; A failed place can send its explanation before it exits.
             (let drain ()
               (define message (sync/timeout 0 worker))
               (when message (receive! message) (drain)))
             (unavailable! "audio worker stopped")]
            ['timeout (report 'shutdown-timeout #f)])))
      (lambda ()
        (unless (sync/timeout 0 dead)
          (place-kill worker))))))
