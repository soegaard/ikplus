#lang racket/base

(provide (struct-out effect-intent)
         (struct-out play-effect)
         (struct-out restart-prefill)
         (struct-out playback-state)
         (struct-out audio-output-event))

;; Created by the simulation. It does not carry a wall-clock timestamp.
(struct effect-intent (tick id spawn-count period volume) #:prefab)
(struct play-effect (generation sequence intent due-ms) #:prefab)
(struct restart-prefill (deadline-ms reply) #:prefab)
;; Complete desired state, so the client can replace an unsent update.
(struct playback-state (generation gain play tracing? prefill music? music-gain paused? christmas?) #:prefab)
(struct audio-output-event (phase play time-ms detail) #:prefab)
