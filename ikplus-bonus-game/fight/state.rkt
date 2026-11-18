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
;; slot : exact-integer?
;;   Fighter index in white/red/blue order, 0 through 2.
;; human : exact-integer?
;;   Original human-control flag; zero selects AI.
;; x : exact-integer?
;;   Horizontal fighter origin in logical screen pixels.
;; facing : exact-integer?
;;   Original facing bit, 0 or 1; geometry and sprite mirroring use the same value.
;; pose : exact-integer?
;;   Current retail pose index.
;; request : exact-integer?
;;   Requested move number selected from controls or AI.
;; active : exact-integer?
;;   Move number whose animation is currently running.
;; cursor : exact-integer?
;;   Current entry in the active move’s byte stream.
;; next : exact-integer?
;;   Next animation cursor prepared for publication.
;; held? : boolean?
;;   Whether a human-controlled move is being held at its current frame.
;; hold : exact-integer?
;;   Number of animation services spent holding the current frame.
;; reverse? : boolean?
;;   Whether the move cursor is running backward.
;; reversible? : boolean?
;;   Whether the selected move permits reversal.
;; turn : exact-integer?
;;   Turn marker used while applying the next pose.
;; flags : exact-integer?
;;   Current original pose/control flag byte.
;; previous-flags : exact-integer?
;;   Flag byte saved before the current animation update.
;; threat : exact-integer?
;;   Threat flag used by opponent selection and contact rules.
;; idle : exact-integer?
;;   Idle/move-selection counter used by the animation scheduler.
;; recovery? : boolean?
;;   Whether the actor is in its recovery sequence.
;; hit : exact-integer?
;;   Current original hit classification/state.
;; hit-this-pass? : boolean?
;;   Whether contact was accepted during the current service pass.
;; hit-ticks : exact-integer?
;;   Hit-marker timer copied into published fighter pictures.
;; wait-ticks : exact-integer?
;;   Wait counter used by fighter service scheduling.
;; award-ticks : exact-integer?
;;   Duration counter for the floating score award.
;; award-id : exact-integer?
;;   Artwork/message identifier for the current score award.
;; award-slot : exact-integer?
;;   Scoring slot associated with the floating award.
;; award-x : exact-integer?
;;   Logical X placement of the floating award.
;; award-y : exact-integer?
;;   Logical Y placement of the floating award.
;; mark-phase : exact-integer?
;;   Animation phase of the hit/award marker.
;; burst? : boolean?
;;   Whether the impact burst is included in the published picture.
;; burst-x : exact-integer?
;;   Logical X placement of the impact burst.
;; last-request : exact-integer?
;;   Previous requested move used for activity and round-end rules.
;; points : exact-integer?
;;   Per-fighter bout points, distinct from packed-BCD score.
;; round-score : exact-integer?
;;   Current round’s packed-BCD score.
;; total-score : exact-integer?
;;   Accumulated packed-BCD score across rounds.
;; marker-ticks : exact-integer?
;;   Remaining time for the player identification marker.

