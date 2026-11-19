#lang racket

;;; Diagnostics / Bounded GUI Event Recording

;; Records completed Racket GUI handler timings and application spans without writing to disk during
;; capture. It subscribes to the GUI logging payload described by Racket's eventspace logging
;; interface, alongside explicitly logged game events.
;;
;; A prefab gui-event contains epoch-millisecond start/end times and a name or metadata payload;
;; begin-only events are not completed spans. A receiver thread stores rows in a bounded ring,
;; overwriting oldest events. Optional scene, fight, campaign and input metadata determine which CSV
;; columns are emitted. These timestamps differ from the monotonic clocks used for game scheduling.
;;
;; start-gui-event-tracer creates the subscription/worker. trace-gui-span! publishes an application
;; measurement. finish-gui-event-tracer! stops the receiver, drains queued tail events and writes
;; chronological CSV with overwrite protection. discard-gui-event-tracer! retires an unfinished
;; recording without saving it.

(provide start-gui-event-tracer
         trace-gui-span!
         finish-gui-event-tracer!
         discard-gui-event-tracer!)

(require racket/format)

;; The GUI reports this prefab payload through Racket's logging system.
;; Defining the same prefab key lets us recognize the documented data type.
(struct gui-event (start end name) #:prefab)
;; start : real?
;;   Epoch milliseconds at callback entry.
;; end : (or/c #f real?)
;;   Epoch milliseconds at completion; #f denotes a begin-only event.
;; name : (or/c symbol? list?)
;;   Handler name or structured game metadata payload.

; capacity : exact-integer?
;   Maximum completed GUI spans retained before the trace ring overwrites its oldest entry.
(define capacity 16384)
(struct tracer (path receiver events next count worker metadata fight-metadata campaign-metadata
                     input-metadata)
  #:mutable)
;; path : path-string?
;;   Destination CSV path used when the recording is finished.
;; receiver : log-receiver?
;;   Logger subscription receiving both Racket GUI timings and IK+ spans.
;; events : (vectorof (or/c #f vector?))
;;   Ring of eight-element event-row vectors; #f marks an unused slot.
;; next : exact-nonnegative-integer?
;;   Ring-buffer slot that will receive the next completed event.
;; count : exact-nonnegative-integer?
;;   Number of valid retained events, capped at the ring capacity.
;; worker : (or/c #f thread?)
;;   Background thread consuming log packets into the ring; stopped before the final drain and write.
;; metadata : boolean?
;;   #t once any event includes scene/title metadata, enabling those CSV columns.
;; fight-metadata : boolean?
;;   #t once a fight event includes publication, phase or contact fields.
;; campaign-metadata : boolean?
;;   #t once a campaign event includes progression and bonus fields.
;; input-metadata : boolean?
;;   #t once an input event includes source assignment and controller sampling fields.

; remember-event! : tracer? (vector/c symbol? string? any/c (or/c #f symbol?)) -> void?
;   Stores a completed span and its metadata, replacing the oldest ring entry when full.
(define (remember-event! state packet)
  (define datum (vector-ref packet 2))
  (when (and (gui-event? datum)
             (real? (gui-event-start datum))
             (real? (gui-event-end datum)))
    (define index (tracer-next state))
    (define payload (gui-event-name datum))
    (define game-event? (eq? (vector-ref packet 3) 'ikplus))
    (define fight-fields (and game-event? (pair? payload) (pair? (cdr payload))
                              (eq? (cadr payload) 'fight-detail) (cddr payload)))
    (define campaign-fields
      (and game-event? (pair? payload) (pair? (cdr payload))
           (eq? (cadr payload) 'campaign-detail) (cddr payload)))
    (define input-fields
      (and game-event? (pair? payload) (pair? (cdr payload))
           (eq? (cadr payload) 'input-detail) (cddr payload)))
    (define fields (and game-event? (pair? payload)
                        (cond [fight-fields '(fight #f #f #f #f)]
                              [campaign-fields
                               (list (if (list-ref campaign-fields 4) 'bonus 'fight) #f #f #f #f)]
                              [input-fields #f]
                              [else (cdr payload)])))
    (when fields (set-tracer-metadata! state #t))
    (when fight-fields (set-tracer-fight-metadata! state #t))
    (when campaign-fields (set-tracer-campaign-metadata! state #t))
    (when input-fields (set-tracer-input-metadata! state #t))
    (define source (if game-event? "ikplus" "racket-gui"))
    ;; Only completed events are retained; begin-only records have end=#f.
    (vector-set! (tracer-events state) index
                 (vector (gui-event-start datum)
                         (gui-event-end datum)
                         source
                         (if (or fields input-fields) (car payload) payload)
                         fields fight-fields campaign-fields input-fields))
    (set-tracer-next! state (modulo (add1 index) capacity))
    (set-tracer-count! state (min capacity (add1 (tracer-count state))))))

; start-gui-event-tracer : path-string? -> tracer?
;   Starts a receiver thread that retains completed GUI spans in a bounded ring.
(define (start-gui-event-tracer path)
  ;; The GUI's own logs and our named spans use the same log receiver.
  ;; The receiver's background thread owns the ring while gameplay runs.
  (define receiver (make-log-receiver (current-logger) 'debug))
  (define state (tracer path receiver (make-vector capacity #f) 0 0 #f #f #f #f #f))
  (define worker
    (thread
     (lambda ()
       (let loop ()
         (remember-event! state (sync receiver))
         (loop)))))
  (set-tracer-worker! state worker)
  state)

; trace-gui-span! : (or/c #f tracer?) symbol? real? real? [(or/c #f (listof any/c))] [#:fight (or/c #f
;     (listof any/c))] [#:campaign (or/c #f (listof any/c))] [#:input (or/c #f (listof any/c))] ->
;     void?
;   Logs a completed span with optional scene, fight, campaign or input metadata.
(define (trace-gui-span! state name start-ms end-ms [fields #f] #:fight [fight-fields #f]
                         #:campaign [campaign-fields #f] #:input [input-fields #f])
  (when state
    ;; Epoch milliseconds match the timestamps from GUI's built-in logger.
    (log-message (current-logger) 'debug 'ikplus
                 (symbol->string name)
                 (gui-event start-ms end-ms
                            (cond [fight-fields (list* name 'fight-detail fight-fields)]
                                  [campaign-fields (list* name 'campaign-detail campaign-fields)]
                                  [input-fields (list* name 'input-detail input-fields)]
                                  [fields (cons name fields)]
                                  [else name]))
                 #f)))

; csv-field : any/c -> string?
;   Quotes a CSV field and doubles embedded quotation marks.
(define (csv-field value)
  (format "\"~a\"" (regexp-replace* #rx"\"" (format "~a" value) "\"\"")))

; finish-gui-event-tracer! : (or/c #f tracer?) -> void?
;   Retires the log receiver, drains its pending tail and writes a new CSV without overwriting.
(define (finish-gui-event-tracer! state)
  (when state
    ;; The writer runs only on game shutdown, outside the gameplay period.
    (kill-thread (tracer-worker state))
    ;; Drain the small pending tail without generating any more log records.
    (for ([_ (in-range 1024)])
      (define packet (sync/timeout 0 (tracer-receiver state)))
      (when packet (remember-event! state packet)))
    (define count (tracer-count state))
    (define start-index (modulo (- (tracer-next state) count) capacity))
    ;; Never overwrite an existing trace. Use distinct filenames per run.
    (call-with-output-file
        (tracer-path state)
      (lambda (out)
        (display "start_ms,end_ms,duration_ms,source,name" out)
        (when (tracer-metadata state)
          (display ",scene,title_stage,title_tick,preview_frame,frame_revision" out))
        (when (tracer-fight-metadata state)
          (display
           ",fight_tick,fight_frame,fight_phase,fight_round,attacker,target,attac\
k_index,hit_class" out))
        (when (tracer-campaign-metadata state)
          (display (string-append
                    ",campaign_generation,campaign_tick,campaign_round,nominal_bonus,played_bonus"
                    ",bonus_difficulty,participant,campaign_phase,totals,ball_difficulty,b\
omb_difficulty"
                    ",campaign_detail") out))
        (when (tracer-input-metadata state)
          (display (string-append
                    ",input_scene,input_sequence,input_generation,input_code,input_age_ms,\
input_detail"
                    ",input_player,input_device,input_sources,input_p1_code,input_p2_code,\
input_p3_code"
                    ",input_generations") out))
        (newline out)
        (for ([i (in-range count)])
          (define row (vector-ref (tracer-events state)
                                  (modulo (+ start-index i) capacity)))
          (define start (vector-ref row 0))
          (define end (vector-ref row 1))
          (fprintf out "~a,~a,~a,~a,~a"
                   (real->decimal-string start 3)
                   (real->decimal-string end 3)
                   (real->decimal-string (- end start) 3)
                   (csv-field (vector-ref row 2))
                   (csv-field (vector-ref row 3)))
          (when (tracer-metadata state)
            (for ([field (in-list (or (vector-ref row 4) '(#f #f #f #f #f)))])
              (fprintf out ",~a" (if field (csv-field field) ""))))
          (when (tracer-fight-metadata state)
            (for ([field (in-list (or (vector-ref row 5) '(#f #f #f #f #f #f #f #f)))])
              (fprintf out ",~a" (if field (csv-field field) ""))))
          (when (tracer-campaign-metadata state)
            (for ([field (in-list (or (vector-ref row 6) (make-list 12 #f)))])
              (fprintf out ",~a" (if field (csv-field field) ""))))
          (when (tracer-input-metadata state)
            (define fields (or (vector-ref row 7) '()))
            (for ([field (in-list (append fields (make-list (- 13 (length fields)) #f)))])
              (fprintf out ",~a" (if field (csv-field field) ""))))
          (newline out)))
      #:exists 'error)
    (eprintf "IK+ event trace saved: ~a (~a completed events)\n"
             (tracer-path state) count)))

; discard-gui-event-tracer! : (or/c #f tracer?) -> void?
;   Retires the trace worker without saving an unfinished recording.
(define (discard-gui-event-tracer! state)
  ;; A restart replaces an unfinished capture.  Stop its receiver without
  ;; writing a partial CSV so the next session begins at the restart marker.
  (when state
    (kill-thread (tracer-worker state))))

(module+ test
  (require rackunit racket/file racket/string)
  (test-case "Trace ring retains the newest completed spans in order"
    (define directory (make-temporary-file "ikplus-event-ring-~a" 'directory))
    (define path (build-path directory "events.csv"))
    (define worker (thread (lambda () (sync never-evt))))
    (define state
      (tracer path (make-log-receiver (current-logger) 'debug)
              (make-vector capacity #f) 0 0 worker #f #f #f #f))
    (dynamic-wind
     void
     (lambda ()
       (for ([tick (in-range (+ capacity 3))])
         (remember-event! state (vector 'debug "event" (gui-event tick (+ tick 1)
                                                                  'tick) 'ikplus)))
       (remember-event! state (vector 'debug "event" (gui-event 42 #f 'unfinished)
                                      'ikplus))
       (finish-gui-event-tracer! state)
       (check-true (thread-dead? worker))
       (define lines (file->lines path))
       (check-equal? (length lines) (add1 capacity))
       (check-true (string-prefix? (cadr lines) "3.000,4.000,1.000"))
       (check-exn exn:fail:filesystem:exists? (lambda () (finish-gui-event-tracer!
                                                          state))))
     (lambda () (kill-thread worker) (delete-directory/files directory))))
  (test-case "Discarding a trace retires its worker without writing"
    (define directory (make-temporary-file "ikplus-event-discard-~a" 'directory))
    (define path (build-path directory "discard.csv"))
    (define state (start-gui-event-tracer path))
    (discard-gui-event-tracer! state)
    (check-true (thread-dead? (tracer-worker state)))
    (check-false (file-exists? path))
    (delete-directory/files directory)))
