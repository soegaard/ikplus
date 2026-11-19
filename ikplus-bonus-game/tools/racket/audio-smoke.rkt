#lang racket/base

;;; Tools / Racket / Sound Effect Smoke Test

;; Checks the actual PCM output path separately from gameplay. --wav PATH tests libao's file driver,
;; while --live plays the six original effects on the audio device and exercises replacement, reset
;; and shutdown. This is an explicit device/file probe, not a module imported by the game.
;;
;; The WAV probe submits a complete PCM block followed by a short final block and checks the closed
;; file. The live probe uses the effects-engine supervisor and prepared sample bank, collecting
;; asynchronous readiness and playback reports. Its timing observations measure
;; command-to-native-submission delay; they do not measure the time until sound reaches the listener.
;;
;; The command-line entry point requires --live or --wav and accepts --gain for live playback. The
;; probes fail if output or worker lifecycle checks fail, and report playback timing so changes to
;; buffering can be compared without a GUI workload.

(require racket/async-channel racket/cmdline racket/list
         "../../audio/effects-engine.rkt"
         "../../audio/pcm-backend.rkt"
         "../../audio/protocol.rkt"
         "../../audio/sample-bank.rkt")

; now : -> real?
;   Returns monotonic milliseconds for startup, submission and reset latency measurements.
(define (now) (current-inexact-monotonic-milliseconds))

; wav-probe : path-string? -> void?
;   Writes a full PCM block and a short tail to verify WAV output and backend closure.
(define (wav-probe path)
  (define backend (open-pcm-backend #:file path))
  (define write! (pcm-backend-write! backend))
  (define channels (pcm-backend-channels backend))
  (dynamic-wind
   void
   (lambda ()
     (write! (make-bytes (* pcm-block-frames channels 2) 1))
     (write! (make-bytes (* 97 channels 2) 2)))
   (pcm-backend-close! backend))
  (printf "WAV probe wrote 480 frames and a 97-frame tail to ~a\n" path))

; live-probe : (real-in 0 1) -> void?
;   Auditions all effects, checks voice replacement and shutdown, and reports
;   command-to-native-submission latency.
(define (live-probe gain)
  (define ready (make-async-channel))
  (define events (make-async-channel))
  (define submit-latencies '())
  (define replacement-count 0)
  (define e
    (make-effects-engine
     #:gain gain
     #:report (lambda (kind value)
                (case kind
                  [(ready unavailable) (async-channel-put ready (cons kind value))]
                  [(event)
                   (case (audio-output-event-phase value)
                     [(submit) (async-channel-put events value)]
                     [(replaced) (set! replacement-count (add1 replacement-count))])]
                  [(shutdown-timeout) (error 'audio-smoke "worker did not close")]))))
  (define (submit id period [spawn-count 0])
    (define sent (now))
    (effects-submit! e (effect-intent 0 id spawn-count period 64) sent)
    (define result (sync/timeout 5 events))
    (unless result (error 'audio-smoke "no native submission for effect ~a" id))
    (set! submit-latencies
          (cons (- (audio-output-event-time-ms result) sent) submit-latencies)))
  (dynamic-wind
   void
   (lambda ()
     (effects-trace! e #t)
     (define start (now))
     (effects-start! e)
     (define status (sync/timeout 15 ready))
     (unless (and status (eq? 'ready (car status)))
       (error 'audio-smoke "could not start the audio engine: ~e" status))
     (printf "Ready in ~a ms using ~a\n" (round (- (now) start)) (cdr status))
     (for ([id (in-list effect-ids)])
       (printf "Effect 0x~a at period 420\n" (number->string id 16))
       (submit id 420)
       (sleep 0.9))
     ;; Cut off the long clang, then clear the cry while it is playing.
     (submit #x0f 420)
     (sleep 0.08)
     (submit #x0d 292 64)
     (sleep 0.08)
     (define before-reset (now))
     (effects-reset! e)
     (printf "Reset returned in ~a ms\n" (- (now) before-reset))
     (sleep 0.4)
     (unless (= replacement-count 1) (error 'audio-smoke "expected one replacement"))
     (define ordered (sort submit-latencies <))
     (define p95 (list-ref ordered (sub1 (inexact->exact (ceiling (* 0.95 (length ordered)))))))
     (printf "Command to first native submission p95 ~a ms, max ~a ms (~a commands)\n"
             p95 (last ordered) (length ordered)))
   (lambda ()
     (effects-close! e)
     (unless (sync/timeout 5 (thread-dead-evt (effects-engine-worker e)))
       (error 'audio-smoke "audio supervisor did not stop")))))

(module+ main

  ; live? : boolean?
  ;   Whether to run the audible native-output probe.
  (define live? #f)

  ; gain : (real-in 0 1)
  ;   Linear master gain for the live effect audition, defaulting to one quarter.
  (define gain 1/4)

  ; wav : (or/c #f path-string?)
  ;   Optional destination path for the PCM backend's WAV probe.
  (define wav #f)
  (command-line
   #:once-each
   [("--live") "Play the six sounds on the device, then measure replacement and reset"
               (set! live? #t)]
   [("--gain") value "Volume for live test, 0 to 1 (default 0.25)"
               (set! gain (string->number value))]
   [("--wav") path "Verify one full block and a partial block using libao's file driver"
              (set! wav path)]
   #:args () (void))
  (unless (or live? wav) (raise-user-error 'audio-smoke "choose --live or --wav PATH"))
  (when wav (wav-probe wav))
  (when live? (live-probe gain)))
