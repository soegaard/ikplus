# ikplus - International Karate +

The game International Karate + also known as IK+ is a classic fighting game.
It was written by Archer Maclean and published in 1987/88.
The game featured three fighters on the screen at a time.
It was possible to have one or two player controlled karatekas (fighters).
The other karatekas were computer controlled.

This is a recreation of the Amiga version using Racket.
In this version it is possible to have 3 player controlled fighters.

It was done to test the Racket bindings for the graphics library Skia.
The music and sound effects use libao and libsoxr from the racket-audio native packages.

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

The scripts accept `IKPLUS_RACKET` as the executable path. On macOS and Linux,
`run.sh` also finds a sibling development Racket. The launcher can find a
`skia-for-racket` checkout beside this repo if required Skia modules are absent.
`IKPLUS_SKIA` explicitly selects the repository or either of its
`skia-core-lib/` and `skia-lib/` directories. For a Skia source checkout, follow
Skia's native library setup for that checkout.
Relative score and trace paths resolve from your working directory.

## Sound

Sound starts on. From the repository root, install the audio libraries using
the same Racket you use to launch IK+.

```sh
racket install-audio.rkt
```

The installer selects a published native bundle for Apple Silicon macOS,
glibc Linux (x86-64 or ARM64), or x64 Windows. It installs the package in
Racket's user package scope. The Linux bundles target glibc 2.35 or newer and
use the desktop's ALSA output. A minimal Linux installation also needs the ALSA
runtime library, `libasound.so.2` (`libasound2` or `libasound2t64` on Debian
and Ubuntu). [Native package source](https://git.dijkewijk.nl/hans/racket-audio-native-libs)

On Intel macOS, use `brew install libao libsoxr`. On Linux, you can also use
your distribution's libao and libsoxr packages (for example
`sudo apt install libao4 libsoxr0` on Debian or Ubuntu). The app will use them
through the system library search path.

Use `--mute` for silent play. Controllers use SDL3 and can be disabled with
`--controller off`.

See the [game guide](game/README.md), [controls](game/docs/controllers.md), and
[Amiga source and research](amiga/ikplus-amiga-source-r66/README.md).
