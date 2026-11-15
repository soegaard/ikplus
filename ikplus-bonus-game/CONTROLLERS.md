# Controller setup

IK+ accepts one controller for the white player. The USB 8BitDo NES30 was
checked on Apple Silicon with macOS 26.5, SDL 3.4.18 and Racket CS 9.3.0.8.

Install the native SDL3 library (3.2 or newer) for the same architecture as
Racket. On macOS with Homebrew, use [the sdl3 formula](https://formulae.brew.sh/formula/sdl3):

~~~sh
brew install sdl3
./run-macos.sh --renderer gpu --backend metal
~~~

The game binds SDL3 directly. It does not need a separate Racket SDL package.
It looks for Homebrew's SDL3 on macOS, the system SDL3 shared library on Linux,
and SDL3.dll on Windows. Set IKPLUS_SDL3_LIBRARY to the full native library path
for another installation. Windows and Linux controller play have yet to be
tested on those systems.

| NES30 control | Action |
| --- | --- |
| D-pad | Eight directions. In the ball bonus it moves the shield. |
| A or B | Start from the title. In fights or bombs, hold with a direction for a Fire move. A or B alone does not attack. |
| Start | Start from the title; pause or resume a fight or either bonus. |
| Select | Return to the title from a paused game. |

For example, press **D-pad toward the opponent + A** for a stomach kick.
In bomb practice, press **Down alone** to footsweep a bomb; release Down
before the next kick. Use **B** or **O on the keyboard** to enter ball or bomb
practice directly. **Escape** returns to the title and quits from the title.

If the controller is unplugged during play, IK+ pauses and clears its input.
You can resume with **P** on the keyboard. After reconnecting, release the
controls and press **Start** to resume. Switching away from the game pauses
an active controller session; switch back and press Start again. Buttons
held across a restart or scene change must be released before they act again.

## Checking a controller

Run the diagnostic with the same Racket used to launch the game. It needs
neither the Skia nor the racket-audio collection.

~~~sh
../../racket/racket/bin/racket tools/controller-test.rkt --list
../../racket/racket/bin/racket tools/controller-test.rkt --record /tmp/nes30-controls.json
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
[the NES30 test fixture](input/tests/fixtures/nes30-usb.json).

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

- **--controller auto** (default) selects the first usable mapped pad.
  Keyboard controls stay available if SDL or a controller is missing.
- **--controller off** bypasses SDL. Automated scenery exports also bypass it.
- **--controller-guid GUID** selects a specific SDL mapping identity. It
  identifies a device type; identical pads can share a GUID. Connecting a
  second pad does not take over the active controller.
- **--controller-mappings PATH** loads a local SDL gamepad database file
  after the bundled mapping. Use the SDL format with the device GUID and
  a platform field (for example, platform:macOS,). A joystick appearing
  as “raw only” needs a mapping before it can drive the game.

**F1** shows controller state, available actions, and the latest poll time
in Diagnostics. **--gui-events PATH** adds controller polling, discovery
and action rows to the existing trace. Press **R** to start a five-second
recording. The input code is the Amiga control byte passed to the model;
input_age_ms measures the time from the application's observation to that
tick. It does not measure USB or input-to-screen latency.

## Tests

Run the input suite with the matching development Racket:

~~~sh
../../racket/racket/bin/raco test input/tests campaign/tests/replay-tests.rkt
IKPLUS_TEST_SDL3=1 ../../racket/racket/bin/raco test input/tests/native-tests.rkt
~~~

The first command needs no SDL library. The second uses an SDL virtual
joystick to replay the physical NES30 observations through the actual
mapping, check a simultaneous direction and Fire, and exercise disconnect
and reconnection.
