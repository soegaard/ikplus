# audio/tests

## Responsibility

Regression checks for the audio subsystem; production code is in the parent folder.

[Parent directory](../README.md) · [Game overview](../../README.md)

## Files and folders

| Name | Description |
| --- | --- |
| [README.md](README.md) | Subsystem responsibility, immediate file inventory and navigation. |
| [effects-engine-tests.rkt](effects-engine-tests.rkt) | Audio worker protocol, generations and lifecycle using a self-loaded fake place. |
| [mod-player-tests.rkt](mod-player-tests.rkt) | MOD parsing, playback commands, loops and mixer regressions. |
| [music-bank-tests.rkt](music-bank-tests.rkt) | Original music bank integrity and loading failure checks. |
| [music-mixer-tests.rkt](music-mixer-tests.rkt) | Music/effects mixing, gains and player state checks. |
| [music-sequencer-tests.rkt](music-sequencer-tests.rkt) | Original score sequencing against R66 runtime reference contracts. |
| [paula-voice-tests.rkt](paula-voice-tests.rkt) | Voice sample positions, periods and register behavior. |
| [sample-bank-tests.rkt](sample-bank-tests.rkt) | Effect bank validation, resampling and backend fixtures. |
