#lang racket/base

;;; Highscore / Session
;; Browser scrolling, initials input, timeout and finalization.

(require "fighters.rkt" "table.rkt" "../fight/bank.rkt" "../game/number.rkt"
         "../fight/session.rkt" "../fight/state.rkt" "../game/service-context.rkt")

(provide make-highscore-browser make-highscore-entry highscore-step! highscore-finalize!
         highscore-disarm! highscore-presented-view highscore-browsing? highscore-refresh-table!
         (struct-out highscore-session) (struct-out initials-entry) (struct-out highscore-view))

(struct initials-entry (id score slot outcome index glyph position accepted fire-down? finalized?)
  #:mutable #:transparent)
;; id : string?
;;   Id retained by the initials entry record.
;; score : exact-nonnegative-integer?
;;   Score retained by the initials entry record.
;; slot : exact-nonnegative-integer?
;;   Slot retained by the initials entry record.
;; outcome : symbol?
;;   Outcome retained by the initials entry record.
;; index : exact-nonnegative-integer?
;;   Index retained by the initials entry record.
;; glyph : exact-nonnegative-integer?
;;   Glyph retained by the initials entry record.
;; position : exact-nonnegative-integer?
;;   Position retained by the initials entry record.
;; accepted : bytes?
;;   Accepted retained by the initials entry record.
;; fire-down? : boolean?
;;   Whether fire down.
;; finalized? : boolean?
;;   Whether finalized.
(struct highscore-session (fight table entry phase hold tick master wraps frame-wait repeat
                                 first-row displayed-row cursor-line blue-over? border-ticks)
  #:mutable #:transparent)
;; fight : fight-state?
;;   Fight retained by the highscore session record.
;; table : (vectorof score-row?)
;;   Table retained by the highscore session record.
;; entry : (or/c #f initials-entry?)
;;   Entry retained by the highscore session record.
;; phase : (or/c #f symbol?)
;;   Phase retained by the highscore session record.
;; hold : exact-integer?
;;   Hold in this model’s service ticks.
;; tick : exact-integer?
;;   Tick in this model’s service ticks.
;; master : exact-integer?
;;   Master retained by the highscore session record.
;; wraps : exact-integer?
;;   Wraps retained by the highscore session record.
;; frame-wait : exact-integer?
;;   Frame wait retained by the highscore session record.
;; repeat : exact-integer?
;;   Repeat retained by the highscore session record.
;; first-row : exact-integer?
;;   First row retained by the highscore session record.
;; displayed-row : exact-integer?
;;   Displayed row retained by the highscore session record.
;; cursor-line : (or/c #f exact-integer?)
;;   Cursor line retained by the highscore session record.
;; blue-over? : boolean?
;;   Whether blue over.
;; border-ticks : (or/c #f exact-integer?)
;;   Border ticks retained by the highscore session record.
(struct highscore-view (frame rows first-row blue-over? border-ticks cursor-line
                              position glyph color accepted)
  #:transparent)
;; frame : fight-display?
;;   Frame retained by the highscore view record.
;; rows : (or/c #f (listof score-row?))
;;   Rows retained by the highscore view record.
;; first-row : exact-integer?
;;   First row retained by the highscore view record.
;; blue-over? : boolean?
;;   Whether blue over.
;; border-ticks : (or/c #f exact-integer?)
;;   Border ticks retained by the highscore view record.
;; cursor-line : (or/c #f exact-integer?)
;;   Cursor line retained by the highscore view record.
;; position : (or/c #f exact-integer?)
;;   Position retained by the highscore view record.
;; glyph : (or/c #f exact-integer?)
;;   Glyph retained by the highscore view record.
;; color : exact-nonnegative-integer?
;;   Color retained by the highscore view record.
;; accepted : (or/c #f bytes?)
;;   Accepted retained by the highscore view record.

; new-session : any/c any/c [any/c] -> highscore-session?
;   Returns new session for the supplied state or lookup arguments.
(define (new-session fight table [entry #f])
  (highscore-session fight table entry #f 0 0 (fight-state-master fight) 0 0 0
                     0 0 #f #f #f))

; make-highscore-browser : any/c any/c -> any/c
;   Creates highscore browser for the supplied arguments.
(define (make-highscore-browser table fight)
  (define session (new-session fight table))
  (begin-browsing! session)
  session)

; make-highscore-entry : any/c any/c any/c any/c any/c -> any/c
;   Creates highscore entry for the supplied arguments.
(define (make-highscore-entry table fight id slot total)
  (define score (arithmetic-shift total -8))
  (define candidate (prepare-highscore-candidate table id score))
  (define outcome (score-candidate-outcome candidate))
  (define entry
    (initials-entry id score slot outcome (score-candidate-index candidate)
                    #x11 0 dot-initials #f #f))
  (define session (new-session fight (score-candidate-table candidate) entry))
  (for ([marker-slot (in-range 2)])
    (set-fighter-marker-ticks! (fighter-at fight marker-slot) 30))
  (case outcome
    [(qualified) (hold-phase! session 'qualify-message 200)]
    [(rejected) (hold-phase! session 'reject-message 200)]
    [else (begin-practice-message! session)])
  session)

; hold-phase! : any/c any/c any/c -> any/c
;   Applies hold phase to the supplied mutable state.
(define (hold-phase! s phase ticks)
  (set-highscore-session-phase! s phase)
  (set-highscore-session-hold! s ticks))

; begin-practice-message! : any/c -> any/c
;   Starts practice message in the supplied mutable state.
(define (begin-practice-message! s)
  (define state (highscore-session-fight s))
  (for ([slot (in-range 2)])
    (deactivate-score-fighter! state slot))
  (hold-phase! s 'practice-message 150))

; highscore-browsing? : any/c -> any/c
;   Tests whether highscore browsing holds for the supplied state.
(define (highscore-browsing? s)
  (and s (memq (highscore-session-phase s) '(browse-auto browse-manual)) #t))

; highscore-refresh-table! : any/c any/c -> void?
;   Applies highscore refresh table to the supplied mutable state.
(define (highscore-refresh-table! s table)
  (when (highscore-browsing? s) (set-highscore-session-table! s table)))

; restart-display-clock! : any/c -> any/c
;   Applies restart display clock to the supplied mutable state.
(define (restart-display-clock! s)
  (set-highscore-session-wraps! s 0)
  (set-highscore-session-master! s (bitwise-and (highscore-session-master s) 15)))

; begin-browsing! : any/c -> any/c
;   Starts browsing in the supplied mutable state.
(define (begin-browsing! s)
  (define state (highscore-session-fight s))
  (set-highscore-session-blue-over?! s (prepare-score-browser! state))
  (restart-display-clock! s)
  (set-highscore-session-first-row! s 49)
  (set-highscore-session-displayed-row! s 49)
  (publish-score-fighters! state #f)
  ;; The original preloads 10 for its first publication and 6 for the next.
  (set-highscore-session-frame-wait! s 6)
  (hold-phase! s 'browse-auto 0))

; begin-initials! : any/c -> any/c
;   Starts initials in the supplied mutable state.
(define (begin-initials! s)
  (define entry (highscore-session-entry s))
  (define-values (first line) (highscore-candidate-viewport (initials-entry-index entry)))
  (set-highscore-session-first-row! s first)
  (set-highscore-session-displayed-row! s first)
  (set-highscore-session-cursor-line! s line)
  (set-highscore-session-border-ticks! s 0)
  (place-initials-fighter! (highscore-session-fight s) (initials-entry-slot entry) #x30)
  (restart-display-clock! s)
  (hold-phase! s 'initials-setup 0))

; highscore-disarm! : any/c -> void?
;   Applies highscore disarm to the supplied mutable state.
(define (highscore-disarm! s)
  (when (and s (highscore-session-entry s))
    (set-initials-entry-fire-down?! (highscore-session-entry s) #t)))

; highscore-finalize! : any/c -> any/c
;   Applies highscore finalize to the supplied mutable state.
(define (highscore-finalize! s)
  (define entry (and s (highscore-session-entry s)))
  (and entry (not (initials-entry-finalized? entry))
       (let ([accepted (and (eq? (initials-entry-outcome entry) 'qualified)
                            (initials-entry-accepted entry))])
         (set-initials-entry-finalized?! entry #t)
         (when accepted
           (set-highscore-session-table!
            s (set-highscore-initials (highscore-session-table s)
                                      (initials-entry-index entry) accepted)))
         (score-attempt (initials-entry-id entry) (initials-entry-score entry) accepted))))

; acknowledge! : any/c any/c -> any/c
;   Applies acknowledge to the supplied mutable state.
(define (acknowledge! s entry)
  (define attempt (highscore-finalize! s))
  (place-initials-fighter! (highscore-session-fight s) (initials-entry-slot entry) #x31)
  (restart-display-clock! s)
  (hold-phase! s 'acknowledge-setup 0)
  attempt)

; fire-down? : any/c -> any/c
;   Tests whether fire down holds for the supplied state.
(define (fire-down? code) (bitwise-bit-set? code 4))

; poll-initials! : any/c any/c boolean? -> any/c
;   Applies poll initials to the supplied mutable state.
(define (poll-initials! s code armed?)
  (define entry (highscore-session-entry s))
  (cond
    [(>= (s8 (highscore-session-wraps s)) 10) (acknowledge! s entry)]
    [(not armed?) (highscore-disarm! s) #f]
    [(fire-down? code)
     (cond
       [(initials-entry-fire-down? entry) #f]
       [else
        (set-initials-entry-fire-down?! entry #t)
        (define position (initials-entry-position entry))
        (define accepted (bytes-copy (initials-entry-accepted entry)))
        (bytes-set! accepted position (initials-entry-glyph entry))
        (set-initials-entry-accepted! entry (bytes->immutable-bytes accepted))
        (set-initials-entry-glyph! entry #x11)
        (set-highscore-session-repeat! s 0)
        (set-highscore-session-master! s (bitwise-and (highscore-session-master s) 7))
        (if (= position 2)
            (acknowledge! s entry)
            (begin
              (set-initials-entry-position! entry (add1 position))
              (set-highscore-session-wraps! s (bitwise-and (highscore-session-wraps s) 3))
              #f))])]
    [else
     (set-initials-entry-fire-down?! entry #f)
     (when (>= (s8 (highscore-session-repeat s)) 5)
       (set-highscore-session-repeat! s 0)
       (define delta (cond [(not (bitwise-bit-set? code 2)) -1]
                           [(not (bitwise-bit-set? code 3)) 1]
                           [else 0]))
       (set-initials-entry-glyph!
        entry (+ #x10 (modulo (+ (- (initials-entry-glyph entry) #x10) delta) 27))))
     #f]))

; frame-due? : any/c -> boolean?
;   Tests whether frame due holds for the supplied state.
(define (frame-due? s)
  (define state (highscore-session-fight s))
  (define threshold (bank-u8 (fight-state-bank state) 'speed (+ #x65a0 (fight-speed state))))
  (cond [(> (highscore-session-frame-wait s) threshold)
         (set-highscore-session-frame-wait! s 0)
         #t]
        [else #f]))

; finish-scene! : any/c -> symbol?
;   Completes scene in the supplied mutable state.
(define (finish-scene! s)
  (hold-phase! s 'done 0)
  'title)

; browse-step! : any/c any/c -> any/c
;   Applies browse step to the supplied mutable state.
(define (browse-step! s direction)
  (set-highscore-session-displayed-row! s (highscore-session-first-row s))
  (publish-score-fighters! (highscore-session-fight s) #f #:animate? #t)
  (define row (highscore-session-first-row s))
  (define wraps (s8 (highscore-session-wraps s)))
  (case (highscore-session-phase s)
    [(browse-auto)
     (cond [(or direction (zero? row))
            (if (>= wraps 5) (finish-scene! s)
                (begin (hold-phase! s 'browse-manual 0) #f))]
           [(>= wraps 4) (finish-scene! s)]
           [else (set-highscore-session-first-row! s (sub1 row)) #f])]
    [else
     (set-highscore-session-first-row!
      s (case direction [(up) (max 0 (sub1 row))] [(down) (min 49 (add1 row))] [else row]))
     (and (>= wraps 5) (finish-scene! s))]))

; highscore-step! : any/c any/c [#:scroll any/c] [#:armed? boolean?] [#:scenery-step! any/c] ->
;     any/c
;   Applies highscore step to the supplied mutable state.
(define (highscore-step! s code #:scroll [direction #f] #:armed? [armed? #t]
                         #:scenery-step! [scenery-step! void])
  (define state (highscore-session-fight s))
  (define entry (highscore-session-entry s))
  (define phase (highscore-session-phase s))
  (set-highscore-session-tick! s (add1 (highscore-session-tick s)))
  (define master (u8 (add1 (highscore-session-master s))))
  (set-highscore-session-master! s master)
  (set-fight-state-master! state master)
  (tick-fight-feedback! state)
  (if (procedure-arity-includes? scenery-step! 1)
      (scenery-step! (service-context master 4 (and (highscore-session-border-ticks s) #t)))
      (scenery-step!))
  (tick-fight-markers! state)
  (when (zero? master) (set-highscore-session-wraps! s (u8 (add1 (highscore-session-wraps s)))))
  (set-highscore-session-repeat! s (u8 (add1 (highscore-session-repeat s))))
  (set-highscore-session-frame-wait! s (u8 (add1 (highscore-session-frame-wait s))))
  (define border (highscore-session-border-ticks s))
  (when border (set-highscore-session-border-ticks! s (add1 border)))
  (when (positive? (highscore-session-hold s))
    (set-highscore-session-hold! s (sub1 (highscore-session-hold s))))
  (case phase
    [(qualify-message reject-message practice-message)
     (cond [(frame-due? s)
            (publish-score-fighters! state (case phase
                                             [(qualify-message) #x12]
                                             [(reject-message) #x13]
                                             [else #x14]))
            (cond [(positive? (highscore-session-hold s)) #f]
                  [(eq? phase 'qualify-message) (begin-initials! s) #f]
                  [(eq? phase 'reject-message) (begin-practice-message! s) #f]
                  [else
                   (begin-browsing! s)
                   (highscore-finalize! s)])]
           [else #f])]
    [(initials-setup)
     (when (frame-due? s)
       (publish-score-fighters! state #f)
       (set-highscore-session-repeat! s 0)
       (set-highscore-session-wraps! s 0)
       (set-initials-entry-fire-down?! entry (or (not armed?) (fire-down? code)))
       (hold-phase! s 'initials 0))
     #f]
    [(initials) (poll-initials! s code armed?)]
    [(acknowledge-setup after-entry-setup)
     (when (frame-due? s)
       (publish-score-fighters! state #f)
       (if (eq? phase 'acknowledge-setup)
           (hold-phase! s 'acknowledge 40)
           (hold-phase! s 'after-entry 100)))
     #f]
    [(acknowledge)
     (when (zero? (highscore-session-hold s))
       (place-initials-fighter! state (initials-entry-slot entry) #x30)
       (restart-display-clock! s)
       (hold-phase! s 'after-entry-setup 0))
     #f]
    [(after-entry)
     (cond [(positive? (highscore-session-hold s)) #f]
           [else
            (when (positive? (fighter-human (fighter-at state (initials-entry-slot entry))))
              (deactivate-score-fighter! state (initials-entry-slot entry)))
            (and (>= (s8 (highscore-session-wraps s)) 2) (finish-scene! s))])]
    [(browse-auto browse-manual) (and (frame-due? s) (browse-step! s direction))]
    [else #f]))

; highscore-presented-view : any/c -> highscore-view?
;   Returns highscore presented view for the supplied state or lookup arguments.
(define (highscore-presented-view s)
  (define state (highscore-session-fight s))
  (define entry (highscore-session-entry s))
  (define phase (highscore-session-phase s))
  (define row (highscore-session-displayed-row s))
  (define selection? (memq phase '(initials acknowledge-setup)))
  (define table? (or (highscore-browsing? s)
                     (and (highscore-session-border-ticks s) (not (eq? phase 'initials-setup)))))
  (highscore-view
   (fight-presented-frame state)
   (and table? (highscore-visible-rows (highscore-session-table s) row))
   row (highscore-session-blue-over? s) (highscore-session-border-ticks s)
   (and selection? (highscore-session-cursor-line s))
   (and selection? (initials-entry-position entry))
   (and selection? (initials-entry-glyph entry))
   (cond [(eq? phase 'acknowledge-setup) 9]
         [(< (bitwise-and (highscore-session-master s) 31) 24) 4]
         [else 8])
   (and selection? (initials-entry-accepted entry))))
