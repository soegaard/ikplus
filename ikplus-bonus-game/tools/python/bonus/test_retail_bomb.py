#!/usr/bin/env python3
"""Check the packaged bomb bank against independent R66 source fixtures."""

from common.paths import GAME_ROOT, TOOL_ROOT
import json
import subprocess
import sys

ROOT = GAME_ROOT
DOCS = ROOT.parent / "amiga/ikplus-amiga-source-r66/docs"
MANIFEST = json.loads((ROOT / "assets/bomb/manifest.json").read_text())
DATA = (ROOT / "assets/bomb/data.bin").read_bytes()
CONTRACT = json.loads((DOCS / "bomb-runtime-contracts.json").read_text())

def main():
    subprocess.run([sys.executable, str(TOOL_ROOT / "run.py"), "extract-retail-bomb", "--check"], check=True)

    segments = {s["name"]: DATA[s["offset"]:s["offset"] + s["length"]]
                for s in MANIFEST["segments"]}
    assert len(DATA) == sum(s["length"] for s in MANIFEST["segments"])
    assert segments["BombSpawnIntervalsByRound"] == bytes.fromhex("96785a3232323219")
    assert segments["BombInitialSpawnColumns"][:6] == bytes((8, 7, 6, 12, 13, 14))
    assert segments["BombFragmentXOffsets"] == bytes((0, 0, 4, 4))
    assert segments["BombFragmentYOffsets"] == bytes((254, 2, 254, 2))
    assert len([s for s in segments if s.startswith("fuse-")]) == 39
    assert len([s for s in segments if s.startswith("fragment-")]) == 32
    assert all(len(segments[f"fragment-{kind}-{phase}"]) == 144
               for kind in range(4) for phase in range(8))
    assert segments["fuse-35"] == segments["fuse-36"] == segments["fuse-38"]
    assert len(segments["body"]) == 160
    assert len(segments["kick-strip"]) == 16
    assert sum(segments["kick-strip"]) < 16  # The strip has real holes.
    for name, row in CONTRACT["tables"].items():
        if name in segments:
            assert segments[name].hex() == row["bytes_hex"], name
    print("R66 bomb bank: 39 fuse entries, 32 fragments, source tables and sparse kick strip verified")


if __name__ == "__main__":
    main()
