#lang racket/base

;;; Audio / Request-to-Output Trace

;; Correlates a sound's model request, application scheduling and worker output so collision-to-sound
;; delay can be inspected. The trace stores measurements; it does not schedule playback or change the
;; audio clocks.
;;
;; An audio-trace owns a bounded 4096-row ring with a monotonically increasing ordinal and scene
;; label. Rows combine simulation tick/context with monotonic millisecond timestamps, worker
;; generation and command sequence where available. Wrapping discards the oldest rows while
;; preserving event numbering.
;;
;; make-audio-trace creates a recording. audio-trace-model!, audio-trace-program! and
;; audio-trace-output! record the three stages; set-audio-trace-scene! updates the label.
;; save-audio-trace! writes chronological CSV rows. The application detaches a recording before
;; handing it to a writer thread so saving does not race with further recording.

(require racket/format racket/list racket/path "protocol.rkt")

(provide make-audio-trace audio-trace-model! audio-trace-program!
         audio-trace-output! save-audio-trace! set-audio-trace-scene!)

(struct audio-trace (rows [next #:mutable] [count #:mutable] [ordinal #:mutable] [scene #:mutable]))
;; rows : (vectorof (or/c #f list?))
;;   Ring of heterogeneous CSV row values; #f marks an unused slot.
;; next : exact-nonnegative-integer?
;;   Ring index at which the next event will be recorded.
;; count : exact-nonnegative-integer?
;;   Number of populated ring slots, capped at the ring capacity.
;; ordinal : exact-nonnegative-integer?
;;   Event sequence number, including events overwritten when the ring wraps.
;; scene : symbol?
;;   Scene label appended to each recorded event.

; make-audio-trace : [#:scene symbol?] -> audio-trace?
;   Allocates a 4,096-row ring buffer tagged with the scene being measured.
(define (make-audio-trace #:scene [scene 'bonus])
  (audio-trace (make-vector 4096 #f) 0 0 0 scene))

; record! : audio-trace? exact-nonnegative-integer? exact-nonnegative-integer? symbol?
;     exact-nonnegative-integer? (or/c #f symbol?) (or/c #f symbol?) (or/c #f
;     exact-nonnegative-integer?) (or/c #f exact-integer?) (or/c #f exact-nonnegative-integer?) (or/c
;     #f exact-nonnegative-integer?) (or/c #f exact-nonnegative-integer?) (or/c #f
;     exact-positive-integer?) (or/c #f exact-nonnegative-integer?) (or/c #f real?) real? any/c ->
;     void?
;   Appends a numbered timing row, overwriting the oldest row once the ring is full.
(define (record! state tick generation phase id context source slot impact deflection
                 delay spawned period sequence due time detail)
  (define ordinal (add1 (audio-trace-ordinal state)))
  (set-audio-trace-ordinal! state ordinal)
  (vector-set! (audio-trace-rows state) (audio-trace-next state)
               (list ordinal tick generation phase id context source slot impact deflection
                     delay spawned period sequence due time detail (audio-trace-scene state)))
  (define capacity (vector-length (audio-trace-rows state)))
  (set-audio-trace-next! state (modulo (add1 (audio-trace-next state)) capacity))
  (set-audio-trace-count! state (min capacity (add1 (audio-trace-count state)))))

; audio-trace-model! : (or/c #f audio-trace?) exact-nonnegative-integer? exact-nonnegative-integer?
;     symbol? (or/c #f byte?) (or/c #f symbol?) (or/c #f symbol?) (or/c #f exact-nonnegative-integer?)
;     (or/c #f exact-nonnegative-integer?) (or/c #f exact-nonnegative-integer?) (or/c #f
;     exact-nonnegative-integer?) -> void?
;   Records a model-side sound request with its collision context and current monotonic timestamp.
(define (audio-trace-model! state tick generation phase id context source slot impact
                            deflection delay)
  (record! state tick generation phase id context source slot impact deflection delay
           #f #f #f #f (current-inexact-monotonic-milliseconds) #f))

; audio-trace-program! : audio-trace? exact-nonnegative-integer? effect-intent? symbol? (or/c #f
;     real?) -> void?
;   Records a scheduled sound intent with its pitch period and playback deadline.
(define (audio-trace-program! state generation intent phase due)
  (record! state (effect-intent-tick intent) generation phase (effect-intent-id intent)
           #f #f #f #f #f #f (trace-spawn-count state intent) (effect-intent-period intent)
           #f due (current-inexact-monotonic-milliseconds) #f))

; audio-trace-output! : audio-trace? audio-output-event? -> void?
;   Records the worker's playback observation, including command sequence, generation and measured
;   output time.
(define (audio-trace-output! state event)
  (define play (audio-output-event-play event))
  (define intent (play-effect-intent play))
  (record! state (effect-intent-tick intent) (play-effect-generation play)
           (audio-output-event-phase event) (effect-intent-id intent)
           #f #f #f #f #f #f (trace-spawn-count state intent) (effect-intent-period intent)
           (play-effect-sequence play) (play-effect-due-ms play)
           (audio-output-event-time-ms event) (audio-output-event-detail event)))

; trace-spawn-count : audio-trace? effect-intent? -> (or/c #f exact-nonnegative-integer?)
;   Returns the intent's spawn count for ball or bomb traces; other scenes have no spawn column.
(define (trace-spawn-count state intent)
  (and (memq (audio-trace-scene state) '(bonus bomb))
       (effect-intent-spawn-count intent)))

; csv-value : any/c -> string?
;   Formats missing values as empty cells and inexact numbers to three decimal places.
(define (csv-value value)
  (cond [(not value) ""]
        [(and (real? value) (inexact? value)) (real->decimal-string value 3)]
        [else (format "~a" value)]))

;; The caller detaches the session before passing it to the writer thread.

; save-audio-trace! : audio-trace? path-string? -> thread?
;   The caller detaches the session before passing it to the writer thread.
(define (save-audio-trace! state requested)
  (thread
   (lambda ()
     (with-handlers ([exn:fail?
                      (lambda (e) (eprintf "IK+ could not save audio trace: ~a\n"
                                           (exn-message e)))])
       (define base (path->complete-path requested))
       (define directory (path-only base))
       (define name (path->string (file-name-from-path base)))
       (define parsed (regexp-match #rx"^(.+)(\\.[^.]+)$" name))
       (let try ([number 1])
         (define path
           (if (= number 1) base
               (build-path directory
                           (format "~a-~a~a" (if parsed (cadr parsed) name)
                                   number (if parsed (caddr parsed) "")))))
         (define out
           (with-handlers ([exn:fail:filesystem:exists? (lambda (_) #f)])
             (open-output-file path #:exists 'error)))
         (if out
             (begin
               (dynamic-wind
                void
                (lambda ()
                  (displayln
                   "ordinal,tick,generation,phase,id,context,source,slot,impact,deflectio\
n,delay,spawned,period,sequence,due_ms,time_ms,detail,scene" out)
                  (define rows (audio-trace-rows state))
                  (define size (vector-length rows))
                  (define count (audio-trace-count state))
                  (define start (modulo (- (audio-trace-next state) count) size))
                  (for ([i (in-range count)])
                    (displayln
                     (apply string-append
                            (add-between (map csv-value (vector-ref rows (modulo (+ start
                                                                                    i) size))) ","))
                     out)))
                (lambda () (close-output-port out)))
               (eprintf "IK+ audio trace saved: ~a (~a events)\n" path (audio-trace-count state)))
             (try (add1 number))))))))
