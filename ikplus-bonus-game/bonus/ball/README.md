# bonus/ball

## Responsibility

Ball/shield bonus simulation, contacts, hit recovery, scoring and presentation.

[Parent directory](../README.md) · [Game overview](../../README.md)

## Files and folders

| Name | Description |
| --- | --- |
| [README.md](README.md) | Subsystem responsibility, immediate file inventory and navigation. |
| [collision.rkt](collision.rkt) | Published fighter/shield collision planes and ordered contacts. |
| [hit-reaction.rkt](hit-reaction.rkt) | Original hit-reaction animation, placement and reaction shadow rows. |
| [masks.rkt](masks.rkt) | Load candidate ball opacity masks and perform mask-related geometry checks. |
| [render.rkt](render.rkt) | Draws the ball bonus, its fighter and shield, HUD and opt-in diagnostics. |
| [retail-entropy.rkt](retail-entropy.rkt) | Reference RAM-based entropy and original ball-spawn choices. |
| [score.rkt](score.rkt) | Ball deflection/completion scoring state. |
| [session.rkt](session.rkt) | Ball bonus service ordering, reactions and completion; extract shared award type. |
| [shadows.rkt](shadows.rkt) | Selects shield-fighter and hit-reaction floor-shadow rows for the ball bonus. |
| [shield.rkt](shield.rkt) | Shield stance machine and fighter/shield placement; extract joystick encoding. |
| [world.rkt](world.rkt) | Split generic projectile motion from ball-specific world/spawn rules. |
| [tests/](tests/README.md) | Regression checks for the bonus/ball subsystem; production code is in the parent folder. |
