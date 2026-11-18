#!/usr/bin/env python3
"""Check the packaged fight data against the R66 extraction and source domains."""

from common.paths import GAME_ROOT, TOOL_ROOT
import json
import subprocess
import sys
from collections import Counter

ROOT = GAME_ROOT
ASSETS = ROOT / "assets/fight"
DOCS = ROOT.parent / "amiga/ikplus-amiga-source-r66/docs"


def main():
    subprocess.run([sys.executable, str(TOOL_ROOT / "run.py"), "extract-retail-fight", "--check"], check=True)
    subprocess.run([sys.executable, str(TOOL_ROOT / "run.py"), "extract-retail-bonus-sounds", "--fight-bank", "--check"],
                   check=True)
    blob = (ASSETS / "data.bin").read_bytes()
    manifest = json.loads((ASSETS / "manifest.json").read_text())
    segments = {r["name"]: (r["address"], blob[r["offset"]:r["offset"] + r["length"]])
                for r in manifest["segments"]}

    def byte(name, address):
        origin, data = segments[name]
        assert origin <= address < origin + len(data)
        return data[address - origin]

    # Close the complete raw AI selector model from the R66 analysis. Its
    # abstract move universe is wider than routes reached in ordinary fights.
    ai = json.loads((DOCS / "ai-table-contracts.json").read_text())
    moves = ai["raw_interval_closure_overapproximation"]["fixed_point_move_ids"]
    aliased = [m for m in moves if m > 0x28]
    assert len(aliased) == 26
    for move in moves:
        first = byte("moves", 0x9E0A + move)
        stop = byte("moves", 0x9E0B + move)
        for cursor in range(first, stop):
            pose = byte("moves", 0x9E34 + cursor)
            byte("moves", 0x9F28 + cursor)
            byte("moves", 0xA01C + cursor)
            byte("span", 0x98A2 + pose)
            byte("contact", 0x7544 + pose)
            assert pose < 80, (move, cursor, pose)
    assert Counter(p["state"] for p in manifest["poses"]) == {
        "drawn": 85, "empty_list": 3, "zero_pointer": 8
    }
    assert all(len(segments[k][1]) == n for k, n in
               (("bodies", 96 * 80 * 96), ("shadows", 96 * 80),
                ("palette", 3200 * 2), ("floor", 320 * 8), ("pose-sound", 17 * 8)))
    print("Verified fighter slots, effect bank, palettes, and AI alias read windows")


if __name__ == "__main__":
    main()
