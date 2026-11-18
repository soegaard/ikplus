#lang racket/base

;;; Fight / State
;; Fighter, round, state and published-display structures.

(require "../game/number.rkt")

(provide (struct-out fighter) (struct-out fight-state) (struct-out fight-round)
         (struct-out fight-body) (struct-out fight-prop) (struct-out fight-picture)
         (struct-out fight-hud)
         (struct-out fight-display) (struct-out fight-step) (struct-out speaker-view)
         make-fighter fighter-at pair-geometry fighters-facing?
         (struct-out fight-sound-state))

(struct fighter
  (slot human x facing pose request active cursor next held? hold reverse? reversible?
        turn flags previous-flags threat idle recovery? hit hit-this-pass?
        hit-ticks wait-ticks award-ticks award-id award-slot award-x award-y
        mark-phase burst? burst-x last-request points round-score total-score marker-ticks)
  #:mutable #:transparent)
;; Fields are listed in constructor order.
;; slot: Fighter index in white/red/blue order, 0 through 2.
;; human: Original human-control flag; zero selects AI.
;; x: Horizontal fighter origin in logical screen pixels.
;; facing: Original facing bit, 0 or 1; geometry and sprite mirroring use the same value.
;; pose: Current retail pose index.
;; request: Requested move number selected from controls or AI.
;; active: Move number whose animation is currently running.
;; cursor: Current entry in the active move’s byte stream.
;; next: Next animation cursor prepared for publication.
;; held?: Whether a human-controlled move is being held at its current frame.
;; hold: Number of animation services spent holding the current frame.
;; reverse?: Whether the move cursor is running backward.
;; reversible?: Whether the selected move permits reversal.
;; turn: Turn marker used while applying the next pose.
;; flags: Current original pose/control flag byte.
;; previous-flags: Flag byte saved before the current animation update.
;; threat: Threat flag used by opponent selection and contact rules.
;; idle: Idle/move-selection counter used by the animation scheduler.
;; recovery?: Whether the actor is in its recovery sequence.
;; hit: Current original hit classification/state.
;; hit-this-pass?: Whether contact was accepted during the current service pass.
;; hit-ticks: Hit-marker timer copied into published fighter pictures.
;; wait-ticks: Wait counter used by fighter service scheduling.
;; award-ticks: Duration counter for the floating score award.
;; award-id: Artwork/message identifier for the current score award.
;; award-slot: Scoring slot associated with the floating award.
;; award-x: Logical X placement of the floating award.
;; award-y: Logical Y placement of the floating award.
;; mark-phase: Animation phase of the hit/award marker.
;; burst?: Whether the impact burst is included in the published picture.
;; burst-x: Logical X placement of the impact burst.
;; last-request: Previous requested move used for activity and round-end rules.
;; points: Per-fighter bout points, distinct from packed-BCD score.
;; round-score: Current round’s packed-BCD score.
;; total-score: Accumulated packed-BCD score across rounds.
;; marker-ticks: Remaining time for the player identification marker.
;; Mutable fields belong to the component that created the record.

(struct fight-round
  (number time divider difficulty human-count response initiative target-bias
          bonus-counter next-bonus-bomb? destination phase hold
          standings ranked-humans outcome result-message message message-number
          suppress-recovery-sound? first-attack aux-id aux-ticks trousers-request?)
  #:mutable #:transparent)
;; Fields are listed in constructor order.
;; number: Round number displayed and used by progression.
;; time: Remaining round time in the original packed-BCD representation.
;; divider: Subsecond countdown used before decrementing the round clock.
;; difficulty: Current difficulty index for the original AI tables.
;; human-count: Number of human-controlled fighters in this round.
;; response: AI response threshold derived from round difficulty.
;; initiative: AI initiative threshold derived from round difficulty.
;; target-bias: Difficulty-dependent target selection bias.
;; bonus-counter: Round progression counter used to schedule bonuses.
;; next-bonus-bomb?: Whether the next nominal bonus is bombs rather than balls.
;; destination: Pending progression destination selected at round end.
;; phase: Current round/HUD phase; the round owner controls its transitions.
;; hold: Number of animation services spent holding the current frame.
;; standings: Fighter slots ordered by the round ranking rules.
;; ranked-humans: Human participants retained by the ranking pass.
;; outcome: Completed round result used for progression.
;; result-message: Message selected to describe the completed result.
;; message: Current message identifier published with the fighter picture.
;; message-number: Numeric substitution used by the current message.
;; suppress-recovery-sound?: Whether this transition suppresses the ordinary recovery effect.
;; first-attack: Bookkeeping for the round’s first accepted attack.
;; aux-id: Auxiliary animation/message identifier.
;; aux-ticks: Remaining services for the auxiliary animation.
;; trousers-request?: Pending trousers gag activation, consumed by round service.
;; Mutable fields belong to the component that created the record.

(struct fight-sound-state (enabled? previous-poses foreground service delay delayed-id)
  #:mutable #:transparent)
;; Fields are listed in constructor order.
;; enabled?: Whether new fight sound requests are accepted.
;; previous-poses: Last observed pose per fighter, used to detect sound-triggering changes.
;; foreground: Foreground fighter/sound selection used by its owning record.
;; service: Pending sound request serviced on the next sound update.
;; delay: Service countdown for a delayed effect.
;; delayed-id: Effect number selected when the delay expires.
;; Mutable fields belong to the component that created the record.

(struct fight-state
  (bank random initial-humans rules speed fighters round sound
        tick master active-service-count frame-counter wait-count foreground prepared presented
        pending-score pending-points score-latch belts pending-belts
        speaker event-sink scene-request last-contact bonus-gate
        pause pause-cooldown pause-request)
  #:mutable #:transparent)
;; Fields are listed in constructor order.
;; bank: Prepared fight tables, poses and sprite data shared by the session.
;; random: Dedicated random source; may be a supplied-word source in replays.
;; initial-humans: Original participant flags restored by session reset.
;; rules: Solo/campaign or local multiplayer progression policy.
;; speed: Selected speed tier controlling the service/publication cadence.
;; fighters: Three mutable fighter records in white/red/blue slot order.
;; round: Round state or its published round number, according to the containing record.
;; sound: Mutable fight sound arbitration state.
;; tick: Total 50 Hz calls to the fight service.
;; master: Wrapped original master service byte, distinct from published frame count.
;; active-service-count: Services that advanced active fight work after speed/pause gates.
;; frame-counter: Count of fighter picture publications.
;; wait-count: Remaining speed-gate wait before foreground work.
;; foreground: Foreground fighter/sound selection used by its owning record.
;; prepared: Next immutable picture, waiting for the original publication boundary.
;; presented: Current immutable picture visible to renderers.
;; pending-score: Per-slot score changes waiting for the score publication boundary.
;; pending-points: Per-slot bout point changes waiting for publication.
;; score-latch: Score update latch used by the original phased publication order.
;; belts: Current per-slot belt information used by HUD and rendering.
;; pending-belts: Per-slot belt changes waiting for publication.
;; speaker: Message-speaker state or its published immutable view.
;; event-sink: Optional callback for deterministic model events and diagnostics.
;; scene-request: Pending transition result, or #f.
;; last-contact: Most recent accepted contact for diagnostics.
;; bonus-gate: Handoff and credited-award sequences guarding a bonus transition.
;; pause: Animated pause state, or #f when ordinary fight service is active.
;; pause-cooldown: Remaining service ticks before another pause toggle is accepted.
;; pause-request: Requested pause transition awaiting the publication boundary.
;; Mutable fields belong to the component that created the record.

;; These value records never reference live fighter or round objects. HUD
;; writes may change between body publications, just as on the Amiga.
(struct fight-body
  (slot x facing pose hit-ticks mark-phase award-ticks award-id award-slot award-x award-y
        burst? burst-x)
  #:transparent)
;; Fields are listed in constructor order.
;; slot: Fighter index in white/red/blue order, 0 through 2.
;; x: Horizontal fighter origin in logical screen pixels.
;; facing: Original facing bit, 0 or 1; geometry and sprite mirroring use the same value.
;; pose: Current retail pose index.
;; hit-ticks: Hit-marker timer copied into published fighter pictures.
;; mark-phase: Animation phase of the hit/award marker.
;; award-ticks: Duration counter for the floating score award.
;; award-id: Artwork/message identifier for the current score award.
;; award-slot: Scoring slot associated with the floating award.
;; award-x: Logical X placement of the floating award.
;; award-y: Logical Y placement of the floating award.
;; burst?: Whether the impact burst is included in the published picture.
;; burst-x: Logical X placement of the impact burst.
(struct fight-prop fight-body () #:transparent)
;; Inherits fight-body fields; additional fields are listed in constructor order.
(struct speaker-view (column pose decorations) #:transparent)
;; Fields are listed in constructor order.
;; column: Column used to place the speaking/message figure.
;; pose: Current retail pose index.
;; decorations: Immutable decoration views associated with the speaker.
(struct fight-picture (counter bodies message message-number standings speaker aux-id round time)
  #:transparent)
;; Fields are listed in constructor order.
;; counter: Published fighter-frame counter.
;; bodies: Immutable fighter/prop views in painter order.
;; message: Current message identifier published with the fighter picture.
;; message-number: Numeric substitution used by the current message.
;; standings: Fighter slots ordered by the round ranking rules.
;; speaker: Message-speaker state or its published immutable view.
;; aux-id: Auxiliary animation/message identifier.
;; round: Round state or its published round number, according to the containing record.
;; time: Remaining round time in the original packed-BCD representation.
(struct fight-hud (phase master speed round time humans points scores markers belts) #:transparent)
;; Fields are listed in constructor order.
;; phase: Current round/HUD phase; the round owner controls its transitions.
;; master: Wrapped original master service byte, distinct from published frame count.
;; speed: Selected speed tier controlling the service/publication cadence.
;; round: Round state or its published round number, according to the containing record.
;; time: Remaining round time in the original packed-BCD representation.
;; humans: Human-control flags copied into the published HUD.
;; points: Per-fighter bout points, distinct from packed-BCD score.
;; scores: Per-slot published packed-BCD scores.
;; markers: Per-slot player identification markers.
;; belts: Current per-slot belt information used by HUD and rendering.
(struct fight-display (picture hud) #:transparent)
;; Fields are listed in constructor order.
;; picture: Immutable published logical fighter picture.
;; hud: Current score, round and clock presentation.
(struct fight-step (intent scene-request) #:transparent)
;; Fields are listed in constructor order.
;; intent: Sound request for this service tick, or #f.
;; scene-request: Pending transition result, or #f.

; make-fighter : any/c any/c -> fighter?
;   Creates fighter for the supplied arguments.
(define (make-fighter slot human)
  (fighter slot human 0 0 0 0 0 0 0 #f 0 #f #f
           0 0 0 0 0 #f 0 #f 0 0 0 0 0 0 0
           0 #f 0 0 0 0 0 0))

; fighter-at : any/c any/c -> any/c
;   Returns fighter at for the supplied state or lookup arguments.
(define (fighter-at state slot)
  (vector-ref (fight-state-fighters state) slot))

; pair-geometry : any/c any/c -> (values number? integer?)
;   Returns pair geometry for the supplied state or lookup arguments.
(define (pair-geometry actor target)
  (define facing-a (fighter-facing actor))
  (define facing-t (fighter-facing target))
  (define ref-a (+ (fighter-x actor) (if (zero? facing-a) 12 28)))
  (define ref-t (+ (fighter-x target) (if (zero? facing-t) 12 28)))
  (define signed (s8 (u8 (- ref-a ref-t))))
  (values (+ (if (negative? signed) 0 4) (* 2 facing-a) facing-t)
          (quotient (abs signed) 4)))

; fighters-facing? : any/c -> any/c
;   Tests whether fighters facing holds for the supplied state.
(define (fighters-facing? geometry) (or (= geometry 1) (= geometry 6)))
