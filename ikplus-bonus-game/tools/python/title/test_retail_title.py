#!/usr/bin/env python3
"""Check repeatable title extraction and detect corrupted packaged bytes."""

from common.paths import GAME_ROOT, TOOL_ROOT
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = GAME_ROOT
EXTRACTOR = [str(TOOL_ROOT / "run.py"), "extract-retail-title"]
PACKAGED = ROOT / "assets" / "title"


def main():
    subprocess.run([sys.executable, *EXTRACTOR, "--check"], check=True)
    with tempfile.TemporaryDirectory(prefix="ikplus-title-extraction-") as directory:
        subprocess.run([sys.executable, *EXTRACTOR, "--output", directory], check=True)
        for name in ("manifest.json", "data.bin"):
            assert (Path(directory) / name).read_bytes() == (PACKAGED / name).read_bytes()
        data = Path(directory) / "data.bin"
        original = data.read_bytes()
        data.write_bytes(bytes([original[0] ^ 1]) + original[1:])
        failure = subprocess.run(
            [sys.executable, *EXTRACTOR, "--check", "--output", directory],
            capture_output=True, text=True, check=False,
        )
        assert failure.returncode and "data.bin does not match extraction" in failure.stderr
    print("PASS: deterministic R66 title extraction and corruption detection")


if __name__ == "__main__":
    main()
