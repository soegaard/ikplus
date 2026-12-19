# audio

## Responsibility

Original effects/music and MOD playback, mixing, audio worker protocol and PCM backend.
The worker loads libsoxr when preparing the effects and libao when opening the output.
The launch guide gives the native installation command. [Sound setup](../../README.md#sound)

[Parent directory](../README.md) · [Game overview](../README.md)

## Files and folders

| Name | Description |
| --- | --- |
| [README.md](README.md) | Subsystem responsibility, immediate file inventory and navigation. |
| [audio-trace.rkt](audio-trace.rkt) | Audio request, promotion and submission trace records. |
| [effects-engine.rkt](effects-engine.rkt) | Application-side audio worker lifecycle, generations and requests. |
| [effects-worker.rkt](effects-worker.rkt) | Audio-place service loop, playback and Christmas MOD loading. |
| [libao-pcm.rkt](libao-pcm.rkt) | Native PCM device, blocking writes, and Core Audio startup reserve. |
| [mod-player.rkt](mod-player.rkt) | MOD parsing, tracker sequencing and sample playback state. |
| [music-bank.rkt](music-bank.rkt) | Load and access the packaged original IK+ music image. |
| [music-mixer.rkt](music-mixer.rkt) | Combine the original/MOD music players with the effects voice. |
| [music-sequencer.rkt](music-sequencer.rkt) | Interpret the original IK+ score and its 50 Hz service commands. |
| [native-library.rkt](native-library.rkt) | Find the installed libao and libsoxr libraries. |
| [paula-voice.rkt](paula-voice.rkt) | Software sample voice with Paula-style period and register behavior. |
| [pcm-backend.rkt](pcm-backend.rkt) | Present one PCM sink to the worker and finalize WAV file output. |
| [protocol.rkt](protocol.rkt) | Shared audio intent and worker-message data definitions. |
| [sample-bank.rkt](sample-bank.rkt) | Load, verify and prepare original effect sample banks. |
| [soxr-pcm.rkt](soxr-pcm.rkt) | Resample a complete mono PCM sample with libsoxr. |
| [tests/](tests/README.md) | Regression checks for the audio subsystem; production code is in the parent folder. |
