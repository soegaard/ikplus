# ikplus - International Karate +

The game International Karate + also known as IK+ is a classic fighting game.
It was written by Archer Maclean and published in 1987/88.
The game featured three fighters on the screen at a time.
It was possible to have one or two player controlled karatekas (fighters).
The other karatekas were computer controlled.

This is a recreation of the Amiga version using Racket.
In this version it is possible to have 3 player controlled fighters.

It was done to test the Racket bindings for the graphics library Skia.
The music and sound effects are handled by `racket-audio`.

Hint: There is an xmas easter egg.

https://en.wikipedia.org/wiki/International_Karate_%2B

## Launch

Use the desktop edition of Racket CS 8.18 or later. Install Skia 0.80 with
the `raco` from the same Racket installation.

```sh
raco pkg install --auto skia
```

For an existing `skia` installation, run `raco pkg update --auto skia`.
The package installs both `skia-core-lib` and the GUI and bitmap adapters in
`skia-lib`.

From the IK+ repository root on macOS or Linux, run:

```sh
./run.sh --fullscreen
```

From PowerShell on Windows, run:

```powershell
.\run.cmd --fullscreen
```

`racket -y run.rkt --fullscreen` works from the root on all three platforms.
Omit `--fullscreen` for a window. Use `--help` for game options. Rendering
defaults to Metal on macOS and raster on Linux and Windows.

The Skia package selects native libraries on macOS, glibc Linux, and Windows
on x86-64 and ARM64. On desktop Linux, install fontconfig and a system font.
[Skia setup guide](https://github.com/soegaard/skia-for-racket#readme)

For sound, use a [racket-audio checkout with the direct PCM API](https://git.dijkewijk.nl/soegaard/racket-audio)
(`ao-open-pcm`, `ao-write-pcm!`, and related operations). You can register that
checkout with the same Racket using `raco pkg install --auto --link /path/to/racket-audio`.
Install libao and libsoxr on macOS or Linux. On Windows, follow the DLL setup
in the [racket-audio README](https://git.dijkewijk.nl/soegaard/racket-audio).
Controllers use SDL3. Add `--mute --controller off` to play with the keyboard
and no audio setup.

The scripts accept `IKPLUS_RACKET` as the executable path. On macOS and Linux,
`run.sh` also finds a sibling development Racket. The launcher can find
`skia-for-racket` and `racket-audio` checkouts beside this repo if the collections
are absent from Racket. Set `IKPLUS_SKIA` or `IKPLUS_AUDIO` to select a checkout
explicitly. `IKPLUS_SKIA` accepts the Skia repository or either of its
`skia-core-lib/` and `skia-lib/` directories. For a Skia source checkout, follow
Skia's native library setup for that checkout.
Relative score and trace paths resolve from your working directory.

See the [game guide](game/README.md), [controls](game/docs/controllers.md), and
[Amiga source and research](amiga/ikplus-amiga-source-r66/README.md).
