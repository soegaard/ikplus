#lang racket/base

;;; Audio / Protocol
;; Shared audio intent and worker-message data definitions.

(provide (struct-out effect-intent)
         (struct-out play-effect)
         (struct-out restart-prefill)
         (struct-out playback-state)
         (struct-out audio-output-event))

;; Created by the simulation. It does not carry a wall-clock timestamp.
(struct effect-intent (tick id spawn-count period volume) #:prefab)
;; tick : exact-nonnegative-integer?
;;   Simulation service tick at which the effect was selected; no wall-clock timestamp.
;; id : exact-nonnegative-integer?
;;   Original effect number resolved by the prepared sample bank.
;; spawn-count : exact-nonnegative-integer?
;;   Bonus spawn count used by the original effect-period rules.
;; period : exact-nonnegative-integer?
;;   Paula period controlling sample pitch, or the intent’s default-period sentinel.
;; volume : exact-nonnegative-integer?
;;   Original effect volume before application gain.
(struct play-effect (generation sequence intent due-ms) #:prefab)
;; generation : exact-nonnegative-integer?
;;   Restart generation used by the worker to discard stale effects.
;; sequence : exact-nonnegative-integer?
;;   Monotonic effect sequence number within the engine’s lifetime.
;; intent : effect-intent?
;;   Immutable effect-intent selected by simulation.
;; due-ms : real?
;;   Requested playback time in monotonic milliseconds.
(struct restart-prefill (deadline-ms reply) #:prefab)
;; deadline-ms : real?
;;   Monotonic deadline for acknowledging the pre-GC silence reserve.
;; reply : place-channel?
;;   Place-channel endpoint used to acknowledge the reserved playback deadline.
;; Complete desired state, so the client can replace an unsent update.
(struct playback-state (generation gain play tracing? prefill music? music-gain paused?
                                   christmas?) #:prefab)
;; generation : exact-nonnegative-integer?
;;   Restart generation used by the worker to discard stale effects.
;; gain : real?
;;   Master output gain as a real fraction from 0 to 1.
;; play : (or/c #f play-effect?)
;;   The current play-effect request, or #f when no new effect is requested.
;; tracing? : boolean?
;;   Whether the worker should report playback timing observations.
;; prefill : (or/c #f restart-prefill?)
;;   A restart-prefill request, or #f during normal playback.
;; music? : boolean?
;;   Whether music rendering is enabled independently of effects.
;; music-gain : real?
;;   Music-only gain, multiplied by master gain.
;; paused? : boolean?
;;   Whether playback should hold its musical timeline.
;; christmas? : boolean?
;;   Whether music selection uses the seasonal MOD playlist.
(struct audio-output-event (phase play time-ms detail) #:prefab)
;; phase : symbol?
;;   Playback observation category reported by the worker.
;; play : (or/c #f play-effect?)
;;   The current play-effect request, or #f when no new effect is requested.
;; time-ms : real?
;;   Observation timestamp in monotonic milliseconds.
;; detail : (or/c #f exact-nonnegative-integer?)
;;   Phase-specific diagnostic payload; it is not a new playback command.
