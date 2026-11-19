#lang racket/base

;;; Fight / Mutable State and Published Views

;; Defines the records shared by fight simulation and presentation, and the coordinate helpers used
;; by AI and contact detection. Mutable fighter, fight-round, fight-sound-state and fight-state
;; records hold ongoing simulation; immutable body, picture, HUD and display records describe what a
;; renderer may show.
;;
;; Slots 0..2 identify white, red and blue. Fighter X anchors use two-pixel units before the
;; renderer's 32-pixel subtraction, facing is a bit, and pose/move/cursor values refer to original
;; byte tables. Round time, level and scores use packed BCD where documented below. Service ticks and
;; published frame counters are separate clocks. Published records contain copied values rather than
;; references to mutable fighters or rounds.
;;
;; The exported structure interfaces let subsystem modules update or inspect their specific fields.
;; make-fighter creates cleared fighter state and fighter-at selects a slot. pair-geometry computes
;; an orientation code and distance bucket from byte-wrapped facing anchors; fighters-facing?
;; recognizes the two mutually facing codes.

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
;;   Horizontal body anchor in two-pixel units; rendering doubles it and subtracts 32 screen pixels.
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
;;   Recovery wait counted down after hit-ticks reaches zero; human input or AI difficulty may end the
;;   wait early.
;; award-ticks : exact-integer?
;;   Duration counter for the floating score award.
;; award-id : exact-integer?
;;   Artwork/message identifier for the current score award.
;; award-slot : exact-integer?
;;   Scoring slot associated with the floating award.
;; award-x : exact-integer?
;;   Floating award's horizontal anchor in two-pixel units, before the screen offset.
;; award-y : exact-integer?
;;   Floating award's vertical position in logical screen pixels.
;; mark-phase : exact-integer?
;;   Animation phase of the hit/award marker.
;; burst? : boolean?
;;   Whether the impact burst is included in the published picture.
;; burst-x : exact-integer?
;;   Impact-burst horizontal anchor in two-pixel units, before the screen offset.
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
;;   Packed-BCD level number displayed in the HUD and advanced by campaign progression.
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
;;   Round lifecycle stage, such as fight, recover, announce, time-award or await-bonus.
;; hold : exact-integer?
;;   Remaining 50 Hz services before the current result or transition phase may advance.
;; standings : (listof exact-nonnegative-integer?)
;;   Fighter slots ordered by the round ranking rules.
;; ranked-humans : exact-integer?
;;   Three-bit human-control mask in standings order, used to select the original result-table entry.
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
;;   Pending animation sound request, promoted before the service-lane request, or #f when empty.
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
;;   Mutable round clock, rankings and progression state for this fight session.
;; sound : (or/c #f fight-sound-state?)
;;   Mutable fight sound arbitration state.
;; tick : exact-integer?
;;   Total 50 Hz calls to the fight service.
;; master : exact-integer?
;;   Wrapped original master service byte, distinct from published frame count.
;; active-service-count : exact-integer?
;;   Wrapping byte count incremented on each fight service, including animated pause.
;; frame-counter : exact-integer?
;;   Count of fighter picture publications.
;; wait-count : exact-integer?
;;   Elapsed services since the previous foreground publication, compared against the selected speed
;;   threshold.
;; foreground : exact-integer?
;;   Slot 0 or 1 to paint in front of the other; the blue fighter is painted behind both.
;; prepared : (or/c #f fight-picture?)
;;   Next immutable picture, waiting for the original publication boundary.
;; presented : (or/c #f fight-picture?)
;;   Current immutable picture visible to renderers.
;; pending-score : exact-integer?
;;   Packed-BCD hundreds to credit to the next score recipient when the score latch is clear.
;; pending-points : exact-integer?
;;   Round-point increment applied to the attacking fighter after a resolved hit.
;; score-latch : exact-integer?
;;   Score update latch used by the original phased publication order.
;; belts : (or/c #f (listof exact-nonnegative-integer?))
;;   Current per-slot belt information used by HUD and rendering.
;; pending-belts : (or/c #f (listof exact-nonnegative-integer?))
;;   Per-slot belt changes waiting for publication.
;; speaker : (or/c #f message-speaker?)
;;   Mutable speaker-placement and decoration state used when preparing message pictures.
;; event-sink : (or/c #f (-> symbol? any/c any/c))
;;   Receives a model-event kind and its kind-specific payload; the return value is ignored.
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
;;   Published horizontal body anchor in two-pixel units, before the 32-pixel screen adjustment.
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
;;   Published award anchor in two-pixel horizontal units.
;; award-y : exact-integer?
;;   Published award position in logical screen rows.
;; burst? : boolean?
;;   Whether the impact burst is included in the published picture.
;; burst-x : exact-integer?
;;   Published impact-burst anchor in two-pixel horizontal units.
(struct fight-prop fight-body () #:transparent)
;; Inherits the documented fields and types from fight-body; identifies a decorative prop.
(struct speaker-view (column pose decorations) #:transparent)
;; column : exact-integer?
;;   Eight-pixel screen column chosen for the speaker and its message box.
;; pose : exact-integer?
;;   Current retail pose index.
;; decorations : (listof (list/c exact-integer? exact-integer? exact-integer?))
;;   Published decoration triples: sprite phase, coarse horizontal offset and vertical pixel offset
;;   relative to the speaker.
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
;;   Published speaker pose, placement and decoration drawings, or #f when no speaker is visible.
;; aux-id : (or/c #f exact-integer?)
;;   Auxiliary animation/message identifier.
;; round : exact-integer?
;;   Packed-BCD level number latched when this foreground picture was published.
;; time : exact-integer?
;;   Remaining round time in the original packed-BCD representation.
(struct fight-hud (phase master speed round time humans points scores markers belts) #:transparent)
;; phase : symbol?
;;   Display mode selecting TIME, DEMO, BONUS or PAUSE status text and related HUD behavior.
;; master : exact-integer?
;;   Wrapped original master service byte, distinct from published frame count.
;; speed : exact-integer?
;;   Selected speed tier controlling the service/publication cadence.
;; round : exact-integer?
;;   Packed-BCD level number shown beside the LV label.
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

; make-fighter : (integer-in 0 2) (integer-in 0 1) -> fighter?
;   Creates a fighter with the specified slot and human flag and cleared animation, score and
;   hit-feedback state.
(define (make-fighter slot human)
  (fighter slot human 0 0 0 0 0 0 0 #f 0 #f #f
           0 0 0 0 0 #f 0 #f 0 0 0 0 0 0 0
           0 #f 0 0 0 0 0 0))

; fighter-at : fight-state? (integer-in 0 2) -> fighter?
;   Returns the mutable fighter record occupying a numbered slot in the session.
(define (fighter-at state slot)
  (vector-ref (fight-state-fighters state) slot))

; pair-geometry : fighter? fighter? -> (values (integer-in 0 7) (integer-in 0 32))
;   Returns a facing/relative-side code and facing-anchor distance divided by four, using byte-wrapped
;   separation.
(define (pair-geometry actor target)
  (define facing-a (fighter-facing actor))
  (define facing-t (fighter-facing target))
  (define ref-a (+ (fighter-x actor) (if (zero? facing-a) 12 28)))
  (define ref-t (+ (fighter-x target) (if (zero? facing-t) 12 28)))
  (define signed (s8 (u8 (- ref-a ref-t))))
  (values (+ (if (negative? signed) 0 4) (* 2 facing-a) facing-t)
          (quotient (abs signed) 4)))

; fighters-facing? : (integer-in 0 7) -> boolean?
;   Recognizes orientation codes 1 and 6, where the two fighters face each other.
(define (fighters-facing? geometry) (or (= geometry 1) (= geometry 6)))
