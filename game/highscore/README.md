# highscore

## Responsibility

Original Top 50 presentation, initials entry and asynchronous persistent score storage.

[Parent directory](../README.md) · [Game overview](../README.md)

## Files and folders

| Name | Description |
| --- | --- |
| [README.md](README.md) | Subsystem responsibility, immediate file inventory and navigation. |
| [bank.rkt](bank.rkt) | Load original high-score tables and border artwork. |
| [composite.rkt](composite.rkt) | Compose the Top 50 and its moving colored border. |
| [fighters.rkt](fighters.rkt) | Fighter placement/animation for browsing and initials entry. |
| [render.rkt](render.rkt) | Present high-score composition with the shared fighter renderer. |
| [session.rkt](session.rkt) | Browser scrolling, initials input, timeout and finalization. |
| [store.rkt](store.rkt) | Asynchronous high-score persistence and completion messages. |
| [table.rkt](table.rkt) | Default table, candidate qualification and score insertion. |
| [tests/](tests/README.md) | Regression checks for the highscore subsystem; production code is in the parent folder. |
