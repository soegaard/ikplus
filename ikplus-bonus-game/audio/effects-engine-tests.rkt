#lang racket/base

(require racket/async-channel racket/match racket/place racket/runtime-path
         "effects-engine.rkt" "effects-worker.rkt" "pcm-backend.rkt" "protocol.rkt"
         "music-bank.rkt" "music-mixer.rkt")

(provide test-worker)

;; Use a real place and message protocol with an observable fake device.
(define (test-worker channel)
  (match-define (list probe mode) (sync channel))
  (place-channel-put probe 'opening)
  (sync probe)
  (cond
    [(eq? mode 'fail-open)
     (place-channel-put channel '(unavailable "fake device could not open"))]
    [else
     (define (write! pcm)
       (when (and (memq mode '(restart-prefill restart-prefill-music
                               restart-prefill-stall))
                  (> (bytes-length pcm) (* 2 pcm-block-frames)))
         (place-channel-put probe 'writing-restart-silence)
         (if (eq? mode 'restart-prefill-stall)
             (sync never-evt)
             (sync probe)))
       (place-channel-put probe pcm)
       (case mode
         [(stall-write) (sync never-evt)]
         [(fail-write) (error 'fake-backend "device lost")]))
     (define (close!)
       (place-channel-put probe 'closed)
       (when (eq? mode 'fail-close) (error 'fake-backend "close failed")))
     (with-handlers ([exn:fail? (lambda (e)
                                  (place-channel-put channel (list 'unavailable (exn-message e))))])
       (dynamic-wind
         void
         (lambda ()
           (run-effects-worker channel
                               (pcm-backend write! close! 'fake 1
                                            (if (memq mode '(restart-prefill restart-prefill-music
                                                            restart-prefill-stall))
                                                180 0))
                               (hash '(15 . 420) (make-bytes 9600 1)
                                     '(11 . 420) (make-bytes 1300 2))
                               (cond
                                 [(eq? mode 'restart-prefill-music)
                                  (make-music-mixer (load-music-bank))]
                                 [(eq? mode 'faulty-music)
                                  (define music (load-music-bank))
                                  (vector-set! (music-bank-memory music) #xD6D4 #f)
                                  (make-music-mixer music)]
                                 [else #f])))
         close!))]))

(module+ test
  (require rackunit)
  (define-runtime-path self "effects-engine-tests.rkt")
  (define (setup [mode 'normal])
    (define reports (make-async-channel))
    (define-values (probe target) (place-channel))
    (define engine
      (make-effects-engine #:gain 1
                           #:report (lambda (kind value) (async-channel-put reports (cons kind value)))
                           #:start-worker (lambda ()
                                            (define worker (dynamic-place self 'test-worker))
                                            (place-channel-put worker (list target mode))
                                            worker)))
    (effects-start! engine)
    (check-eq? (sync/timeout 5 probe) 'opening)
    (values engine reports probe))
  (define (monotonic) (current-inexact-monotonic-milliseconds))
  (define (play! e id [at (monotonic)])
    (effects-submit! e (effect-intent 1 id 0 420 64) at))
  (define (await-report reports kind)
    (let loop ()
      (define next (sync/timeout 5 reports))
      (unless next (error 'test "no report of kind ~a" kind))
      (if (eq? (car next) kind) (cdr next) (loop))))
  (define (await-output-phase reports phase)
    (let loop ()
      (define next (await-report reports 'event))
      (if (eq? (audio-output-event-phase next) phase) next (loop))))
  (define (await-close e probe)
    (check-not-false (sync/timeout 5 (thread-dead-evt (effects-engine-worker e))))
    (let loop ()
      (define result (sync/timeout 0 probe))
      (cond [(bytes? result) (loop)] [else (check-eq? result 'closed)])))

  (test-case "one worker survives warm-up restart, discards old effects and replaces the active voice"
    (define-values (e reports probe) (setup))
    (define initial-worker (effects-engine-worker e))
    (play! e 15)
    (effects-reset! e)
    (effects-start! e)
    (check-eq? (effects-engine-worker e) initial-worker)
    (effects-trace! e #t)
    (place-channel-put probe 'continue)
    (check-equal? (await-report reports 'ready) '(fake 1))
    (check-false (sync/timeout 0 probe))
    (play! e 15)
    (define sample (sync/timeout 5 probe))
    (check-equal? (bytes-length sample) 960)
    (check-equal? (bytes-ref sample 0) 1)
    (play! e 11)
    (define replaced (await-output-phase reports 'replaced))
    (check-equal? (effect-intent-id (play-effect-intent (audio-output-event-play replaced))) 15)
    (define submission (await-output-phase reports 'submit))
    ;; The first submit can precede receipt of the replacement.
    (when (= (effect-intent-id (play-effect-intent (audio-output-event-play submission))) 15)
      (set! submission (await-output-phase reports 'submit)))
    (check-equal? (effect-intent-id (play-effect-intent (audio-output-event-play submission))) 11)
    (define tail-block
      (let loop ()
        (define next (sync/timeout 5 probe))
        (if (and (bytes? next) (= (bytes-ref next 0) 2)) next
            (if (bytes? next) (loop) (error 'test "replacement never reached the device")))))
    (check-equal? (bytes-length tail-block) 960)
    (effects-reset! e)
    (effects-close! e)
    (await-close e probe))

  (test-case "already expired intents are discarded"
    (define-values (e reports probe) (setup))
    (place-channel-put probe 'continue)
    (await-report reports 'ready)
    (effects-trace! e #t)
    (play! e 11 (- (monotonic) 2000))
    (await-output-phase reports 'stale)
    (check-false (sync/timeout 0 probe))
    (effects-close! e)
    (await-close e probe))

  (test-case "ordinary scheduling jitter preserves the attack"
    (define-values (e reports probe) (setup))
    (place-channel-put probe 'continue)
    (await-report reports 'ready)
    (effects-trace! e #t)
    (play! e 15 (- (monotonic) 10))
    (define first (await-output-phase reports 'submit))
    (check-equal? (audio-output-event-detail first) 0)
    (effects-close! e)
    (await-close e probe))

  (test-case "restart waits for the silence write and then resumes normal playback"
    (define-values (e reports probe) (setup 'restart-prefill))
    (place-channel-put probe 'continue)
    (await-report reports 'ready)
    (effects-trace! e #t)
    (define restarted
      (thread (lambda () (effects-reset! e #:before-gc? #t))))
    (let await-write ()
      (define message (sync/timeout 5 probe))
      (unless (eq? message 'writing-restart-silence)
        (unless (bytes? message)
          (error 'restart-prefill "expected a silence write, got ~e" message))
        (await-write)))
    (check-false (sync/timeout 0 (thread-dead-evt restarted)))
    (place-channel-put probe 'continue)
    (check-not-false (sync/timeout 5 (thread-dead-evt restarted)))
    (define reserve (sync/timeout 5 probe))
    (check-true (> (bytes-length reserve) (* 2 pcm-block-frames 10)))
    (check-true (for/and ([value (in-bytes reserve)]) (zero? value)))
    (sleep 0.18)
    (play! e 15)
    (define first (await-output-phase reports 'submit))
    (check-equal? (audio-output-event-detail first) 0)
    (effects-close! e)
    (await-close e probe))

  (test-case "restart reserve contains upcoming music before GC acknowledgement"
    (define-values (e reports probe) (setup 'restart-prefill-music))
    (place-channel-put probe 'continue)
    (await-report reports 'ready)
    (define result (box #f))
    (define restarted
      (thread (lambda () (set-box! result (effects-reset! e #:before-gc? #t)))))
    (let await-write ()
      (define message (sync/timeout 5 probe))
      (unless (eq? message 'writing-restart-silence)
        (unless (bytes? message)
          (error 'restart-prefill-music "expected reserve, got ~e" message))
        (await-write)))
    (check-false (sync/timeout 0 (thread-dead-evt restarted)))
    (place-channel-put probe 'continue)
    (check-not-false (sync/timeout 5 (thread-dead-evt restarted)))
    (check-true (real? (unbox result)))
    (define reserve
      (let loop ()
        (define data (sync/timeout 5 probe))
        (if (and (bytes? data) (> (bytes-length data) (* 2 pcm-block-frames 10)))
            data (loop))))
    (check-true (for/or ([b (in-bytes reserve)]) (not (zero? b))))
    (effects-close! e)
    (await-close e probe))

  (test-case "a stalled reserve times out and retires the output worker"
    (define-values (e reports probe) (setup 'restart-prefill-stall))
    (place-channel-put probe 'continue)
    (await-report reports 'ready)
    (define outcome (box 'pending))
    (define restarted
      (thread (lambda () (set-box! outcome (effects-reset! e #:before-gc? #t)))))
    (let await-write ()
      (define message (sync/timeout 5 probe))
      (unless (eq? message 'writing-restart-silence)
        (unless (bytes? message) (error 'test "reserve write never began"))
        (await-write)))
    (check-not-false (sync/timeout 0.5 (thread-dead-evt restarted)))
    (check-false (unbox outcome))
    (check-eq? (effects-engine-status e) 'stopped)
    (await-report reports 'restart-prefill-timeout)
    (check-not-false (sync/timeout 5 (thread-dead-evt (effects-engine-worker e)))))

  (test-case "failed open is reported once and needs no native library"
    (define-values (e reports probe) (setup 'fail-open))
    (place-channel-put probe 'continue)
    (check-equal? (await-report reports 'unavailable) "fake device could not open")
    (thread-wait (effects-engine-worker e))
    (check-eq? (effects-engine-status e) 'unavailable)
    (check-false (sync/timeout 0 reports)))

  (test-case "a sequencer fault disables music but keeps effect playback"
    (define-values (e reports probe) (setup 'faulty-music))
    (place-channel-put probe 'continue)
    (await-report reports 'ready)
    (check-regexp-match #rx"no music data" (await-report reports 'music-unavailable))
    (check-eq? (effects-engine-status e) 'ready)
    (play! e 15)
    (define effect-block
      (let loop ()
        (define block (sync/timeout 5 probe))
        (if (and (bytes? block) (= (bytes-ref block 0) 1)) block (loop))))
    (check-equal? (bytes-length effect-block) 960)
    (effects-close! e)
    (await-close e probe))

  (test-case "close during warm-up ignores ready and releases the worker"
    (define-values (e reports probe) (setup 'fail-close))
    (effects-close! e)
    (place-channel-put probe 'continue)
    (await-close e probe)
    (check-eq? (effects-engine-status e) 'stopped)
    (check-false (sync/timeout 0 reports)))

  (test-case "failed writes notify the client and release the device"
    (define-values (e reports probe) (setup 'fail-write))
    (place-channel-put probe 'continue)
    (await-report reports 'ready)
    (play! e 15)
    (check-regexp-match #rx"device lost" (await-report reports 'unavailable))
    (await-close e probe))

  (test-case "a blocked device cannot hold up publishing, reset or shutdown"
    (define-values (e reports probe) (setup 'stall-write))
    (place-channel-put probe 'continue)
    (await-report reports 'ready)
    (play! e 15)
    (check-pred bytes? (sync/timeout 5 probe))
    (for ([_ (in-range 200)]) (play! e 11))
    (effects-reset! e)
    (define restarted
      (thread (lambda () (effects-reset! e #:before-gc? #t))))
    (check-not-false (sync/timeout 0.5 (thread-dead-evt restarted)))
    (effects-close! e)
    (check-eq? (effects-engine-status e) 'stopped)
    (await-report reports 'shutdown-timeout)
    (check-not-false (sync/timeout 5 (thread-dead-evt (effects-engine-worker e))))))
