#lang racket/base

;;; Tools / Racket / Music Restart and Collection Probe

;; Exercises live audio continuity through repeated restart and garbage-collection cycles without a
;; GUI. The effects engine renders music to the actual device. Gain defaults to zero so the probe is
;; silent while still testing the renderer, output writes and queue reservations.
;;
;; Each iteration requests an effects-reset! reservation with #:before-gc? enabled, requires a
;; returned monotonic deadline, performs a garbage collection, then waits until shortly before the
;; reservation drains. The probe checks that the worker remains ready and reports the maximum
;; reservation-preparation and collection durations. These are host timings; readiness alone cannot
;; establish whether a listener heard a discontinuity.
;;
;; The script accepts --count for the number of cycles and --gain for audible playback. It waits for
;; asynchronous startup readiness and, on exit or failure, closes the engine and verifies that the
;; worker thread terminates within a bounded wait. It has no exported library functions.

(require racket/async-channel racket/cmdline "../../audio/effects-engine.rkt")

;; Runs real device reservations without a GUI. Gain zero keeps the probe
;; silent while exercising the music renderer and Core Audio writes.

; count : exact-positive-integer?
;   Number of restart/collection cycles requested for the audio stress test.
(define count 20)

; gain : (real-in 0 1)
;   Linear output gain; zero keeps the restart stress test silent while still exercising audio output.
(define gain 0)
(command-line
 #:program "music-restart-smoke.rkt"
 #:once-each
 [("--count") value "Number of reserve/GC/drain cycles"
              (set! count (string->number value))]
 [("--gain") value "Master gain, 0..1 (default 0)"
             (set! gain (string->number value))])
(unless (and (exact-positive-integer? count) (real? gain) (<= 0 gain 1))
  (error 'music-restart-smoke "use positive --count and --gain in 0..1"))

; reports : async-channel?
;   Asynchronous queue carrying audio readiness, event and diagnostic reports to the test driver.
(define reports (make-async-channel))

; engine : effects-engine?
;   Audio engine running music during repeated restart and garbage-collection checks.
(define engine
  (make-effects-engine #:gain gain #:music? #t
                       #:report (lambda (kind value)
                                  (async-channel-put reports (cons kind value)))))

; now : -> real?
;   Returns monotonic milliseconds for bounded waits and restart timing.
(define (now) (current-inexact-monotonic-milliseconds))
(dynamic-wind
 void
 (lambda ()
   (effects-start! engine)
   (define ready (sync/timeout 8 reports))
   (unless (and ready (eq? (car ready) 'ready))
     (error 'music-restart-smoke "audio worker did not become ready: ~e" ready))
   (define max-prepare-ms 0)
   (define max-gc-ms 0)
   (for ([index (in-range count)])
     (define began (now))
     (define reserve-end (effects-reset! engine #:before-gc? #t))
     (unless (real? reserve-end)
       (error 'music-restart-smoke "restart ~a lacked a reserve: ~a" index
              (effects-engine-status engine)))
     (set! max-prepare-ms (max max-prepare-ms (- (now) began)))
     (define gc-began (now))
     (collect-garbage)
     (set! max-gc-ms (max max-gc-ms (- (now) gc-began)))
     (sleep (max 0 (/ (- reserve-end 30 (now)) 1000.0)))
     (unless (eq? (effects-engine-status engine) 'ready)
       (error 'music-restart-smoke "audio worker stopped after restart ~a" index)))
   (printf "~a live restart reserves accepted; prepare max ~a ms; GC max ~a ms~n"
           count max-prepare-ms max-gc-ms))
 (lambda ()
   (effects-close! engine)
   (unless (sync/timeout 5 (thread-dead-evt (effects-engine-worker engine)))
     (error 'music-restart-smoke "audio worker did not close"))))