(struct fight-round
  (number time divider difficulty human-count response initiative target-bias
          bonus-counter next-bonus-bomb? destination phase hold
          standings ranked-humans outcome result-message message message-number
          suppress-recovery-sound? first-attack aux-id aux-ticks trousers-request?)
  #:mutable #:transparent)
;; number : exact-integer?
;;   Round number displayed and used by progression.
;; time : exact-integer?
;;   Remaining round time in the original packed-BCD representation.
;; divider : exact-integer?
;;   Subsecond countdown used before decrementing the round clock.
;; difficulty : exact-integer?
;;   Current difficulty index for the original AI tables.
;; human-count : exact-integer?
;;   Number of human-controlled fighters in this round.
;; response : exact-integer?
;;   AI response threshold derived from round difficulty.
;; initiative : exact-integer?
;;   AI initiative threshold derived from round difficulty.
;; target-bias : exact-integer?
;;   Difficulty-dependent target selection bias.
;; bonus-counter : exact-integer?
;;   Round progression counter used to schedule bonuses.
;; next-bonus-bomb? : boolean?
;;   Whether the next nominal bonus is bombs rather than balls.
;; destination : symbol?
;;   Pending progression destination selected at round end.
;; phase : symbol?
;;   Current round/HUD phase; the round owner controls its transitions.
;; hold : exact-integer?
;;   Number of animation services spent holding the current frame.
;; standings : (listof exact-nonnegative-integer?)
;;   Fighter slots ordered by the round ranking rules.
;; ranked-humans : exact-integer?
;;   Human participants retained by the ranking pass.
;; outcome : (or/c exact-integer? local-result?)
;;   Completed round result used for progression.
;; result-message : (or/c #f (or/c exact-integer? local-result?))
;;   Message selected to describe the completed result.
;; message : (or/c #f (or/c exact-integer? local-result?))
;;   Current message identifier published with the fighter picture.
;; message-number : exact-integer?
;;   Numeric substitution used by the current message.
;; suppress-recovery-sound? : boolean?
;;   Whether this transition suppresses the ordinary recovery effect.
;; first-attack : exact-integer?
;;   Bookkeeping for the round’s first accepted attack.
;; aux-id : exact-integer?
;;   Auxiliary animation/message identifier.
;; aux-ticks : exact-integer?
;;   Remaining services for the auxiliary animation.
;; trousers-request? : boolean?
;;   Pending trousers gag activation, consumed by round service.

(struct fight-sound-state (enabled? previous-poses foreground service delay delayed-id)
  #:mutable #:transparent)
;; enabled? : boolean?
;;   Whether new fight sound requests are accepted.
;; previous-poses : (vectorof exact-integer?)
;;   Last observed pose per fighter, used to detect sound-triggering changes.
;; foreground : (or/c #f request?)
;;   Foreground fighter/sound selection used by its owning record.
;; service : (or/c #f request?)
;;   Pending sound request serviced on the next sound update.
;; delay : exact-integer?
;;   Service countdown for a delayed effect.
;; delayed-id : (or/c #f exact-integer?)
;;   Effect number selected when the delay expires.

(struct fight-state
  (bank random initial-humans rules speed fighters round sound
        tick master active-service-count frame-counter wait-count foreground prepared presented
        pending-score pending-points score-latch belts pending-belts
        speaker event-sink scene-request last-contact bonus-gate
        pause pause-cooldown pause-request)
  #:mutable #:transparent)
;; bank : fight-bank?
;;   Prepared fight tables, poses and sprite data shared by the session.
;; random : title-random?
;;   Dedicated random source; may be a supplied-word source in replays.
;; initial-humans : (vectorof exact-nonnegative-integer?)
;;   Original participant flags restored by session reset.
;; rules : symbol?
;;   Solo/campaign or local multiplayer progression policy.
;; speed : exact-integer?
;;   Selected speed tier controlling the service/publication cadence.
;; fighters : (or/c #f (vectorof fighter?))
;;   Three mutable fighter records in white/red/blue slot order.
;; round : (or/c #f fight-round?)
;;   Round state or its published round number, according to the containing record.
;; sound : (or/c #f fight-sound-state?)
;;   Mutable fight sound arbitration state.
;; tick : exact-integer?
;;   Total 50 Hz calls to the fight service.
;; master : exact-integer?
;;   Wrapped original master service byte, distinct from published frame count.
;; active-service-count : exact-integer?
;;   Services that advanced active fight work after speed/pause gates.
;; frame-counter : exact-integer?
;;   Count of fighter picture publications.
;; wait-count : exact-integer?
;;   Remaining speed-gate wait before foreground work.
;; foreground : exact-integer?
;;   Foreground fighter/sound selection used by its owning record.
;; prepared : (or/c #f fight-picture?)
;;   Next immutable picture, waiting for the original publication boundary.
;; presented : (or/c #f fight-picture?)
;;   Current immutable picture visible to renderers.
;; pending-score : exact-integer?
;;   Per-slot score changes waiting for the score publication boundary.
;; pending-points : exact-integer?
;;   Per-slot bout point changes waiting for publication.
;; score-latch : exact-integer?
;;   Score update latch used by the original phased publication order.
;; belts : (or/c #f (listof exact-nonnegative-integer?))
;;   Current per-slot belt information used by HUD and rendering.
;; pending-belts : (or/c #f (listof exact-nonnegative-integer?))
;;   Per-slot belt changes waiting for publication.
;; speaker : (or/c #f message-speaker?)
;;   Message-speaker state or its published immutable view.
;; event-sink : (or/c #f procedure?)
;;   Optional callback for deterministic model events and diagnostics.
;; scene-request : (or/c #f (or/c symbol? fight-bonus-handoff? fight-match-over?
;;     fight-demo-finished?))
;;   Pending transition result, or #f.
;; last-contact : (or/c #f fight-contact?)
;;   Most recent accepted contact for diagnostics.
;; bonus-gate : (or/c #f bonus-gate?)
;;   Handoff and credited-award sequences guarding a bonus transition.
;; pause : (or/c #f pause-display?)
;;   Animated pause state, or #f when ordinary fight service is active.
;; pause-cooldown : exact-integer?
;;   Remaining service ticks before another pause toggle is accepted.
;; pause-request : (or/c #f symbol?)
;;   Requested pause transition awaiting the publication boundary.

;; These value records never reference live fighter or round objects. HUD
;; writes may change between body publications, just as on the Amiga.
(struct fight-body
  (slot x facing pose hit-ticks mark-phase award-ticks award-id award-slot award-x award-y
        burst? burst-x)
  #:transparent)
;; slot : exact-integer?
;;   Fighter index in white/red/blue order, 0 through 2.
;; x : exact-integer?
;;   Horizontal fighter origin in logical screen pixels.
;; facing : exact-integer?
;;   Original facing bit, 0 or 1; geometry and sprite mirroring use the same value.
;; pose : exact-integer?
;;   Current retail pose index.
;; hit-ticks : exact-integer?
;;   Hit-marker timer copied into published fighter pictures.
;; mark-phase : exact-integer?
;;   Animation phase of the hit/award marker.
;; award-ticks : exact-integer?
;;   Duration counter for the floating score award.
;; award-id : exact-integer?
;;   Artwork/message identifier for the current score award.
;; award-slot : exact-integer?
;;   Scoring slot associated with the floating award.
;; award-x : exact-integer?
;;   Logical X placement of the floating award.
;; award-y : exact-integer?
;;   Logical Y placement of the floating award.
;; burst? : boolean?
;;   Whether the impact burst is included in the published picture.
;; burst-x : exact-integer?
;;   Logical X placement of the impact burst.
(struct fight-prop fight-body () #:transparent)
;; Inherits the documented fields and types from fight-body; identifies a decorative prop.
(struct speaker-view (column pose decorations) #:transparent)
;; column : exact-integer?
;;   Column used to place the speaking/message figure.
;; pose : exact-integer?
;;   Current retail pose index.
;; decorations : (listof (list/c exact-integer? exact-integer? exact-integer?))
;;   Decoration phase, x and y triples already placed for this displayed frame.
(struct fight-picture (counter bodies message message-number standings speaker aux-id round time)
  #:transparent)
;; counter : exact-integer?
;;   Published fighter-frame counter.
;; bodies : (listof fight-body?)
;;   Immutable fighter/prop views in painter order.
;; message : (or/c #f (or/c exact-integer? local-result?))
;;   Current message identifier published with the fighter picture.
;; message-number : (or/c #f exact-integer?)
;;   Numeric substitution used by the current message.
;; standings : (or/c #f (listof exact-nonnegative-integer?))
;;   Fighter slots ordered by the round ranking rules.
;; speaker : (or/c #f speaker-view?)
;;   Message-speaker state or its published immutable view.
;; aux-id : (or/c #f exact-integer?)
;;   Auxiliary animation/message identifier.
;; round : exact-integer?
;;   Round state or its published round number, according to the containing record.
;; time : exact-integer?
;;   Remaining round time in the original packed-BCD representation.
(struct fight-hud (phase master speed round time humans points scores markers belts) #:transparent)
;; phase : symbol?
;;   Current round/HUD phase; the round owner controls its transitions.
;; master : exact-integer?
;;   Wrapped original master service byte, distinct from published frame count.
;; speed : exact-integer?
;;   Selected speed tier controlling the service/publication cadence.
;; round : exact-integer?
;;   Round state or its published round number, according to the containing record.
;; time : exact-integer?
;;   Remaining round time in the original packed-BCD representation.
;; humans : (listof exact-nonnegative-integer?)
;;   Human-control flags copied into the published HUD.
;; points : (listof exact-nonnegative-integer?)
;;   Per-fighter bout points, distinct from packed-BCD score.
;; scores : (listof exact-nonnegative-integer?)
;;   Per-slot published packed-BCD scores.
;; markers : (listof exact-nonnegative-integer?)
;;   Per-slot player identification markers.
;; belts : (listof exact-nonnegative-integer?)
;;   Current per-slot belt information used by HUD and rendering.
(struct fight-display (picture hud) #:transparent)
;; picture : fight-picture?
;;   Immutable published logical fighter picture.
;; hud : fight-hud?
;;   Current score, round and clock presentation.
(struct fight-step (intent scene-request) #:transparent)
;; intent : (or/c #f effect-intent?)
;;   Sound request for this service tick, or #f.
;; scene-request : (or/c #f (or/c symbol? fight-bonus-handoff? fight-match-over?
;;     fight-demo-finished?))
;;   Pending transition result, or #f.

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
