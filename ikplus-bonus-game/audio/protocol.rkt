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
;; Fields are listed in constructor order.
;; tick: Simulation service tick at which the effect was selected; no wall-clock timestamp.
;; id: Original effect number resolved by the prepared sample bank.
;; spawn-count: Bonus spawn count used by the original effect-period rules.
;; period: Paula period controlling sample pitch, or the intent’s default-period sentinel.
;; volume: Original effect volume before application gain.
(struct play-effect (generation sequence intent due-ms) #:prefab)
;; Fields are listed in constructor order.
;; generation: Restart generation used by the worker to discard stale effects.
;; sequence: Monotonic effect sequence number within the engine’s lifetime.
;; intent: Immutable effect-intent selected by simulation.
;; due-ms: Requested playback time in monotonic milliseconds.
(struct restart-prefill (deadline-ms reply) #:prefab)
;; Fields are listed in constructor order.
;; deadline-ms: Monotonic deadline for acknowledging the pre-GC silence reserve.
;; reply: Place-channel endpoint used to acknowledge the reserved playback deadline.
;; Complete desired state, so the client can replace an unsent update.
(struct playback-state (generation gain play tracing? prefill music? music-gain paused?
                                   christmas?) #:prefab)
;; Fields are listed in constructor order.
;; generation: Restart generation used by the worker to discard stale effects.
;; gain: Master output gain as a real fraction from 0 to 1.
;; play: The current play-effect request, or #f when no new effect is requested.
;; tracing?: Whether the worker should report playback timing observations.
;; prefill: A restart-prefill request, or #f during normal playback.
;; music?: Whether music rendering is enabled independently of effects.
;; music-gain: Music-only gain, multiplied by master gain.
;; paused?: Whether playback should hold its musical timeline.
;; christmas?: Whether music selection uses the seasonal MOD playlist.
(struct audio-output-event (phase play time-ms detail) #:prefab)
;; Fields are listed in constructor order.
;; phase: Playback observation category reported by the worker.
;; play: The current play-effect request, or #f when no new effect is requested.
;; time-ms: Observation timestamp in monotonic milliseconds.
;; detail: Phase-specific diagnostic payload; it is not a new playback command.
