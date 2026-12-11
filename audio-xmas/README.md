# Xmas Lemmings ’91 · Rudolph

This folder documents the music extracted from the Amiga playable demo. The floppy’s
`rudi` file holds the ByteKiller-packed score. The instrument table in `leveldata` binds
score slots 1, 2, 3, 13 and 14 to `bass3`, `New5`, `New8`, `Drum` and `Asnare` respectively.
The saved register trace and five original IFF 8SVX samples are in `data/`.

The PAL player restarts all three active score voices every 3,462 CIA timer
interrupts. The first two passes have the same 579 DMA sample starts, including
their timing, instrument addresses, lengths, pitch periods and volumes. The
trace spans a live restart of the original sequencer. One full loop lasts
49.394 seconds and two consecutive passes last about 1:38.788.

The linked YouTube upload is a gameplay longplay. The loop measurements above
come from the ADF’s SoundPlayer code. [Xmas Lemmings ’91 Longplay](https://www.youtube.com/watch?v=4AZ1mzO0lVI)

## Rebuild the game's MOD

The demo uses a SoundPlayer score. [Rudolph](../ikplus-bonus-game/assets/rudolph.mod)
is a conversion to a four-channel ProTracker module. It retains the five
original instruments and 579 note attacks. The converter uses one tracker
row per CIA interrupt. At 175 BPM the loop lasts about 49.46 seconds.

```sh
python3 tools/build_rudolph_mod.py --output ../ikplus-bonus-game/assets/rudolph.mod
```

The [Racket player](../ikplus-bonus-game/audio/mod-player.rkt) uses the
stored periods directly, including the low notes outside the classic
ProTracker note table.

## Render the saved trace

Run the examples from `audio-xmas/`. The renderer uses Python’s standard library.
It reads the register writes from the demo’s SoundPlayer V4.05 and mixes the
original samples with PAL Paula timing and stereo routing. It applies a common
gain to both channels.

```sh
python3 render_music.py --loops 2 --output /tmp/rudi-two-loops.wav
```

## Rebuild from the disk image

The optional capture tool reads the ADF, uses its own Imploder routine to unpack
the executable in a 68000 memory image, and runs its original SoundPlayer. It
builds against the Musashi 3.1 core from MAME 0.37b5. Pass the path of the local
`src/cpu/m68000` directory and choose fresh locations for the build and data.

```sh
python3 tools/m68k/build_core.py --source /path/to/MAME/src/cpu/m68000 \
  --build-dir /tmp/rudi-m68k-build
python3 tools/capture_rudi.py /path/to/xmas-lemmings-1991.adf \
  --core /tmp/rudi-m68k-build/libm68k.dylib --output-dir /tmp/rudi-data
```

The capture writes the trace, samples, packed and expanded score, and expanded
level data to the chosen directory. It records the SHA-256 of the source disk
and each sample. The source ADF for the saved trace has SHA-256
`5f089a296e3b555663f8d8734af4f22a1360bde79f2b96c6d7849d69fcd58b9f`.
