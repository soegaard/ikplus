# input/tests

## Responsibility

Regression checks for the input subsystem; production code is in the parent folder.

[Parent directory](../README.md) · [Game overview](../../README.md)

## Files and folders

| Name | Description |
| --- | --- |
| [README.md](README.md) | Subsystem responsibility, immediate file inventory and navigation. |
| [controller-tests.rkt](controller-tests.rkt) | Controller abstraction, device selection and lifecycle. |
| [fixtures.rkt](fixtures.rkt) | Fake devices and reusable input event fixtures. |
| [multiplayer-tests.rkt](multiplayer-tests.rkt) | Device-to-player ownership and recovery/reassignment. |
| [native-tests.rkt](native-tests.rkt) | Native SDL/mapping checks using the recorded NES30 fixture. |
| [replay-tests.rkt](replay-tests.rkt) | Controller replay behavior and action routing. |
| [state-tests.rkt](state-tests.rkt) | Held/consumed controls, fresh edges, focus and release gates. |
| [fixtures/](fixtures/README.md) | Recorded USB NES30 observations for deterministic controller regression tests. |
