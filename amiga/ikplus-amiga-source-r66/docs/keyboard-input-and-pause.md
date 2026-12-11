# Keyboard input, global commands and pause

This chapter follows physical input from the Amiga hardware to the game's
command handlers. It also explains the separate pause display.

The important distinction is:

```text
physical keyboard or joystick state
    -> translated game codes
    -> key history or joystick code
    -> global command service or fighter-input service
```

The VBlank input service samples hardware. It does not itself choose a fighter
move. Fighter move translation is described in
[human input, moves and animation](fighter-input-and-animation.md).

## 1. Keyboard event sampling

`PollKeyboardAndJoysticks` checks the custom-chip PORTS interrupt request.
When that request is present, it reads one serial keyboard byte from
`CIAA_SDR`.

The raw byte is transformed in this order:

1. rotate the low byte right once;
2. invert the low byte;
3. compare the complete result with `PreviousRawKeyboardEvent`;
4. use bits 0..6 as an index into `KeyboardCodeTranslation`;
5. copy raw bit 7 to the translated result.

Bit 7 means release. The remaining bits form a game-specific key code.
These codes are not ASCII and do not use the AmigaOS keymap.

The translation table has 128 entries. `$FF` means that the physical key
position is not mapped. Names such as F1, Space or A in the documentation
refer to QWERTY physical positions. A national keyboard can have a different
legend printed on the same position.

An event identical to the previous complete raw event is ignored. A press and
a release of the same key are different because bit 7 differs.

## 2. Five history bytes

The game keeps five translated bytes at `RecentKeyHistory`.

For a press, the old bytes move as follows:

```text
old 0 -> new 1
old 1 -> new 2
old 2 -> new 3
old 3 -> new 4
new press -> new 0
```

A release does not shift the history. It only replaces byte 0. A translated
`$FF` follows the same path because its high bit is set.

`PackRecentKeyHistory` later packs bytes 3,2,1,0 into one big-endian longword:

```text
history[3] history[2] history[1] history[0]
```

History byte 4 is retained but is not part of this packed value. Packed
signatures therefore include press/release state and are not four-character
ASCII strings.

## 3. Keyboard acknowledgement and joystick polling

All paths through `PollKeyboardAndJoysticks` reach the same tail, even when
there was no new keyboard event.

That tail:

1. writes `$40` to `CIAA_CRA`;
2. calls `ReadJoystickPorts`;
3. runs twelve unsigned word multiplies as a fixed delay;
4. clears the complete `CIAA_CRA` byte;
5. clears the selected custom-chip interrupt requests.

The previous CIAA control-register value is not saved or restored.

The two controller ports are sampled in order:

- `JOY0DAT` plus CIAA port bit 6 becomes the code for player slot 1;
- `JOY1DAT` plus CIAA port bit 7 becomes the code for player slot 0.

Each result is a five-bit value from 0 to 31. Four bits describe direction
terms and bit 4 is fire. The 32-entry fighter move maps use this value later.
The two ports are not sampled atomically.

## 4. The global keyboard-command service

`ServiceKeyboardCommands` runs from VBlank. It handles options and session
control, not ordinary fighter moves.

Its main order is:

```text
bonus-mode parity gate
    -> pack recent key history
    -> unfreeze or check freeze signature
    -> repeat-delay gate
    -> speed keys
    -> presentation and scenery options
    -> auxiliary messages
    -> music/effect toggles
    -> game-start requests
```

In bonus modes 5 and 7, the service runs only when the low master-tick bit is
one. Other modes skip that gate.

After a command is consumed, `KeyboardCommandDelayCalls` counts three eligible
service calls. Normal decoding resumes on the fourth call. Consuming a command
clears the delay and the newest history byte, not the whole five-byte history.

### Freeze is not pause

The packed signature `$A19392AC` sets `MainExecutionFrozen`. VBlank later
parks foreground execution by replacing its saved return PC. Interrupt
services continue.

When already frozen, any nonzero newest history byte clears the freeze and is
consumed. This mechanism is separate from game mode 6, the animated pause
screen.

### Speed keys

F6..F10 select speed indices 0..4. Modes 5, 7 and 8 skip this scan. The
separate pacing table has another entry, but the five-key loop cannot select
it.

### Presentation and scenery options

The command chain can:

- cycle one scene-accent color selector;
- call the music service three extra times for one packed signature;
- toggle CIAA port bit 1 for another signature;
- request visitor, fish, bird or periscope scenery;
- enter warm startup from the title signature;
- toggle a late-raster gray value;
- change the music volume scale;
- select German or English text;
- toggle alternate shield artwork in mode 5;
- toggle pose sounds in pause mode 6;
- change the message-speaker pose bias.

A scenery command sets a request word. It does not draw the event immediately.
The scenery scheduler later applies its own mode and active-event rules.

The extra-music signature calls `ServiceMusicTick` three times and then keeps
scanning. It does not set a permanent music-speed option. An active music call
can change register `A1`; later single-key tests in this same service therefore
retain the original code's register dependency.

## 5. Auxiliary messages

Auxiliary messages are accepted only when no auxiliary message is already
active and the game is in mode 1 or 3.

Help chooses an ID from participant state. Otherwise the code scans twenty
packed key signatures and assigns message IDs 4..23. The stored `$FFFFFFFF`
after the table is not part of the counted scan.

After a match:

1. store the message ID;
2. add its reset weight to `KeyboardResetWarningCount`;
3. if the signed count is greater than one, enter warm startup;
4. otherwise set a 250-tick hold, select speed 2 and consume the command.

Only message IDs 5 and 6 have reset weight one. The remaining stored weights
are zero.

## 6. Music, effects and game start

F3 toggles music playback. If music is active, the handler stops audio and
music. If music is inactive, it sets the music-enable byte and calls the
normal enable routine.

F4 toggles sampled sound effects independently of the music-enable byte.

After the unsigned low byte of `MasterVBlankTick` reaches 25:

- F2 requests two human players;
- F1 requests one human player;
- with no current humans, fire in player slot 0 requests one human;
- with no current humans, fire in player slot 1 requests two humans.

The handler stores the human flags and sets `GameRestartRequested`. It does
not restart the foreground immediately. VBlank later builds an exception
frame that resumes at `RestartGame`.

## 7. Pause toggle and pause display

`CheckPauseRequest` is separate from the global command chain.

A request is accepted when:

- the pause cooldown is zero; and
- the newest translated key is Space (`$39`), or the game is already in mode 6
  and either joystick fire bit is set.

The routine returns acceptance in the Z flag:

```text
Z = 1  accepted
Z = 0  rejected
```

An accepted request clears only the newest history byte and loads a
25-service-call cooldown.

The pause display does not preserve a complete frozen fight state. It:

1. saves the three fighter X positions and facings;
2. installs three fixed pause positions;
3. drives the normal animation system with a thirteen-move script;
4. draws repeated fighter copies;
5. optionally services pose sounds;
6. checks for another pause request after each published frame.

On exit, it restores X and facing, clears requests and forces move zero. It
does not restore the old animation cursors or every fighter-state byte.

## 8. Reading limits

The source establishes exact table values and instruction order. It does not
turn every packed signature into a documented player-facing feature name.
The residual block at `$66E4` follows an unconditional jump and has no known
incoming edge; it remains in the listing without being described as part of
the normal command path.

For exact signature bytes and physical key positions, see
[keyboard commands](keyboard-commands.md). For low-level input details, see
[input sampling](input-sampling.md) and [native input paths](native-input-paths.md).
