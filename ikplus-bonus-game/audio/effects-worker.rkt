#lang racket/base

(require racket/place
         "pcm-backend.rkt"
         "protocol.rkt"
         "sample-bank.rkt")

(provide start-effects-worker run-effects-worker)

(define (start-effects-worker channel)
  (with-handlers ([exn:fail?
                   (lambda (e)
                     (place-channel-put channel (list 'unavailable (exn-message e))))])
    (define bank (prepare-effect-bank))
    (define backend (open-pcm-backend))
    (dynamic-wind
      void
      (lambda ()
        (define prime-ms (pcm-backend-prime-ms backend))
        (when (positive? prime-ms)
          ;; Start Core Audio with silence, then leave two device callbacks
          ;; worth of headroom. Use the native stream as the playback clock.
          (define channels (pcm-backend-channels backend))
          (define elapsed (+ prime-ms pcm-block-ms))
          ((pcm-backend-write! backend)
           (make-bytes (* (quotient (* elapsed output-rate) 1000) 2 channels)))
          (sleep (/ (- elapsed 30) 1000.0)))
        (run-effects-worker channel backend bank))
      (pcm-backend-close! backend))))

;; Normal GUI timer jitter plus one PCM block fits in 30 ms. Preserve
;; transients in that window. Catch up to the intended sample position
;; after a real stall, and discard clips that would already be over.
(define (start-frame command time)
  (define late (- time (play-effect-due-ms command)))
  (if (<= late 30)
      0
      (inexact->exact (floor (* late (/ output-rate 1000))))))

;; The worker owns the device and writes at most one block per service.
;; Driver buffering can retain audio already submitted, so avoid feeding
;; future blocks. The worker never blocks the GUI on device operations.
(define (run-effects-worker channel backend bank)
  (define write! (pcm-backend-write! backend))
  (define channels (pcm-backend-channels backend))
  (define generation 0)
  (define gain 1/4)
  (define tracing? #f)
  (define play #f)
  (define last-sequence 0)
  (define samples #f)
  (define cursor 0)
  (define continuous? (positive? (pcm-backend-prime-ms backend)))
  (define submitted-through
    (if continuous? (+ (current-inexact-monotonic-milliseconds) 30) 0.0))
  (define tail 0)
  (define silence (make-bytes (* pcm-block-frames 2 channels)))
  (define (now) (current-inexact-monotonic-milliseconds))
  (define (next-write) (- submitted-through (if continuous? 20 pcm-block-ms)))
  (define (write-block! block)
    (define started (now))
    (write! block)
    ;; Supply one block of headroom for a device callback. Use the stream
    ;; clock to avoid accumulating a gap every time an alarm wakes late.
    (set! submitted-through (+ (max submitted-through started) pcm-block-ms)))
  (define (trace! phase command detail)
    (when (and tracing? command)
      (place-channel-put channel (audio-output-event phase command (now) detail))))
  (define (receive! message)
    (cond
      [(eq? message 'shutdown) #f]
      [(playback-state? message)
       (define new-generation (playback-state-generation message))
       (define new-play (playback-state-play message))
       (when (>= new-generation generation)
         (set! tracing? (playback-state-tracing? message))
         (set! gain (playback-state-gain message))
         (when (> new-generation generation)
           (trace! 'cleared play new-generation)
           (set! generation new-generation)
           (set! play #f)
           (set! samples #f))
         (when (and new-play (= (play-effect-generation new-play) generation)
                    (> (play-effect-sequence new-play) last-sequence))
           (set! last-sequence (play-effect-sequence new-play))
           (trace! 'received new-play #f)
           (trace! 'replaced play (play-effect-sequence new-play))
           (set! play new-play)
           (set! samples #f)
           (set! cursor 0)))
       (place-channel-put channel 'accepted)
       #t]
      [else (error 'run-effects-worker "bad playback message: ~e" message)]))

  (define (service!)
    (define first? (and play (not samples)))
    (when first?
      (define intent (play-effect-intent play))
      (set! samples (hash-ref bank (cons (effect-intent-id intent)
                                        (effect-intent-period intent))))
      (set! cursor (start-frame play (now)))
      (when (>= (* 2 cursor) (bytes-length samples))
        (trace! 'stale play cursor)
        (set! samples #f)
        (set! play #f)))
    (cond
      [samples
       (define block
         (scale-pcm-block samples cursor pcm-block-frames channels
                          (* gain (/ (effect-intent-volume (play-effect-intent play)) 64))
                          #:pad? #t))
       (when first? (trace! 'submit play cursor))
       (write-block! block)
       ;; Allow the native renderer to consume a partial device callback
       ;; at the end of the sample, including when it is replaced or muted.
       (set! tail 10)
       (set! cursor (+ cursor pcm-block-frames))
       (when (>= (* 2 cursor) (bytes-length samples))
         (set! play #f)
         (set! samples #f))]
      [(or continuous? (positive? tail))
       (write-block! silence)
       (when (positive? tail) (set! tail (sub1 tail)))]))

  (place-channel-put channel (list 'ready (pcm-backend-driver backend) channels))
  (let loop ()
    (define due
      (cond [(or continuous? (positive? tail)) (next-write)]
            [play (max (next-write) (play-effect-due-ms play))]
            [else #f]))
    (define message
      (if due
          (sync (handle-evt (alarm-evt due #t) (lambda (_) #f)) channel)
          (sync channel)))
    (define keep-going?
      (let drain ([message message])
        (cond [(not message) #t]
              [(receive! message) (drain (sync/timeout 0 channel))]
              [else #f])))
    (when keep-going?
      (when (and (>= (now) (next-write))
                 (or (and play (>= (now) (play-effect-due-ms play)))
                     continuous? (and (not play) (positive? tail))))
        (if (and play (> (play-effect-due-ms play) (now)))
            (write-block! silence)
            (service!)))
      (loop))))
