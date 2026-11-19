#lang racket/base

;;; Tools / Racket / Original Music Render and Playback Probe

;; Renders the original IK+ music outside the GUI for listening, register tracing and comparison with
;; reference captures. The command can write a stereo WAV file or play through the live PCM backend,
;; with an optional schedule of sound effects mixed alongside the music.
;;
;; The sequencer services music at 50 Hz and the mixer produces 48 kHz signed 16-bit stereo PCM. A
;; solo selector isolates one of the four music voices or the independent effect voice. Optional
;; effect JSON rows identify a 48 kHz output-frame offset, effect ID, Paula period and volume; the
;; script rejects unsorted or out-of-range events before playback. Register traces are CSV rows of
;; frame, voice, register and value.
;;
;; The command-line entry point selects --wav or --live, duration, gains, solo voice and optional
;; effect/trace files. It drives the mixer in PCM blocks, splitting at scheduled effect boundaries,
;; and closes the output backend after the last block. This makes the original score and effect
;; arbitration inspectable without application timing or scene transitions.

(require json racket/cmdline racket/file
         "../../audio/music-bank.rkt" "../../audio/music-mixer.rkt"
         "../../audio/pcm-backend.rkt" "../../audio/sample-bank.rkt")

; output : (or/c #f path-string?)
;   Optional WAV destination for offline music rendering.
(define output #f)

; live? : boolean?
;   Whether to play the generated music through the native audio device.
(define live? #f)

; seconds : (or/c #f (and/c real? positive?))
;   Optional playback/render duration in seconds when a tick count is not supplied.
(define seconds #f)

; ticks : (or/c #f exact-positive-integer?)
;   Optional number of 50 Hz music ticks to render, taking precedence over seconds.
(define ticks #f)

; solo : (or/c #f (integer-in 0 4))
;   Optional voice to isolate: original music voices 0 through 3, or effects voice 4.
(define solo #f)

; trace-path : (or/c #f path-string?)
;   Optional CSV destination for emulated Paula register writes.
(define trace-path #f)

; effect-script : (or/c #f path-string?)
;   Optional JSON path scheduling effects during the music render.
(define effect-script #f)

; gain : (real-in 0 1)
;   Linear master gain applied to the mixed output.
(define gain 1/4)

; music-gain : (real-in 0 1)
;   Additional linear gain applied to the music voices.
(define music-gain 1)
(command-line
 #:program "music-smoke.rkt"
 #:once-each
 [("--wav") path "Write a stereo WAV file" (set! output path)]
 [("--live") "Play through the default audio device" (set! live? #t)]
 [("--seconds") value "Duration in seconds" (set! seconds (string->number value))]
 [("--ticks") value "Duration in 50 Hz music services" (set! ticks (string->number value))]
 [("--solo") value "Hear music voice 0..3, or effects voice 4" (set! solo (string->number value))]
 [("--trace") path "Stream music register writes to CSV" (set! trace-path path)]
 [("--effect-script") path "JSON array of frame/id/period/volume effect events"
                      (set! effect-script path)]
 [("--gain") value "Master gain, 0..1" (set! gain (string->number value))]
 [("--music-gain") value "Music gain, 0..1" (set! music-gain (string->number value))])
(unless (and (not (eq? (and output #t) live?))
             (or output live?)
             (not (and seconds ticks))
             (or (not seconds) (and (real? seconds) (> seconds 0)))
             (or (not ticks) (and (exact-integer? ticks) (> ticks 0)))
             (or (not solo) (and (exact-integer? solo) (<= 0 solo 4)))
             (real? gain) (<= 0 gain 1)
             (real? music-gain) (<= 0 music-gain 1))
  (error 'music-smoke
         "choose exactly one of --wav or --live; use one positive duration and valid gains/solo"))
(when (and output (file-exists? output))
  (error 'music-smoke "refusing to overwrite ~a" output))
(when (and trace-path (or (file-exists? trace-path)
                          (and output (equal? (path->complete-path trace-path)
                                              (path->complete-path output)))))
  (error 'music-smoke "trace path exists or conflicts with WAV output: ~a" trace-path))

; frames : exact-nonnegative-integer?
;   Total 48 kHz output frames computed from the requested tick count or duration.
(define frames (if ticks (* ticks 960)
                   (inexact->exact (round (* (or seconds 30) output-rate)))))

; events : (listof (hash/c symbol? jsexpr?))
;   Effect events loaded from the optional JSON script, or an empty schedule.
(define events
  (if effect-script
      (call-with-input-file effect-script read-json)
      '()))
(unless (list? events) (error 'music-smoke "effect script must be a JSON array"))
(for ([row (in-list events)] [previous (in-list (cons -1 (map (lambda (e) (hash-ref e
                                                                                    'frame
                                                                                    -1))
                                                              events)))])
  (unless (and (hash? row)
               (let ([frame (hash-ref row 'frame #f)]
                     [id (hash-ref row 'id #f)]
                     [period (hash-ref row 'period #f)]
                     [volume (hash-ref row 'volume #f)])
                 (and (exact-integer? frame) (<= previous frame) (< frame frames)
                      (memv id effect-ids) (exact-integer? period) (<= 292 period 427)
                      (exact-integer? volume) (<= 0 volume 64))))
    (error 'music-smoke "invalid, unsorted, or out-of-range effect event: ~e" row)))

; effect-bank : (or/c #f (hash/c (cons/c (integer-in 0 17) (integer-in 292 427)) bytes?))
;   Prepared effect samples when the schedule contains events, otherwise #f.
(define effect-bank (and (pair? events) (prepare-effect-bank)))

; trace-port : (or/c #f output-port?)
;   Open CSV output port for register tracing, or #f when tracing is disabled.
(define trace-port (and trace-path (open-output-file trace-path #:exists 'error)))

; trace-write : exact-nonnegative-integer? (integer-in 0 4) symbol? exact-nonnegative-integer? ->
;     void?
;   Writes one frame/voice/register/value observation to the optional trace CSV.
(define (trace-write frame voice register value)
  (when trace-port (fprintf trace-port "~a,~a,~a,~a\n" frame voice register value)))

; mixer : music-mixer?
;   Original IK+ music mixer configured for optional solo-voice output and register tracing.
(define mixer
  (make-music-mixer (load-music-bank) #:solo solo
                    #:trace (and trace-port trace-write)))
(mixer-set-music-gain! mixer music-gain)

(dynamic-wind
 void
 (lambda ()
   (when trace-port (displayln "frame,voice,register,value" trace-port))
   (define backend (open-pcm-backend #:file output #:buffer-ms 180))
   (dynamic-wind
    void
    (lambda ()
      (define channels (pcm-backend-channels backend))
      (define write! (pcm-backend-write! backend))
      (define started (current-inexact-monotonic-milliseconds))
      (when live?
        (write! (make-bytes (* 2 channels pcm-block-frames 3))))
      (let loop ([frame 0] [pending events])
        (when (< frame frames)
          (define rest
            (let apply-events ([pending pending])
              (if (and (pair? pending) (= (hash-ref (car pending) 'frame) frame))
                  (let* ([row (car pending)]
                         [clip (hash-ref effect-bank
                                         (cons (hash-ref row 'id) (hash-ref row 'period)))])
                    (mixer-start-effect! mixer clip 0 (hash-ref row 'volume))
                    (trace-write frame 3 'effect-start (hash-ref row 'id))
                    (apply-events (cdr pending)))
                  pending)))
          (define next-event (if (pair? rest) (hash-ref (car rest) 'frame) frames))
          (define count (min pcm-block-frames (- frames frame) (- next-event frame)))
          (write! (mixer-render mixer count channels gain))
          (when live?
            (define deadline (+ started (/ (* (+ frame count) 1000.0) output-rate)))
            (sleep (max 0 (/ (- deadline (current-inexact-monotonic-milliseconds)) 1000.0))))
          (loop (+ frame count) rest)))
      (when live? (sleep 0.05)))
    (lambda () ((pcm-backend-close! backend)))))
 (lambda () (when trace-port (close-output-port trace-port))))
(printf "Music ~a: ~a frames (~a seconds)~n"
        (if live? "playback" "WAV") frames (/ frames output-rate))
