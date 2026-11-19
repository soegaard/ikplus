#lang racket/base

;;; Audio / Worker Protocol and Timing Tests

;; Exercises the real supervisor/place protocol against an observable fake output device. test-worker
;; is exported so the module can load itself in a separate place; probes and report channels expose
;; writes, readiness and shutdown without opening hardware.
;;
;; Tests schedule timestamped effects to check stale-request rejection and transient preservation
;; under ordinary jitter. Restart cases verify reserve-write acknowledgement, upcoming music during
;; prefill, expiry and worker retirement. Other cases cover music-start reporting, sequencer
;; fallback, warm-up cancellation, write failure and a blocked sink that must not block normal state
;; publication or shutdown.
;;
;; Run with raco test. The fixtures use bounded waits and inspect message/PCM outcomes rather than
;; relying on audible output.

(require racket/async-channel racket/match racket/place racket/runtime-path
         "../effects-engine.rkt" "../effects-worker.rkt" "../pcm-backend.rkt" "../protocol.rkt"
         "../mod-player.rkt" "../music-bank.rkt" "../music-mixer.rkt")

; rudolph : path?
;   Packaged Rudolph MOD used to verify worker-side Christmas music playback.
(define-runtime-path rudolph "../../assets/rudolph.mod")

(provide test-worker)

;; Use a real place and message protocol with an observable fake device.

; test-worker : place-channel? -> void?
;   Use a real place and message protocol with an observable fake device.
(define (test-worker channel)
  (match-define (list probe mode) (sync channel))
  (place-channel-put probe 'opening)
  (sync probe)
  (cond
    [(eq? mode 'fail-open)
     (place-channel-put channel '(unavailable "fake device could not open"))]
    [else
     (define wrote-first-note? #f)
     (define (write! pcm)
       (when (and (memq mode '(music-start christmas-start)) (not wrote-first-note?)
                  (for/or ([b (in-bytes pcm)]) (not (zero? b))))
         (set! wrote-first-note? #t)
         (place-channel-put probe 'writing-first-note)
         (sync probe))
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
                                [(memq mode '(music-start christmas-start restart-prefill-music))
                                 (make-music-mixer (load-music-bank)
                                                   #:christmas-mods
                                                   (if (eq? mode 'christmas-start)
                                                       (load-christmas-mods)
                                                       '()))]
                                [(eq? mode 'faulty-music)
                                 (define music (load-music-bank))
                                 (vector-set! (music-bank-memory music) #xD6D4 #f)
                                 (make-music-mixer music)]
                                [else #f])))
        close!))]))

(module+ test
  (require rackunit)

  ; self : path?
  ;   This test module, loaded in a separate place to run its fake audio worker.
  (define-runtime-path self "effects-engine-tests.rkt")

  ; setup : [symbol?] [#:music? boolean?] [#:christmas? boolean?] -> (values effects-engine?
  ;     async-channel? place-channel?)
  ;   Starts an engine with a controllable test worker and returns its report and probe channels after
  ;   the opening handshake.
  (define (setup [mode 'normal] #:music? [music? #t] #:christmas? [christmas? #f])
    (define reports (make-async-channel))
    (define-values (probe target) (place-channel))
    (define engine
      (make-effects-engine #:gain 1 #:music? music? #:christmas? christmas?
                           #:report (lambda (kind value) (async-channel-put reports (cons
                                                                                     kind value)))
                           #:start-worker (lambda ()
                                            (define worker (dynamic-place self 'test-worker))
                                            (place-channel-put worker (list target mode))
                                            worker)))
    (effects-start! engine)
    (check-eq? (sync/timeout 5 probe) 'opening)
    (values engine reports probe))

  ; monotonic : -> real?
  ;   Returns monotonic milliseconds for scheduling test effect commands.
  (define (monotonic) (current-inexact-monotonic-milliseconds))

  ; play! : effects-engine? (integer-in 0 17) [real?] -> void?
  ;   Submits a fixed-volume, period-420 effect at the requested timestamp.
  (define (play! e id [at (monotonic)])
    (effects-submit! e (effect-intent 1 id 0 420 64) at))

  ; await-report : async-channel? symbol? -> any/c
  ;   Waits up to five seconds per report, discarding other report kinds until the requested one
  ;   arrives.
  (define (await-report reports kind)
    (let loop ()
      (define next (sync/timeout 5 reports))
      (unless next (error 'test "no report of kind ~a" kind))
      (if (eq? (car next) kind) (cdr next) (loop))))

  ; await-output-phase : async-channel? symbol? -> audio-output-event?
  ;   Waits for an audio-output observation with the requested playback phase.
  (define (await-output-phase reports phase)
    (let loop ()
      (define next (await-report reports 'event))
      (if (eq? (audio-output-event-phase next) phase) next (loop))))

  ; await-close : effects-engine? place-channel? -> void?
  ;   Verifies supervisor termination and the worker's final closed message, ignoring queued PCM
  ;   blocks.
  (define (await-close e probe)
    (check-not-false (sync/timeout 5 (thread-dead-evt (effects-engine-worker e))))
    (let loop ()
      (define result (sync/timeout 0 probe))
      (cond [(bytes? result) (loop)] [else (check-eq? result 'closed)])))

  (test-case
    "one worker survives warm-up restart, discards old effects and replaces the active voice"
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

  (for ([mode (in-list '(music-start christmas-start))])
    (test-case (format "~a reports stream start after its first successful score write" mode)
      (define christmas? (eq? mode 'christmas-start))
      (define-values (e reports probe) (setup mode #:music? #f #:christmas? christmas?))
      (place-channel-put probe 'continue)
      (await-report reports 'ready)
      (define muted (sync/timeout 5 probe))
      (check-pred bytes? muted)
      (check-true (for/and ([b (in-bytes muted)]) (zero? b)))
      (check-false (sync/timeout 0 reports))
      (define requested (monotonic))
      (effects-configure-music! e #t)
      (define timeout (handle-evt (alarm-evt (+ requested 5000) #t) (lambda (_) #f)))
      (let await-note-write ()
        (define message (sync timeout probe))
        (cond [(bytes? message) (await-note-write)]
              [(not (eq? message 'writing-first-note))
               (error 'music-start "expected the first note write, got ~e" message)]))
      (check-false (sync/timeout 0 reports))
      (place-channel-put probe 'continue)
      (define started (await-report reports 'music-started))
      (check-true (<= requested started (+ (monotonic) 100)))
      (define note (sync/timeout 5 probe))
      (check-pred bytes? note)
      (check-true (for/or ([b (in-bytes note)]) (not (zero? b))))
      (when christmas?
        (define mixer (make-music-mixer (load-music-bank) #:christmas-mods (list (load-mod
                                                                                  rudolph))))
        (mixer-set-christmas! mixer #t)
        (check-equal? note (mixer-render mixer pcm-block-frames 1 1)))
      (check-pred bytes? (sync/timeout 5 probe))
      (check-false (sync/timeout 0 reports))
      (effects-close! e)
      (await-close e probe)))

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
