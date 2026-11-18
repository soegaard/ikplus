#!/usr/bin/env python3
"""Check the packaged high-score data against the R66 contracts and captures."""

from common.paths import GAME_ROOT, TOOL_ROOT
import hashlib
import json
import subprocess
import sys

ROOT = GAME_ROOT
DOCS = ROOT.parent / "amiga/ikplus-amiga-source-r66/docs"


def main():
    subprocess.run([sys.executable, str(TOOL_ROOT / "run.py"), "extract-retail-highscores", "--check"],
                   check=True)
    assets = ROOT / "assets/highscore"
    blob = (assets / "data.bin").read_bytes()
    manifest = json.loads((assets / "manifest.json").read_bytes())
    parts = {}
    for row in manifest["sections"]:
        start = row["offset"]
        data = blob[start:start + row["length"]]
        assert hashlib.sha256(data).hexdigest() == row["sha256"]
        parts[row["name"]] = data

    contract = json.loads((DOCS / "highscore-contracts.json").read_bytes())
    for label, key in (("DefaultHighScoreInitialsText", "seed"),
                       ("InitialsRowCellOffsets", "initials-cells")):
        table = next(table for table in contract["tables"] if table["label"] == label)
        assert parts[key] == bytes(table["bytes"])
    assert parts["headings"] == b"POS@@NAME@@@BELT@@@@@SCORE@@"
    assert len(parts["border"]) == 8 * 16 * 3
    assert set(parts["border"]) == {0, 4, 5, 8, 9, 15}
    assert len({parts["border"][i:i + 48] for i in range(0, 384, 48)}) == 8

    runtime = json.loads((DOCS / "highscore-runtime.json").read_bytes())
    before = runtime["runs"]["score-qualify"]["final_snapshot"]
    after = runtime["runs"]["score-initials"]["final_snapshot"]
    assert before["total_scores"][0]["points"] == 8900
    assert before["score_table"][12]["initials"] == "..."
    assert after["score_table"][12]["initials"] == "AEX"
    assert after["score_table"][12]["raw_fields"] == [0, 0x89, 1, 0x11, 0x15, 0x28]
    print("Verified packaged Top 50 tables and recorded 8,900-point AEX fixture")


if __name__ == "__main__":
    main()
