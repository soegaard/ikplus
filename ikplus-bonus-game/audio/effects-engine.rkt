#lang racket/base

(require racket/match racket/place racket/runtime-path
         "protocol.rkt")

(provide make-effects-engine effects-start! effects-reset! effects-submit!
         effects-configure-music! effects-set-christmas! effects-pause!
         effects-set-gain!
         effects-trace! effects-close!
         effects-engine-status effects-engine-generation effects-engine-worker)

(define-runtime-path worker-path "effects-worker.rkt")
(define restart-prefill-timeout-ms 100)

(struct effects-engine (start-worker report desired wake
                                     status worker closed? generation sequence gain tracing?
                                     music? music-gain paused? christmas?)
  #:mutable)

(define (make-effects-engine #:start-worker [start-worker
                                             (lambda ()
                                               (unless (place-enabled?)
                                                 (error 'ikplus "Racket places are unavailable"))
                                               (dynamic-place worker-path 'start-effects-worker))]
                             #:report [report void]
                             #:gain [gain 1/4]
                             #:music? [music? #t] #:music-gain [music-gain 1]
                             #:christmas? [christmas? #f])
  (unless (and (real? gain) (<= 0 gain 1))
    (raise-argument-error 'make-effects-engine "real number between 0 and 1" gain))
  (effects-engine start-worker report
                  (playback-state 0 gain #f #f #f music? music-gain #f christmas?) (make-semaphore)
                  'idle #f #f 0 0 gain #f music? music-gain #f christmas?))

;; Only the GUI (or a headless client) publishes desired state. Coalesce
;; changes here and allow only one unacknowledged message to the place.
(define (wake! engine)
  (define signal (effects-engine-wake engine))
  (unless (sync/timeout 0 (semaphore-peek-evt signal))
    (semaphore-post signal)))

(define (publish! engine play [prefill #f])
  (set-effects-engine-desired!
   engine (playback-state (effects-engine-generation engine)
                          (effects-engine-gain engine) play
                          (effects-engine-tracing? engine) prefill
                          (effects-engine-music? engine)
                          (effects-engine-music-gain engine)
                          (effects-engine-paused? engine)
                          (effects-engine-christmas? engine)))
  (wake! engine))

(define (effects-start! engine)
  (when (and (not (effects-engine-closed? engine))
             (let ([worker (effects-engine-worker engine)])
               (or (not worker) (thread-dead? worker))))
    (set-effects-engine-status! engine 'starting)
    (set-effects-engine-worker! engine (thread (lambda () (supervise engine))))))

(define (effects-reset! engine #:before-gc? [before-gc? #f])
  (set-effects-engine-generation! engine (add1 (effects-engine-generation engine)))
  (cond
    [(and before-gc? (eq? (effects-engine-status engine) 'ready))
     (define-values (acknowledgment reply) (place-channel))
     (define deadline (+ (current-inexact-monotonic-milliseconds) restart-prefill-timeout-ms))
     (publish! engine #f (restart-prefill deadline reply))
     ;; Only the restart waits. A stopped or blocked device must let it proceed.
     (define result
       (sync (handle-evt acknowledgment values)
             (handle-evt (thread-dead-evt (effects-engine-worker engine))
                         (lambda (_) 'worker-dead))
             (handle-evt (alarm-evt deadline #t) (lambda (_) 'timeout))))
     (cond
       [(and (list? result) (= (length result) 2)
             (eq? (car result) 'ready-for-gc)
             (<= (current-inexact-monotonic-milliseconds) deadline))
        (cadr result)]
       [(eq? result 'worker-dead) #f]
       [else
        ;; A late native write may still be in flight. Retire this worker
        ;; before new-round effects can queue behind its stale reserve.
        (effects-close! engine)
        ((effects-engine-report engine) 'restart-prefill-timeout #f)
        #f])]
    [else (publish! engine #f) #f]))

(define (effects-submit! engine intent due-ms)
  (when (eq? (effects-engine-status engine) 'ready)
    (define sequence (add1 (effects-engine-sequence engine)))
    (set-effects-engine-sequence! engine sequence)
    (publish! engine
              (play-effect (effects-engine-generation engine) sequence intent due-ms))))

(define (effects-trace! engine tracing?)
  (set-effects-engine-tracing?! engine tracing?)
  (publish! engine (playback-state-play (effects-engine-desired engine))))

(define (effects-configure-music! engine enabled? [gain (effects-engine-music-gain engine)])
  (unless (and (real? gain) (<= 0 gain 1))
    (raise-argument-error 'effects-configure-music! "gain in 0..1" gain))
  (set-effects-engine-music?! engine enabled?)
  (set-effects-engine-music-gain! engine gain)
  (publish! engine (playback-state-play (effects-engine-desired engine))))

(define (effects-set-christmas! engine enabled?)
  (set-effects-engine-christmas?! engine enabled?)
  (publish! engine (playback-state-play (effects-engine-desired engine))))

(define (effects-pause! engine paused?)
  (set-effects-engine-paused?! engine paused?)
  (when paused? (set-effects-engine-generation! engine (add1 (effects-engine-generation engine))))
  (publish! engine (if paused? #f (playback-state-play (effects-engine-desired engine)))))

(define (effects-set-gain! engine gain)
  (unless (and (real? gain) (<= 0 gain 1))
    (raise-argument-error 'effects-set-gain! "gain in 0..1" gain))
  (set-effects-engine-gain! engine gain)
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
        [(list 'music-unavailable reason)
         (report 'music-unavailable reason)]
        [(list 'christmas-music-unavailable reason)
         (report 'christmas-music-unavailable reason)]
        [(list 'music-started start-ms)
         (unless (effects-engine-closed? engine) (report 'music-started start-ms))]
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
