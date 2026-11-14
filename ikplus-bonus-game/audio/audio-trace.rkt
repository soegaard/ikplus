#lang racket/base

(require racket/format racket/list racket/path "protocol.rkt")

(provide make-audio-trace audio-trace-model! audio-trace-program!
         audio-trace-output! save-audio-trace! set-audio-trace-scene!)

(struct audio-trace (rows [next #:mutable] [count #:mutable] [ordinal #:mutable] [scene #:mutable]))
(define (make-audio-trace #:scene [scene 'bonus])
  (audio-trace (make-vector 4096 #f) 0 0 0 scene))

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

(define (audio-trace-model! state tick generation phase id context source slot impact deflection delay)
  (record! state tick generation phase id context source slot impact deflection delay
           #f #f #f #f (current-inexact-monotonic-milliseconds) #f))

(define (audio-trace-program! state generation intent phase due)
  (record! state (effect-intent-tick intent) generation phase (effect-intent-id intent)
           #f #f #f #f #f #f (trace-spawn-count state intent) (effect-intent-period intent)
           #f due (current-inexact-monotonic-milliseconds) #f))

(define (audio-trace-output! state event)
  (define play (audio-output-event-play event))
  (define intent (play-effect-intent play))
  (record! state (effect-intent-tick intent) (play-effect-generation play)
           (audio-output-event-phase event) (effect-intent-id intent)
           #f #f #f #f #f #f (trace-spawn-count state intent) (effect-intent-period intent)
           (play-effect-sequence play) (play-effect-due-ms play)
           (audio-output-event-time-ms event) (audio-output-event-detail event)))

(define (trace-spawn-count state intent)
  (and (memq (audio-trace-scene state) '(bonus bomb))
       (effect-intent-spawn-count intent)))

(define (csv-value value)
  (cond [(not value) ""]
        [(and (real? value) (inexact? value)) (real->decimal-string value 3)]
        [else (format "~a" value)]))

;; The caller detaches the session before passing it to the writer thread.
(define (save-audio-trace! state requested)
  (thread
   (lambda ()
     (with-handlers ([exn:fail?
                      (lambda (e) (eprintf "IK+ could not save audio trace: ~a\n" (exn-message e)))])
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
                   (displayln "ordinal,tick,generation,phase,id,context,source,slot,impact,deflection,delay,spawned,period,sequence,due_ms,time_ms,detail,scene" out)
                   (define rows (audio-trace-rows state))
                   (define size (vector-length rows))
                   (define count (audio-trace-count state))
                   (define start (modulo (- (audio-trace-next state) count) size))
                   (for ([i (in-range count)])
                     (displayln
                      (apply string-append
                             (add-between (map csv-value (vector-ref rows (modulo (+ start i) size))) ","))
                      out)))
                 (lambda () (close-output-port out)))
               (eprintf "IK+ audio trace saved: ~a (~a events)\n" path (audio-trace-count state)))
             (try (add1 number))))))))
