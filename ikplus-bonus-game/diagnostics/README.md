# diagnostics

## Responsibility

Optional event traces, bounded timing statistics and throttled diagnostic controls.

[Parent directory](../README.md) · [Game overview](../README.md)

## Files and folders

| Name | Description |
| --- | --- |
| [README.md](README.md) | Subsystem responsibility, immediate file inventory and navigation. |
| [constants.rkt](constants.rkt) | Defines diagnostics sampling limits and displayed projectile variant names. |
| [event-trace.rkt](event-trace.rkt) | Bounded GUI-event tracing, log collection and CSV output. |
| [timing.rkt](timing.rkt) | Records bounded frame gaps, timer catch-up and GC correlation outside the model. |
| [trace-session.rkt](trace-session.rkt) | Owns trace sessions, restart generations and automatic five-second saving. |
| [window.rkt](window.rkt) | Owns the optional diagnostics window and throttles its labels to 250 ms. |
| [captures/](captures/README.md) | Recorded reference showcases, batched PNG export and cancellation/cleanup. |
| [tests/](tests/README.md) | Regression checks for the diagnostics subsystem; production code is in the parent folder. |
