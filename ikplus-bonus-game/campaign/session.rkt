#lang racket/base

;;; Campaign / Fight and Bonus Progression

;; Connects qualifying fight rounds to alternating ball and bomb bonuses and back to the retained
;; fight. Solo campaigns follow original elimination; local multiplayer keeps every human and gives
;; each a separate bonus turn.
;;
;; A campaign owns the fight, independent ball/bomb/message random streams, separate bonus
;; difficulties and a shared master service byte. Active ball-run or bomb-run records retain the
;; authorized fight handoff, remaining participants, current turn and result holds. Generations
;; invalidate resets/aborts; revisions mark scene or participant boundaries for the GUI catch-up
;; loop. Awards carry BCD hundreds and sequence numbers, checked against the handoff token before
;; crediting the active slot.
;;
;; make-campaign-session initializes progression. campaign-step! services one fight or active bonus
;; participant and returns a campaign-service with sound/transition results. campaign-view adapts
;; current presentation to the fight compositor. Reset/abort operations invalidate pending work;
;; accessors expose phase, participant, difficulty and summaries. Bonus completion retains entropy,
;; advances that bonus's difficulty modulo eight and resumes the matching fight handoff.

(require "presentation.rkt"
         "../bonus/bomb/bank.rkt" "../bonus/bomb/session.rkt"
         "../audio/protocol.rkt"
         "../fight/messages.rkt"
         "../fight/session.rkt"
         "../fight/state.rkt"
         "../game/players.rkt"
         "../game/service-context.rkt"
         "../bonus/ball/world.rkt"
         "../bonus/ball/score.rkt"
         "../bonus/ball/session.rkt"
         "../bonus/common/sound.rkt"
         "../game/random.rkt")

(provide make-campaign-session campaign-reset! campaign-abort! campaign-set-sound!
         campaign-step! campaign-view campaign-fight campaign-generation campaign-revision
         campaign-tick campaign-master campaign-round-number campaign-ball-difficulty
         campaign-bomb-difficulty
         campaign-bonus-kind campaign-phase campaign-hold
         campaign-bonus-session campaign-participant campaign-last-bonus
         campaign-diagnostics (struct-out campaign-service)
         (struct-out bonus-summary) (struct-out turn-summary) (struct-out campaign-match-over))

