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

## Installation

1. Download and unpack IK+, or clone this repository. Open a terminal in the
   folder containing `run.rkt`.
2. Install desktop Racket CS 8.18 or later. Make `racket` and `raco` from that
   installation available on your `PATH`. [Racket downloads](https://download.racket-lang.org/)

   On desktop Linux, install fontconfig and a system font. Skia provides native
   packages for macOS, glibc Linux, and Windows on x86-64 and ARM64.
   [Skia setup guide](https://github.com/soegaard/skia-for-racket#readme)
3. Install Skia 0.80 and its native libraries.

   ```sh
   raco pkg install --auto skia
   ```

   If Skia is already installed, run `raco pkg update --auto skia`.
4. For sound, install the audio libraries for your platform. [Sound setup](#sound)
5. Start IK+ from the repository root. [Launch commands](#launch)

## Sound

Sound is enabled by default. From the repository root, run the audio installer
on Apple Silicon macOS, x86-64 or ARM64 Linux with glibc 2.35 or later, or Windows
with x64 Racket. It installs the matching bundle in Racket's user package scope.
[Native package source](https://git.dijkewijk.nl/hans/racket-audio-native-libs)

```sh
racket install-audio.rkt
```

- On Intel Macs, install the audio libraries with `brew install libao libsoxr`.
- On Linux, the bundled libao driver uses ALSA and needs `libasound.so.2`, supplied
  by `libasound2` or `libasound2t64` on Debian and Ubuntu. You can also use
  your distribution's libao and libsoxr packages, for example
  `sudo apt install libao4 libsoxr0` on Debian or Ubuntu.

## Launch

Run the game from the repository root.

```sh
racket -y run.rkt
```

Add `--fullscreen` for fullscreen or `--help` to see the launch options.
Use `./run.sh` on macOS or Linux, or `.\run.cmd` in Windows PowerShell, with
the same options. The default renderer is Metal on macOS and raster on Linux
and Windows.

For keyboard play with sound off, use `racket -y run.rkt --mute --controller off`.
Gamepads use SDL3. [Controller setup](game/docs/controllers.md)

## Development checkouts

The launch scripts accept `IKPLUS_RACKET` as the executable path. On macOS and
Linux, `run.sh` also finds a sibling development Racket. The launcher can find
a `skia-for-racket` checkout beside this repo when required Skia modules are
missing. `IKPLUS_SKIA` explicitly selects the repository or its
`skia-core-lib/` or `skia-lib/` directory. Follow the Skia native library setup
for source checkouts. Relative score and trace paths resolve from your working
directory.

See the [game guide](game/README.md) and
[Amiga source and research](amiga/ikplus-amiga-source-r66/README.md).
