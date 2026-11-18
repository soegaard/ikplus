# audio

## Responsibility

Original effects/music and MOD playback, mixing, audio worker protocol and PCM backend.

[Parent directory](../README.md) · [Game overview](../README.md)

## Files and folders

| Name | Description |
| --- | --- |
| [README.md](README.md) | Subsystem responsibility, immediate file inventory and navigation. |
| [audio-trace.rkt](audio-trace.rkt) | Audio request, promotion and submission trace records. |
| [effects-engine.rkt](effects-engine.rkt) | Application-side audio worker lifecycle, generations and requests. |
| [effects-worker.rkt](effects-worker.rkt) | Audio-place service loop, playback and Christmas MOD loading. |
| [mod-player.rkt](mod-player.rkt) | MOD parsing, tracker sequencing and sample playback state. |
| [music-bank.rkt](music-bank.rkt) | Load and access the packaged original IK+ music image. |
| [music-mixer.rkt](music-mixer.rkt) | Combine the original/MOD music players with the effects voice. |
| [music-sequencer.rkt](music-sequencer.rkt) | Interpret the original IK+ score and its 50 Hz service commands. |
| [paula-voice.rkt](paula-voice.rkt) | Software sample voice with Paula-style period and register behavior. |
| [pcm-backend.rkt](pcm-backend.rkt) | Open/write/prime/close the racket-audio PCM device backend. |
| [protocol.rkt](protocol.rkt) | Shared audio intent and worker-message data definitions. |
| [sample-bank.rkt](sample-bank.rkt) | Load, verify and prepare original effect sample banks. |
| [tests/](tests/README.md) | Regression checks for the audio subsystem; production code is in the parent folder. |
