#lang racket/base

;;; High Scores / Browsing and Joystick Initials

;; Runs the original qualification messages, three-character initials editor, acknowledgement and
;; scrolling Top 50 browser. It uses a private fight presentation for the surrounding fighters,
;; leaving the completed campaign untouched.
;;
;; highscore-session retains the immutable working table, optional mutable initials-entry, phase/hold
;; counters, master-byte wraps and published scroll position. Initials use glyph bytes for space/A-Z
;; with dot placeholders, repeated left/right selection and release-gated Fire confirmation. Timing
;; separates 50 Hz services from speed-dependent fighter/table publications; wrap counts drive
;; entry/browser timeouts. highscore-view copies the visible rows, fighter frame, cursor and border
;; state for rendering.
;;
;; make-highscore-browser starts browsing; make-highscore-entry prepares a solo candidate.
;; highscore-step! services one tick and input. highscore-disarm! requires Fire release, and
;; highscore-finalize! emits at most one score-attempt. highscore-refresh-table! updates only a
;; browsing session; highscore-presented-view reads presentation without advancing it.

(require "fighters.rkt" "table.rkt" "../fight/bank.rkt" "../game/number.rkt"
         "../fight/session.rkt" "../fight/state.rkt" "../game/service-context.rkt")

(provide make-highscore-browser make-highscore-entry highscore-step! highscore-finalize!
         highscore-disarm! highscore-presented-view highscore-browsing? highscore-refresh-table!
         (struct-out highscore-session) (struct-out initials-entry) (struct-out highscore-view))

