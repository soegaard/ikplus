# Controller setup

IK+ supports one to three local players. The USB 8BitDo NES30 was
checked on Apple Silicon with macOS 26.5, SDL 3.4.18 and Racket CS 9.3.0.8.

Install the native SDL3 library (3.2 or newer) for the same architecture as
Racket. On macOS with Homebrew, use [the sdl3 formula](https://formulae.brew.sh/formula/sdl3):

~~~sh
brew install sdl3
./run.sh --fullscreen
~~~

Run `./run.sh` from the repository root. See the [launcher setup](../../README.md#launch)
for Linux and Windows.

The game binds SDL3 directly. It does not need a separate Racket SDL package.
It looks for Homebrew's SDL3 on macOS, the system SDL3 shared library on Linux,
and SDL3.dll on Windows. Set IKPLUS_SDL3_LIBRARY to the full native library path
for another installation. Windows and Linux controller play have yet to be
tested on those systems.

| NES30 control | Action |
| --- | --- |
| D-pad | Eight directions. Moves the shield in the ball bonus. Left/Right chooses an initial and Up/Down scrolls the Top 50. |
| A or B | Start from the title, computer demo, or automatic Top 50. In human fights or bombs, hold with a direction for a Fire move. Fresh Fire resumes an animated fight pause after its cooldown. In initials entry, release both buttons before accepting another letter. |
| Start | Start a game during the idle loop. Request or leave the animated pause in an active fight; fully freeze or resume other scenes. |
| Select | Open the Top 50 from the title. Return to the title from the computer demo, Top 50 browser, or a paused human game. |

For example, press **D-pad toward the opponent + A** for a stomach kick.
In bomb practice, press **Down alone** to footsweep a bomb; release Down
before the next kick. Use **B** or **O on the keyboard** to enter ball or bomb
practice directly. **Escape** returns to the title and quits from the title.

In solo play, unplugging the controller immediately freezes IK+ and clears its input.
You can resume with **P** on the keyboard. After reconnecting, release the
controls and press **Start** to resume. If it froze during an animated fight
pause, that first press resumes the animation; a later press exits it.
Switching away from the game freezes an active controller session. Switch
back and press Start again. The idle
demo and automatic Top 50 continue when an unused controller disconnects or
the window loses focus. Buttons held across a restart or scene change must
be released before they act again.

## Checking a controller

Run these commands from the game root with the same Racket used to launch the game. It needs
neither the Skia nor the racket-audio collection.

~~~sh
../../racket/racket/bin/racket tools/racket/controller-test.rkt --list
../../racket/racket/bin/racket tools/racket/controller-test.rkt --record /tmp/nes30-controls.json
~~~

The diagnostic lists raw joysticks, even ones without SDL mappings. In the
window, press the D-pad directions, A, B, Start and Select, releasing each
control between presses. Try a diagonal with Fire, and unplug/reconnect
while a button is held. Use **Save and close** to save the changes in state.
The recording has a fixed event limit and will not overwrite a file.

For the measured wired NES30, SDL reports vendor/product 2dc8:ab12, USB
device revision 0001 and GUID 03001eb0c82d000012ab000001000000. The D-pad
uses two digital axes (0 for horizontal and 1 for vertical); A, B, Start
and Select report buttons 0, 1, 11 and 10. The bundled macOS mapping
converts those to SDL's standardized controls. The captured states are in
[the NES30 test fixture](../input/tests/fixtures/nes30-usb.json).

On the tested Mac, SDL's Apple Game Controller backend left Down+Right
held after release and did not expose Select. IK+ defaults to SDL's IOKit
driver on macOS, which reads the wired reports correctly. If another
controller needs Apple's driver, try launching with SDL_JOYSTICK_MFI=1.
The wired NES30 mapping applies only to the measured SDL GUID.

If Select opens Apple Games, macOS may be treating it as a Home button.
Look under **System Settings → Game Controllers** for the controller's
Home-button action or **Home Button Overrides**. Escape works if the OS
still takes the press. See [Apple's controller settings guide](https://support.apple.com/111099).

## Launch options

- **--players 1|2|3** sets the initial player count. The title selector also
  accepts Left/Right or the D-pad. Enter, A/B, or Start confirms the count.
- **--controller auto** (default) enables mapped pads. In solo play the first
  eligible pad and the keyboard both control white. A pad that starts the
  solo campaign during the idle loop takes that assignment.
- **--controller off** bypasses SDL. Automated scenery exports also bypass it.
- **--controller-guid GUID** limits which controllers can join. Identical
  pads may share a GUID. Each joined controller has its own live connection.
- **--controller-mappings PATH** loads a local SDL gamepad database file
  after the bundled mapping. Use the SDL format with the device GUID and
  a platform field (for example, platform:macOS,). A joystick appearing
  as “raw only” needs a mapping before it can drive the game.

## Joining and reconnecting

Two players can use two pads or a keyboard and one pad. Three players can
use three pads or a keyboard and two pads.

The source that starts multiplayer from the title, demo, or automatic Top 50 takes
white. Each additional pad joins the next open slot with **A/B** or **Start**.
**Enter** or **Space** joins with the keyboard if it is free. A click or
keyboard confirmation on the title assigns the keyboard to white. If you
want every player on a pad, confirm from a pad or use `--fight --players 2`
or `--fight --players 3` to open setup with all seats empty.

Once the seats are filled, press **Start** on a joined pad or **Enter** on
the joined keyboard to begin. **Select** on a joined pad or clicking
**Clear** releases its seat. **Escape** returns to the title selector.

If a pad disconnects during multiplayer, play pauses. If several players
are missing, select the affected seat with **Up/Down** or click its row.
Release the replacement pad's controls, then press **Start** on it to
claim that seat. You can also press **Enter** to take the seat with a free
keyboard. Once everyone is assigned, press **Start** or **P** to resume.

**F1** shows player assignments, controller state, and poll time in
Diagnostics. **--gui-events PATH** records discovery, controller actions,
and the three Amiga input codes per model tick. Press **R** to start a
five-second recording. Sample age measures the time from the game's
observation to the model tick.

## Tests

Run the input suite with the matching development Racket:

~~~sh
../../racket/racket/bin/raco test input/tests campaign/tests/replay-tests.rkt
IKPLUS_TEST_SDL3=1 ../../racket/racket/bin/raco test input/tests/native-tests.rkt
~~~

The first command needs no SDL library. The second uses three SDL virtual
joysticks to verify the NES30 mapping, independent inputs, and reconnection.
