#!/usr/bin/env python3
"""Deterministic extraction checks against the retained R66 catalog."""

import importlib.util
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
spec = importlib.util.spec_from_file_location("retail_music", ROOT / "extract-retail-music.py")
music = importlib.util.module_from_spec(spec)
spec.loader.exec_module(music)


def main():
    source = music.R66 / "source" / "ikplus.asm"
    catalog = json.loads((music.R66 / "docs" / "music-data.json").read_text())
    labels = music.source_symbols(source)
    assert labels["MusicBootstrapEvent"] == 0xD6D4
    assert labels["MusicChannel0PatternList"] == 0xDA92
    blob, segments = music.segments(music.RetailData(source, labels).read, catalog)
    assert len(segments) == 15 and len(blob) == 44366
    assert sum(row["length"] for row in segments) == len(blob)
    assert all(a["address"] + a["length"] <= b["address"]
               for a, b in zip(segments, segments[1:]))
    assert sum(row["pattern_pointer_count"] for row in catalog["pattern_lists"]) == 1048
    assert len(catalog["instrument_descriptors"]) == 15
    assert len(catalog["envelopes"]) == 18
    assert len(catalog["sample_addresses"]) == 11

    wrong = dict(catalog)
    wrong["sample_addresses"] = [dict(row) for row in catalog["sample_addresses"]]
    wrong["sample_addresses"][1]["largest_requested_range_sha256"] = "0" * 64
    try:
        music.segments(music.RetailData(source, labels).read, wrong)
    except ValueError:
        pass
    else:
        raise AssertionError("a wrong sample hash was accepted")

    effects = json.loads((ROOT / "assets/sounds/pcm/manifest.json").read_text())
    assert len(effects["effects"]) == 6
    for row in effects["effects"]:
        pcm = (ROOT / "assets/sounds/pcm" / row["file"]).read_bytes()
        assert music.sha(pcm) == row["programmed_sha256"]

    subprocess.run([sys.executable, str(ROOT / "extract-retail-music.py"), "--check"], check=True)
    print("Music extraction and six original effects verified")


if __name__ == "__main__":
    main()
