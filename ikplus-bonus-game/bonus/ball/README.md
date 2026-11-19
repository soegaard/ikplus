# bonus/ball

## Responsibility

Ball/shield bonus simulation, contacts, hit recovery, scoring and presentation.

[Parent directory](../README.md) · [Game overview](../../README.md)

## Files and folders

| Name | Description |
| --- | --- |
| [README.md](README.md) | Subsystem responsibility, immediate file inventory and navigation. |
| [collision.rkt](collision.rkt) | Published fighter/shield collision planes and ordered contacts. |
| [hit-reaction.rkt](hit-reaction.rkt) | Hit recovery and documented embedded move steps, pose spans and shadow rows. |
| [masks.rkt](masks.rkt) | Load candidate ball opacity masks and perform mask-related geometry checks. |
| [render.rkt](render.rkt) | Draws the ball bonus, its fighter and shield, HUD and opt-in diagnostics. |
| [retail-entropy.rkt](retail-entropy.rkt) | Reference RAM-based entropy and original ball-spawn choices. |
| [score.rkt](score.rkt) | Ball deflection/completion scoring state. |
| [session.rkt](session.rkt) | Ball bonus service ordering, reactions and completion; extract shared award type. |
| [shadows.rkt](shadows.rkt) | Selects shield-fighter and hit-reaction floor-shadow rows for the ball bonus. |
| [shield.rkt](shield.rkt) | Shield stance machine and fighter/shield placement; extract joystick encoding. |
| [world.rkt](world.rkt) | Split generic projectile motion from ball-specific world/spawn rules. |
| [tests/](tests/README.md) | Regression checks for the bonus/ball subsystem; production code is in the parent folder. |

## Reaction tables

`hit-reaction.rkt` embeds the two seven-step knockdown animations as vectors of
`#(pose dx flags)` triples. The comments explain signed two-pixel displacement,
facing, the terminal flag and the original parallel-array addresses. Pose IDs
40..47 index eight edge spans and eight shadow vectors; each shadow contains
eight rows encoded as 20 hexadecimal digits (80 bits per row), with bit order
and screen placement documented beside the data.

[reactions.json](../../assets/fighters/reactions.json) remains an offline reference
for all embedded values and the raster hashes of the pose artwork. The game loads
the fighter PNGs, but no longer reads this JSON. Run
`python3 tools/python/run.py validate` from the game root to compare every move
step, span and shadow row with the reference and check the associated PNGs.