(struct campaign (fight masks seed sound? generation revision tick master ball-difficulty
                        rng distance message-rng run last-bonus aborted?
                        bomb-bank bomb-difficulty bomb-rng bomb-slots) #:mutable)
;; fight : fight-state?
;;   Fight session retained across bonus turns.
;; masks : (or/c #f masks?)
;;   Prepared ball/shield collision masks shared by ball turns.
;; seed : exact-nonnegative-integer?
;;   Initial campaign seed used for deterministic resets.
;; sound? : boolean?
;;   Enables sound intents for newly created bonus turns and the currently active bonus sound state.
;; generation : exact-nonnegative-integer?
;;   Session identity counter advanced on abort or reset to invalidate earlier handoffs.
;; revision : exact-nonnegative-integer?
;;   Presentation-transition counter used to stop catch-up batches at scene or turn boundaries.
;; tick : exact-nonnegative-integer?
;;   Number of campaign service calls since reset, shared across fights and bonus turns.
;; master : exact-nonnegative-integer?
;;   Wrapped master service byte shared with scenery scheduling.
;; ball-difficulty : exact-nonnegative-integer?
;;   Current 0..7 ball bonus difficulty.
;; rng : exact-nonnegative-integer?
;;   Ball bonus random stream, independent of fight and scenery.
;; distance : exact-nonnegative-integer?
;;   Ball spawn distance carried according to the campaign handoff rules.
;; message-rng : title-random?
;;   Independent random source for bonus messages/speakers.
;; run : (or/c #f (or/c ball-run? bomb-run?))
;;   Active ball-run or bomb-run, or #f during a fight.
;; last-bonus : (or/c #f bonus-summary?)
;;   Immutable summary of the most recently completed bonus.
;; aborted? : boolean?
;;   #t after cancellation; campaign-step! then produces no sound or transition.
;; bomb-bank : (or/c #f bomb-bank?)
;;   Prepared bomb data shared by bomb turns.
;; bomb-difficulty : exact-nonnegative-integer?
;;   Current 0..7 bomb bonus difficulty.
;; bomb-rng : exact-nonnegative-integer?
;;   Random stream retained for bomb scheduling.
;; bomb-slots : (or/c #f (vectorof bomb-slot?))
;;   Persistent bomb/fragment slots carried between turns.
(struct ball-run (handoff difficulty sound remaining turn phase hold speaker speaker-view results)
  #:mutable)
;; handoff : fight-bonus-handoff?
;;   Immutable fight bonus handoff that authorized this run.
;; difficulty : exact-nonnegative-integer?
;;   Difficulty frozen for every human turn in this bonus run.
;; sound : bonus-sound-state?
;;   Shared bonus sound-latch state for the run.
;; remaining : (listof exact-nonnegative-integer?)
;;   Human fighter slots still awaiting a bonus turn.
;; turn : (or/c #f turn?)
;;   Current participant’s turn record, or #f between turns.
;; phase : (or/c #f symbol?)
;;   Run phase used for introduction, active play and result holds.
;; hold : exact-nonnegative-integer?
;;   Remaining campaign service calls in the current intro, success or exit phase.
;; speaker : (or/c #f message-speaker?)
;;   Mutable message-speaker state used between ball turns.
;; speaker-view : (or/c #f speaker-view?)
;;   Published speaker view for rendering.
;; results : (listof turn-summary?)
;;   Completed turn summaries in the run’s accumulation order.
(struct bomb-run (handoff difficulty remaining turn phase hold results) #:mutable)
;; handoff : fight-bonus-handoff?
;;   Immutable fight bonus handoff that authorized this run.
;; difficulty : exact-nonnegative-integer?
;;   Difficulty frozen for every human turn in this bonus run.
;; remaining : (listof exact-nonnegative-integer?)
;;   Human fighter slots still awaiting a bonus turn.
;; turn : (or/c #f turn?)
;;   Current participant’s turn record, or #f between turns.
;; phase : (or/c #f symbol?)
;;   Run phase used for introduction, active play and result holds.
;; hold : exact-nonnegative-integer?
;;   Remaining campaign service calls before leaving the final bomb bonus; active play uses the bomb
;;   session's own hold.
;; results : (listof bomb-turn-summary?)
;;   Completed turn summaries in the run’s accumulation order.
(struct turn (slot serial started-tick session) #:transparent)
;; slot : exact-nonnegative-integer?
;;   Participant’s white/red/blue fighter slot.
;; serial : exact-nonnegative-integer?
;;   One-based position of this participant's turn within the current bonus run.
;; started-tick : exact-nonnegative-integer?
;;   Campaign 50 Hz tick when this participant's turn was created, used for elapsed-turn presentation.
;; session : (or/c bonus-session? bomb-session?)
;;   Concrete ball or bomb session for this participant.
(struct turn-summary (slot outcome spawned deflections points completion?) #:transparent)
;; slot : exact-nonnegative-integer?
;;   Participant’s white/red/blue fighter slot.
;; outcome : symbol?
;;   Turn result, such as completion or a player hit.
;; spawned : exact-nonnegative-integer?
;;   Number of objects spawned during the turn.
;; deflections : exact-nonnegative-integer?
;;   Number of accepted shield contacts.
;; points : exact-nonnegative-integer?
;;   Ordinary integer score earned in the turn, before BCD transfer.
;; completion? : boolean?
;;   #t when the player survived the ball bonus and received its completion award.
(struct bonus-summary (round nominal-kind played-kind difficulty turns) #:transparent)
;; round : exact-nonnegative-integer?
;;   Fight round associated with this completed bonus.
;; nominal-kind : symbol?
;;   Bonus kind requested by the original round schedule.
;; played-kind : symbol?
;;   Concrete bonus kind actually serviced.
;; difficulty : exact-nonnegative-integer?
;;   Difficulty frozen for every human turn in this bonus run.
;; turns : (listof (or/c turn-summary? bomb-turn-summary?))
;;   Immutable per-participant result summaries.
(struct campaign-service (intent transition) #:transparent)
;; intent : (or/c #f effect-intent?)
;;   Sound intent selected during this campaign service, or #f.
;; transition : (or/c #f (or/c symbol? campaign-match-over? fight-demo-finished?))
;;   Scene/progression change produced by this service, or #f.
(struct campaign-match-over (generation slot total presentation) #:transparent)
;; generation : exact-nonnegative-integer?
;;   Campaign identity used to reject stale submissions.
;; slot : exact-nonnegative-integer?
;;   Participant’s white/red/blue fighter slot.
;; total : exact-nonnegative-integer?
;;   Final solo score forwarded to high-score qualification.
;; presentation : fight-state?
;;   Independent copy of the completed fight state used during the high-score handoff.

; bonus-seed : any/c -> exact-integer?
;   Derives the independent ball-bonus random seed by XORing the campaign seed with the BALL tag.
(define (bonus-seed seed) (bitwise-xor seed #x42414c4c))

; bomb-seed : any/c -> exact-integer?
;   Derives the independent bomb-bonus random seed by XORing the campaign seed with the BOMB tag.
(define (bomb-seed seed) (bitwise-xor seed #x424f4d42))

; message-seed : any/c -> exact-integer?
;   Derives a separate seed for speaker decoration so messages do not consume gameplay entropy.
(define (message-seed seed) (bitwise-xor seed #x4d534747))

; make-campaign-session : any/c any/c [#:seed exact-integer?] [#:humans list?] [#:rules symbol?]
;     [#:speed exact-integer?] [#:sound? boolean?] [#:master exact-integer?] [#:bomb-bank any/c] ->
;     campaign?
;   Starts fight progression with independent ball, bomb and message random streams and zero bonus
;   difficulty.
(define (make-campaign-session bank masks #:seed [seed #x1988] #:humans [humans '(1 0 0)]
                               #:rules [rules 'retail]
                               #:speed [speed 2] #:sound? [sound? #t] #:master [master 0]
                               #:bomb-bank [bomb-bank (load-bomb-bank)])
  ;; Fight audio is still modeled when desktop output is muted, so its RNG
  ;; consumption (including the two draws for effect pitch) stays identical.
  (define fight (make-fight-session bank #:seed seed #:humans humans #:rules rules #:speed speed))
  (set-fight-state-master! fight (bitwise-and master #xff))
  (campaign fight masks seed sound? 1 0 0 (bitwise-and master #xff) 0 (bonus-seed seed) 0
            (make-title-random (message-seed seed)) #f #f #f
            bomb-bank 0 (bomb-seed seed) #f))

; bump-revision! : any/c -> any/c
;   Marks a presentation boundary so callers can stop a batch of simulation updates.
(define (bump-revision! c)
  (set-campaign-revision! c (add1 (campaign-revision c))))

; campaign-abort! : any/c -> any/c
;   Clears active bonus presentation, cancels its fight handoff and invalidates the campaign
;   generation.
(define (campaign-abort! c)
  (when (campaign-bonus-session c)
    (if (ball-run? (campaign-run c))
        (bonus-clear-presentation! (campaign-bonus-session c))
        (bomb-abort! (campaign-bonus-session c))))
  (fight-cancel-bonus! (campaign-fight c))
  (set-campaign-run! c #f)
  (set-campaign-last-bonus! c #f)
  (set-campaign-aborted?! c #t)
  (set-campaign-generation! c (add1 (campaign-generation c)))
  (bump-revision! c))

; campaign-reset! : any/c -> any/c
;   Aborts pending work, resets the fight and restores initial counters, bonus difficulties and random
;   streams.
(define (campaign-reset! c)
  (campaign-abort! c)
  (fight-reset! (campaign-fight c))
  (set-campaign-aborted?! c #f)
  (set-campaign-tick! c 0)
  (set-campaign-master! c 0)
  (set-campaign-ball-difficulty! c 0)
  (set-campaign-bomb-difficulty! c 0)
  (set-campaign-bomb-rng! c (bomb-seed (campaign-seed c)))
  (set-campaign-bomb-slots! c #f)
  (set-campaign-rng! c (bonus-seed (campaign-seed c)))
  (set-campaign-distance! c 0)
  (random-reset! (campaign-message-rng c)))

; campaign-set-sound! : any/c boolean? -> void?
;   Changes the sound flag and applies it to the active bonus sound state when one exists.
(define (campaign-set-sound! c enabled?)
  (set-campaign-sound?! c enabled?)
  (define run (campaign-run c))
  (when run
    (sound-set-enabled!
     (if (ball-run? run) (ball-run-sound run)
         (bomb-session-sound (turn-session (bomb-run-turn run)))) enabled?)))

; active-turn : any/c -> any/c
;   Returns the current human bonus turn, or #f while the campaign is fighting.
(define (active-turn c)
  (and (campaign-run c)
       ((if (ball-run? (campaign-run c)) ball-run-turn bomb-run-turn) (campaign-run c))))

; campaign-bonus-kind : any/c -> any/c
;   Returns ball or bomb for the active bonus, or #f outside a bonus.
(define (campaign-bonus-kind c)
  (define run (campaign-run c))
  (and run (if (ball-run? run) 'ball 'bomb)))

; campaign-bonus-session : any/c -> any/c
;   Returns the physics and presentation session for the current bonus turn, or #f.
(define (campaign-bonus-session c)
  (and (active-turn c) (turn-session (active-turn c))))

; campaign-participant : any/c -> any/c
;   Returns the fighter slot taking the current bonus turn, or #f outside a bonus.
(define (campaign-participant c)
  (and (active-turn c) (turn-slot (active-turn c))))

; campaign-round-number : any/c -> any/c
;   Reads the campaign's round number from its retained fight model.
(define (campaign-round-number c)
  (fight-round-number (fight-state-round (campaign-fight c))))

; campaign-phase : any/c -> any/c
;   Reports aborted, the active bonus phase, or the retained fight's current round phase.
(define (campaign-phase c)
  (cond [(campaign-aborted? c) 'aborted]
        [(campaign-run c)
         => (lambda (run)
              (if (ball-run? run) (ball-run-phase run)
                  (if (eq? (bomb-run-phase run) 'play)
                      (bomb-session-phase (turn-session (bomb-run-turn run)))
                      (bomb-run-phase run))))]
        [else (fight-round-phase (fight-state-round (campaign-fight c)))]))

; campaign-hold : any/c -> any/c
;   Returns the active bonus countdown, selecting the bomb session's countdown during bomb play.
(define (campaign-hold c)
  (and (campaign-run c)
       (if (ball-run? (campaign-run c)) (ball-run-hold (campaign-run c))
           (if (eq? (bomb-run-phase (campaign-run c)) 'play)
               (bomb-session-hold (campaign-bonus-session c))
               (bomb-run-hold (campaign-run c))))))

; campaign-diagnostics : any/c -> list?
;   Collects generation, timing, round, bonus kind, difficulty, participant, phase and fighter totals
;   for traces.
(define (campaign-diagnostics c)
  (define f (campaign-fight c))
  (define run (campaign-run c))
  (define handoff (and run (if (ball-run? run) (ball-run-handoff run) (bomb-run-handoff run))))
  (list (campaign-generation c) (campaign-tick c)
        (campaign-round-number c)
        (and handoff (fight-bonus-handoff-kind handoff))
        (campaign-bonus-kind c)
        (if (eq? (campaign-bonus-kind c) 'bomb)
            (campaign-bomb-difficulty c) (campaign-ball-difficulty c))
        (campaign-participant c) (campaign-phase c)
        (for/list ([s (in-vector (fight-state-fighters f))]) (fighter-total-score s))
        (campaign-ball-difficulty c) (campaign-bomb-difficulty c)))

; record! : any/c any/c any/c [any/c] -> void?
;   Sends a campaign event with its current diagnostics and optional detail to the trace callback.
(define (record! trace c kind [detail #f])
  (when trace (trace kind (append (campaign-diagnostics c) (list detail)))))

; phase! : any/c any/c any/c -> any/c
;   Changes the ball-run phase and installs its service-call countdown.
(define (phase! run phase services)
  (set-ball-run-phase! run phase)
  (set-ball-run-hold! run services))

; change-bonus-phase! : any/c any/c any/c any/c any/c -> any/c
;   Changes a ball phase and records the new hold duration in the campaign trace.
(define (change-bonus-phase! c run phase services trace)
  (phase! run phase services)
  (record! trace c 'campaign-bonus-phase services))

; start-turn! : any/c any/c -> any/c
;   Starts the next human ball turn with retained entropy and sound state, then opens its 100-service
;   intro.
(define (start-turn! c run)
  (define remaining (ball-run-remaining run))
  (define session
    (make-bonus-session (campaign-masks c) #:seed (campaign-rng c)
                        #:difficulty (ball-run-difficulty run)
                        #:spawn-distance (campaign-distance c)
                        #:sound-state (ball-run-sound run)))
  (set-ball-run-turn! run (turn (car remaining) (add1 (length (ball-run-results run)))
                                (campaign-tick c) session))
  (set-ball-run-remaining! run (cdr remaining))
  (set-ball-run-speaker! run (make-speaker))
  (phase! run 'bonus-intro 100)
  (bump-revision! c))

; start-bomb-turn! : any/c any/c -> any/c
;   Starts the next human bomb turn, carrying forward bomb slot storage, random state and master
;   timing.
(define (start-bomb-turn! c run)
  (define remaining (bomb-run-remaining run))
  (define session
    (make-bomb-session (campaign-bomb-bank c) (fight-state-bank (campaign-fight c))
                       #:seed (campaign-bomb-rng c) #:difficulty (bomb-run-difficulty run)
                       #:participant (car remaining) #:master (campaign-master c)
                       #:sound? (campaign-sound? c)
                       #:slots (campaign-bomb-slots c)))
  (set-campaign-bomb-slots! c (bomb-session-slots session))
  (set-bomb-run-turn! run (turn (car remaining) (add1 (length (bomb-run-results run)))
                                (campaign-tick c) session))
  (set-bomb-run-remaining! run (cdr remaining))
  (set-bomb-run-phase! run 'play)
  (bump-revision! c))

; advance-message! : any/c -> any/c
;   Prepares the ball bonus speaker and decorations for the current phase using the independent
;   message random stream.
(define (advance-message! c)
  (define run (campaign-run c))
  (define id (bonus-message-id (ball-run-phase run)))
  (set-ball-run-speaker-view!
   run (prepare-speaker-view! (ball-run-speaker run) (fight-state-bank (campaign-fight c))
                              (campaign-message-rng c)
                              (if id
                                  (bonus-bodies (ball-run-phase run) (campaign-participant c)
                                                (bonus-fighter (campaign-bonus-session c)))
                                  '())
                              id (campaign-tick c) 0)))

; campaign-view : any/c -> any/c
;   Returns a fight frame or a bonus presentation built on the retained fight HUD and scores.
(define (campaign-view c)
  (define base (fight-presented-frame (campaign-fight c)))
  (define run (campaign-run c))
  (if (ball-run? run)
      (make-campaign-bonus-display
       (fight-display-hud base) (campaign-round-number c)
       (ball-run-phase run) (campaign-participant c) (bonus-fighter (campaign-bonus-session c))
       (ball-run-speaker-view run) (campaign-tick c) (turn-started-tick (ball-run-turn run)))
      base))

; start-bonus! : any/c any/c any/c -> symbol?
;   Starts the scheduled ball or bomb bonus for eligible humans, or resumes fighting immediately when
;   no humans qualify.
(define (start-bonus! c handoff trace)
  (define eligible (fight-bonus-handoff-human-slots handoff))
  (cond [(null? eligible)
         (record! trace c 'campaign-bonus-skipped (fight-bonus-handoff-kind handoff))
         (resume-fight! c handoff)
         (bump-revision! c)
         'resume-fight]
        [else
         (define run
           (if (eq? (fight-bonus-handoff-kind handoff) 'bomb)
               (bomb-run handoff (campaign-bomb-difficulty c) eligible #f #f 0 '())
               (ball-run handoff (campaign-ball-difficulty c)
                         (make-sound-state #:enabled? (campaign-sound? c)) eligible
                         #f #f 0 #f #f '())))
         (set-campaign-run! c run)
         (if (ball-run? run)
             (begin (start-turn! c run) (advance-message! c))
             (start-bomb-turn! c run))
         (record! trace c 'campaign-enter-bonus)
         'enter-bonus]))

; resume-fight! : any/c any/c -> void?
;   Synchronizes the fight's master counter and resumes only with the matching pending bonus token.
(define (resume-fight! c handoff)
  (set-fight-state-master! (campaign-fight c) (campaign-master c))
  (unless (fight-resume-after-bonus! (campaign-fight c) (fight-bonus-handoff-token handoff))
    (error 'campaign-step! "cannot resume a fight without its active bonus handoff")))

; apply-awards! : any/c any/c any/c any/c -> void?
;   Drains bonus awards into the active participant's fight score using handoff and sequence checks to
;   prevent duplicate credit.
(define (apply-awards! c run t trace)
  (define handoff (if (ball-run? run) (ball-run-handoff run) (bomb-run-handoff run)))
  (define awards ((if (ball-run? run) bonus-take-awards! bomb-take-awards!)
                  (turn-session t)))
  (when (and (pair? awards) (not (eq? (fight-bonus-pending (campaign-fight c)) handoff)))
    (error 'campaign-step! "cannot award points without the active bonus handoff"))
  (for ([a (in-list awards)])
    (when (fight-accept-bonus-award! (campaign-fight c) (fight-bonus-handoff-token handoff)
                                     (turn-slot t)
                                     (bonus-award-sequence a) (bonus-award-hundreds-bcd a))
      (record! trace c 'campaign-award
               (list (turn-serial t) (bonus-award-sequence a) (bonus-award-kind a))))))

; finish-turn! : any/c any/c any/c -> (or/c boolean? symbol?)
;   Starts the next human ball turn or begins the forty-service exit hold after the last participant.
(define (finish-turn! c run trace)
  (cond [(null? (ball-run-remaining run))
         (phase! run 'bonus-exit 40)
         (record! trace c 'campaign-bonus-exit)
         #f]
        [else
         (bonus-clear-presentation! (campaign-bonus-session c))
         (start-turn! c run)
         (record! trace c 'campaign-next-turn)
         'next-turn]))

; finish-bonus! : any/c any/c any/c -> symbol?
;   Records ball results, resumes the fight, cycles ball difficulty modulo eight and releases the
;   active run.
(define (finish-bonus! c run trace)
  (define handoff (ball-run-handoff run))
  (set-campaign-last-bonus!
   c (bonus-summary (fight-bonus-handoff-round handoff) (fight-bonus-handoff-kind handoff)
                    'ball (ball-run-difficulty run) (reverse (ball-run-results run))))
  (resume-fight! c handoff)
  (set-campaign-ball-difficulty! c (bitwise-and (add1 (ball-run-difficulty run)) 7))
  (set-campaign-run! c #f)
  (bump-revision! c)
  (record! trace c 'campaign-resume-fight (campaign-last-bonus c))
  'resume-fight)

; finish-bomb-bonus! : any/c any/c any/c -> symbol?
;   Records bomb results, resumes the fight, cycles bomb difficulty modulo eight and releases the
;   active run.
(define (finish-bomb-bonus! c run trace)
  (define handoff (bomb-run-handoff run))
  (set-campaign-last-bonus!
   c (bonus-summary (fight-bonus-handoff-round handoff) 'bomb 'bomb
                    (bomb-run-difficulty run) (reverse (bomb-run-results run))))
  (resume-fight! c handoff)
  (set-campaign-bomb-difficulty! c (bitwise-and (add1 (bomb-run-difficulty run)) 7))
  (set-campaign-run! c #f)
  (bump-revision! c)
  (record! trace c 'campaign-resume-fight (campaign-last-bonus c))
  'resume-fight)

; step-bomb-run! : any/c any/c any/c any/c any/c -> campaign-service?
;   Services the active participant, credits awards and advances to the next bomb turn or the final
;   exit hold.
(define (step-bomb-run! c run codes trace bonus-trace)
  (define t (bomb-run-turn run))
  (define s (turn-session t))
  (define phase (bomb-run-phase run))
  (define intent
    (and (eq? phase 'play)
         (bomb-step! s (vector-ref codes (turn-slot t)) #:trace bonus-trace)))
  (apply-awards! c run t trace)
  (define transition
    (cond [(eq? phase 'exit)
           (set-bomb-run-hold! run (sub1 (bomb-run-hold run)))
           (and (zero? (bomb-run-hold run)) (finish-bomb-bonus! c run trace))]
          [(and (eq? phase 'play) (bomb-finished? s))
           (define result (bomb-session-result s))
           (set-campaign-bomb-rng! c (bomb-session-rng-state s))
           (set-bomb-run-results! run (cons result (bomb-run-results run)))
           (record! trace c 'campaign-turn-result result)
           (if (pair? (bomb-run-remaining run))
               (begin (start-bomb-turn! c run)
                      (record! trace c 'campaign-next-turn)
                      'next-turn)
               (begin (set-bomb-run-phase! run 'exit)
                      (set-bomb-run-hold! run 40)
                      (record! trace c 'campaign-bonus-exit)
                      #f))]
          [else #f]))
  (campaign-service (and (not (eq? transition 'resume-fight)) (stamp-intent c intent)) transition))

; elapse-hold! : any/c -> boolean?
;   Decrements the ball-run countdown and reports whether it has reached zero.
(define (elapse-hold! run)
  (define n (sub1 (ball-run-hold run)))
  (set-ball-run-hold! run n)
  (zero? n))

; step-ball-run! : any/c any/c any/c any/c any/c -> campaign-service?
;   Services ball play or held presentation, credits awards and advances intro, result, participant
;   and cleanup phases.
(define (step-ball-run! c run codes trace bonus-trace)
  (define t (ball-run-turn run))
  (define s (turn-session t))
  (define nibble (bitwise-and (vector-ref codes (turn-slot t)) 15))
  (define phase (ball-run-phase run))
  (define intent
    (if (eq? phase 'bonus-play)
        (bonus-step! s nibble #:trace bonus-trace)
        (bonus-hold-step! s (and (eq? phase 'bonus-intro) nibble) #:trace bonus-trace)))
  (define transition
    (case phase
      [(bonus-play)
       (apply-awards! c run t trace)
       (and (bonus-finished? s)
            (let ([world (bonus-session-world s)] [score (bonus-session-score s)])
              (define survived? (bonus-score-survival-awarded? score))
              (define result
                (turn-summary (turn-slot t) (if survived? 'success 'hit)
                              (world-spawned world) (bonus-score-deflections score)
                              (bonus-score-points score) survived?))
              (set-campaign-distance! c (world-clock world))
              (set-campaign-rng! c (world-rng world))
              (set-ball-run-results! run (cons result (ball-run-results run)))
              (record! trace c 'campaign-turn-result result)
              (if survived? (begin (change-bonus-phase! c run 'bonus-success 100 trace) #f)
                  (finish-turn! c run trace))))]
      [(bonus-intro)
       (when (elapse-hold! run)
         (change-bonus-phase! c run 'bonus-play 0 trace))
       #f]
      [(bonus-success)
       (when (elapse-hold! run) (change-bonus-phase! c run 'bonus-success-clear 50 trace))
       #f]
      [(bonus-success-clear) (and (elapse-hold! run) (finish-turn! c run trace))]
      [(bonus-exit)
       (when (elapse-hold! run)
         (bonus-clear-presentation! s)
         (change-bonus-phase! c run 'bonus-cleanup 1 trace))
       #f]
      [(bonus-cleanup) (and (elapse-hold! run) (finish-bonus! c run trace))]))
  (when (campaign-run c) (advance-message! c))
  ;; The next participant shares the effects service; the final intent from
  ;; that tick is still valid. Fight/bonus scene changes retire old effects.
  (campaign-service (and (not (eq? transition 'resume-fight)) (stamp-intent c intent)) transition))

; stamp-intent : any/c any/c -> any/c
;   Pitch still uses the active model's local time.
(define (stamp-intent c intent)
  ;; Pitch still uses the active model's local time. The output and trace key
  ;; span the campaign, including consecutive bonus turns in one audio generation.
  (and intent (struct-copy effect-intent intent [tick (campaign-tick c)])))

; campaign-step! : any/c any/c [#:scenery-step! any/c] [#:trace any/c] [#:bonus-trace any/c] ->
;     any/c
;   Services one fight or bonus tick, routing input to the active participant and returning sound and
;   scene-transition requests.
(define (campaign-step! c codes #:scenery-step! [scenery-step! void]
                        #:trace [trace #f] #:bonus-trace [bonus-trace #f])
  (cond [(campaign-aborted? c) (campaign-service #f #f)]
        [else
         (define normalized
           (normalize-player-codes 'campaign-step! codes
                                   (positive? (fighter-human (fighter-at (campaign-fight c) 2)))))
         (set-campaign-tick! c (add1 (campaign-tick c)))
         (set-campaign-master! c (bitwise-and #xff (add1 (campaign-master c))))
         (define run (campaign-run c))
         (cond [run
                (if (procedure-arity-includes? scenery-step! 1)
                    (scenery-step! (service-context (campaign-master c)
                                                    (if (ball-run? run) 5 7) #f))
                    (scenery-step!))
                (if (ball-run? run)
                    (step-ball-run! c run normalized trace bonus-trace)
                    (step-bomb-run! c run normalized trace bonus-trace))]
               [else
                (define result (fight-service-step! (campaign-fight c) normalized
                                                    #:scenery-step! scenery-step! #:trace trace))
                (define request (fight-step-scene-request result))
                (cond [(fight-bonus-handoff? request)
                       (campaign-service #f (start-bonus! c request trace))]
                      [(fight-match-over? request)
                       (bump-revision! c)
                       (define handoff
                         (campaign-match-over (campaign-generation c)
                                              (fight-match-over-slot request)
                                              (fight-match-over-total request)
                                              (copy-fight-presentation (campaign-fight c))))
                       (record! trace c 'campaign-match-over (fight-match-over-slot request))
                       (campaign-service #f handoff)]
                      [(eq? request 'title) (campaign-service #f 'title)]
                      [(fight-demo-finished? request) (campaign-service #f request)]
                      [else (campaign-service (stamp-intent c (fight-step-intent result)) #f)])])]))
