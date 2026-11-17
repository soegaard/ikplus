# Xmas Lemmings ’91 · Rudolph

The register trace and five IFF 8SVX samples come from the Amiga
playable demo of Xmas Lemmings ’91. The converter verifies the sample
files against their SHA-256 hashes in the trace.

## Rebuild the game's MOD

The demo uses a SoundPlayer score. [Rudolph](../ikplus-bonus-game/audi-xmas/rudolph.mod)
is a conversion to a four-channel ProTracker module. It retains the five
original instruments and 579 note attacks. The converter uses one tracker
row per CIA interrupt. At 175 BPM the loop lasts about 49.46 seconds.

```sh
python3 tools/build_rudolph_mod.py --output ../ikplus-bonus-game/audi-xmas/rudolph.mod
```

The [Racket player](../ikplus-bonus-game/audio/mod-player.rkt) uses the
stored periods directly, including the low notes outside the classic
ProTracker note table.
