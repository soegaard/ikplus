# bonus/common

## Responsibility

Projectile arithmetic, award records and sound requests shared by ball and bomb bonuses.

[Parent directory](../README.md) · [Game overview](../../README.md)

## Files and folders

| Name | Description |
| --- | --- |
| [README.md](README.md) | Subsystem responsibility, immediate file inventory and navigation. |
| [award.rkt](award.rkt) | Defines the award value shared by both bonus games and campaign progression. |
| [projectile.rkt](projectile.rkt) | Implements shared 16-bit projectile motion and 8.8 fixed-point screen coordinates. |
| [sound.rkt](sound.rkt) | Shared bonus sound latches, cooldowns, delayed cries and shield-hit promotion. |
| [tests/](tests/README.md) | Regression checks for the bonus/common subsystem; production code is in the parent folder. |