(struct initials-entry (id score slot outcome index glyph position accepted fire-down? finalized?)
  #:mutable #:transparent)
;; id : string?
;;   Stable attempt identifier used to save the result once and recognize later store replies.
;; score : exact-nonnegative-integer?
;;   Candidate score in packed BCD hundreds, with the two trailing display zeros omitted.
;; slot : exact-nonnegative-integer?
;;   Fighter slot whose completed solo score is being entered.
;; outcome : symbol?
;;   Qualification result: qualified, rejected or the original byte-sum-bypass case.
;; index : exact-nonnegative-integer?
;;   Zero-based row of the inserted candidate in the fifty-one-row working table.
;; glyph : exact-nonnegative-integer?
;;   Currently selected character code, cycling from space through A-Z.
;; position : exact-nonnegative-integer?
;;   Initial being edited, from 0 through 2.
;; accepted : bytes?
;;   Three glyph bytes; confirmed letters replace the initial dot placeholders.
;; fire-down? : boolean?
;;   Latches Fire so a held button cannot confirm more than one initial; disarming sets it until
;;   release.
;; finalized? : boolean?
;;   Prevents a second score-attempt record from being emitted for the same entry.
(struct highscore-session (fight table entry phase hold tick master wraps frame-wait repeat
                                 first-row displayed-row cursor-line blue-over? border-ticks)
  #:mutable #:transparent)
;; fight : fight-state?
;;   Private fight presentation state used for score-screen fighters, HUD and speaker animation.
;; table : (vectorof score-row?)
;;   Immutable fifty-one-row table, including the insertion workspace row.
;; entry : (or/c #f initials-entry?)
;;   Current solo initials-entry attempt, or #f for browsing without a submitted score.
;; phase : (or/c #f symbol?)
;;   Current message, initials, acknowledgement, browsing or done stage.
;; hold : exact-integer?
;;   Remaining service calls before the current message or acknowledgement can end.
;; tick : exact-integer?
;;   Total high-score service calls since this screen was created.
;; master : exact-integer?
;;   Eight-bit timing counter shared with the retained fight presentation.
;; wraps : exact-integer?
;;   Eight-bit count of master-counter wraps, used for initials and browsing timeouts.
;; frame-wait : exact-integer?
;;   Service calls accumulated toward the next fighter/table presentation update.
;; repeat : exact-integer?
;;   Eight-bit direction-repeat counter; initials change once it reaches five.
;; first-row : exact-integer?
;;   Zero-based row requested for the next table presentation.
;; displayed-row : exact-integer?
;;   First row latched for the currently published table, before the next scroll step.
;; cursor-line : (or/c #f exact-integer?)
;;   Visible row containing the candidate, or #f when there is no editable row.
;; blue-over? : boolean?
;;   Selects whether the blue fighter is painted over the score table rather than behind it.
;; border-ticks : (or/c #f exact-integer?)
;;   Elapsed border-animation services, or #f while the border is disabled.
(struct highscore-view (frame rows first-row blue-over? border-ticks cursor-line
                              position glyph color accepted)
  #:transparent)
;; frame : fight-display?
;;   Published fighter and HUD snapshot underlying the table.
;; rows : (or/c #f (listof score-row?))
;;   Visible score rows, or #f while only a message/fighter presentation is shown.
;; first-row : exact-integer?
;;   Zero-based table index of the first visible row, used to print rank numbers.
;; blue-over? : boolean?
;;   Controls the blue fighter's drawing order relative to the table.
;; border-ticks : (or/c #f exact-integer?)
;;   Border-animation time, or #f when no moving logos should be drawn.
;; cursor-line : (or/c #f exact-integer?)
;;   Visible row whose initials contain the active selection, or #f outside entry.
;; position : (or/c #f exact-integer?)
;;   Selected initial's column from 0 through 2, or #f outside entry.
;; glyph : (or/c #f exact-integer?)
;;   Character code to display at the active cursor, or #f outside entry.
;; color : exact-nonnegative-integer?
;;   Palette index for the selected initial's flashing or acknowledged color.
;; accepted : (or/c #f bytes?)
;;   Confirmed initials and remaining dot placeholders, or #f when no selection is visible.

; new-session : fight-state? (vectorof score-row?) [(or/c #f initials-entry?)] -> highscore-session?
;   Creates an unstarted score-screen model, carrying over the fight's master counter.
(define (new-session fight table [entry #f])
  (highscore-session fight table entry #f 0 0 (fight-state-master fight) 0 0 0
                     0 0 #f #f #f))

; make-highscore-browser : (vectorof score-row?) fight-state? -> highscore-session?
;   Creates a score screen and immediately starts its automatic upward browse.
(define (make-highscore-browser table fight)
  (define session (new-session fight table))
  (begin-browsing! session)
  session)

; make-highscore-entry : (vectorof score-row?) fight-state? string? (integer-in 0 2)
;     exact-nonnegative-integer? -> highscore-session?
;   Inserts a solo score candidate, creates its three-character editor and selects the original
;   qualification message sequence.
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

; hold-phase! : highscore-session? symbol? exact-nonnegative-integer? -> void?
;   Changes the score-screen stage and installs its service-call countdown.
(define (hold-phase! s phase ticks)
  (set-highscore-session-phase! s phase)
  (set-highscore-session-hold! s ticks))

; begin-practice-message! : highscore-session? -> void?
;   Removes the human markers and begins the 150-service practice message.
(define (begin-practice-message! s)
  (define state (highscore-session-fight s))
  (for ([slot (in-range 2)])
    (deactivate-score-fighter! state slot))
  (hold-phase! s 'practice-message 150))

; highscore-browsing? : (or/c #f highscore-session?) -> boolean?
;   Reports whether a session is in automatic or manual table browsing.
(define (highscore-browsing? s)
  (and s (memq (highscore-session-phase s) '(browse-auto browse-manual)) #t))

; highscore-refresh-table! : (or/c #f highscore-session?) (vectorof score-row?) -> void?
;   Replaces the table only while browsing, leaving an in-progress initials entry undisturbed.
(define (highscore-refresh-table! s table)
  (when (highscore-browsing? s) (set-highscore-session-table! s table)))

; restart-display-clock! : highscore-session? -> void?
;   Clears the wrap count and keeps only the master counter's low four bits for a fresh timed
;   presentation.
(define (restart-display-clock! s)
  (set-highscore-session-wraps! s 0)
  (set-highscore-session-master! s (bitwise-and (highscore-session-master s) 15)))

; begin-browsing! : highscore-session? -> void?
;   Arranges animated fighters and starts displaying the table from its lowest ranked row.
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

; begin-initials! : highscore-session? -> void?
;   Positions the candidate's row, enables the moving border and stages the fighter for joystick
;   initials entry.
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

; highscore-disarm! : (or/c #f highscore-session?) -> void?
;   Requires Fire to be released before it can confirm another character.
(define (highscore-disarm! s)
  (when (and s (highscore-session-entry s))
    (set-initials-entry-fire-down?! (highscore-session-entry s) #t)))

; highscore-finalize! : (or/c #f highscore-session?) -> (or/c #f score-attempt?)
;   Emits one score attempt and installs accepted initials for a qualifying entry; subsequent calls
;   return #f.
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

; acknowledge! : highscore-session? initials-entry? -> (or/c #f score-attempt?)
;   Finalizes the attempt and stages the fighter's acknowledgement pose.
(define (acknowledge! s entry)
  (define attempt (highscore-finalize! s))
  (place-initials-fighter! (highscore-session-fight s) (initials-entry-slot entry) #x31)
  (restart-display-clock! s)
  (hold-phase! s 'acknowledge-setup 0)
  attempt)

; fire-down? : (integer-in 0 31) -> boolean?
;   Tests the Fire bit in a five-bit controller code.
(define (fire-down? code) (bitwise-bit-set? code 4))

; poll-initials! : highscore-session? (integer-in 0 31) boolean? -> (or/c #f score-attempt?)
;   Handles timeout, release-gated Fire confirmation and repeated left/right character selection.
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

; frame-due? : highscore-session? -> boolean?
;   Checks the original speed-dependent presentation threshold and clears the wait counter when an
;   update is due.
(define (frame-due? s)
  (define state (highscore-session-fight s))
  (define threshold (bank-u8 (fight-state-bank state) 'speed (+ #x65a0 (fight-speed state))))
  (cond [(> (highscore-session-frame-wait s) threshold)
         (set-highscore-session-frame-wait! s 0)
         #t]
        [else #f]))

; finish-scene! : highscore-session? -> 'title
;   Marks the score screen done and requests a return to the title.
(define (finish-scene! s)
  (hold-phase! s 'done 0)
  'title)

; browse-step! : highscore-session? (or/c #f 'up 'down) -> (or/c #f 'title)
;   Publishes the current table row and fighter animation, then applies automatic or manual scrolling
;   and its timeout.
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

; highscore-step! : highscore-session? (integer-in 0 31) [#:scroll (or/c #f 'up 'down)] [#:armed?
;     boolean?] [#:scenery-step! (or/c (-> any/c) (-> service-context? any/c))] -> (or/c #f 'title
;     score-attempt?)
;   Advances timing, scenery and fighter feedback, then services the current score-screen phase and
;   any input.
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

; highscore-presented-view : highscore-session? -> highscore-view?
;   Builds an immutable table/fighter snapshot with the current cursor, flash color and border time.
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
