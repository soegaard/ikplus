#!/usr/bin/env python3
"""Check the lean source edition without loading emulator evidence.

Normal mode requires vasm and amiga-includes and assembles the complete image.
--static-only checks editorial invariants and source models but explicitly does
not verify newly assembled bytes. Neither mode runs historical replay tests.
"""

from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile

from source_edition import ROOT, check_source_state


TEST_SUITES = (
    ("test-special-contact-model.py", 52),
    ("test-producer-domains.py", 62),
    ("test-source-edition.py", 48),
    ("test-equate-layout.py", 35),
    ("test-generated-description-prefixes.py", 15),
    ("test-comment-layout.py", 24),
    ("test-fighter-editorial.py", 14),
    ("test-ai-editorial.py", 19),
    ("test-round-highscore-editorial.py", 25),
    ("test-music-audio-editorial.py", 31),
    ("test-title-scenery-bonus-editorial.py", 32),
    ("test-startup-interrupts-editorial.py", 20),
    ("test-graphics-text-editorial.py", 28),
    ("test-keyboard-pause-editorial.py", 29),
    ("test-game-flow-editorial.py", 38),
    ("test-messages-localization-editorial.py", 40),
    ("test-contact-scoring-editorial.py", 34),
    ("test-random-state-editorial.py", 30),
    ("test-residual-reachability-editorial.py", 31),
    ("test-fight-presentation-editorial.py", 32),
    ("test-runtime-state-editorial.py", 35),
    ("test-fighter-rendering-editorial.py", 38),
    ("test-copper-display-editorial.py", 36),
    ("test-title-presentation-editorial.py", 37),
    ("test-ball-shield-bonus-editorial.py", 42),
    ("test-bomb-bonus-editorial.py", 43),
    ("test-water-scenery-editorial.py", 39),
    ("test-cold-startup-editorial.py", 35),
    ("test-shared-utilities-editorial.py", 46),
    ("test-static-tables-editorial.py", 48),
    ("test-naming-uncertainty-editorial.py", 42),
    ("test-whole-listing-copyedit.py", 48),
    ("test-navigation-reference.py", 50),
    ("test-final-release-validation.py", 48),
    ("test-human-audio-editorial.py", 42),
)


def parser():
    result = argparse.ArgumentParser(description=__doc__)
    result.add_argument("--assembler", type=Path, help="vasmm68k_mot executable")
    result.add_argument("--include-dir", type=Path, help="amiga-includes/Include")
    result.add_argument("--static-only", action="store_true",
                        help="explicitly omit assembly; not a full source build verification")
    result.add_argument("--original", type=Path,
                        help="optional independently supplied original for direct byte comparison")
    result.add_argument("--report", type=Path,
                        help="write a new JSON completion report; never overwrite a result")
    return result


def validated_args(argv=None):
    command = parser()
    args = command.parse_args(argv)
    if args.static_only:
        if args.assembler or args.include_dir or args.original:
            command.error("--static-only cannot be combined with assembly inputs")
    else:
        if args.assembler is None or args.include_dir is None:
            command.error("supply --assembler and --include-dir, or explicitly use --static-only")
        if not args.assembler.is_file():
            command.error("--assembler must name an executable file")
        if not (args.include_dir / "hardware/custom.i").is_file():
            command.error("--include-dir must contain hardware/custom.i")
    if args.report is not None and args.report.exists():
        command.error("refusing to overwrite an existing completion report")
    return args


def run_suite(name, expected):
    command = [sys.executable, "-B", str(ROOT / "tests" / name)]
    completed = subprocess.run(command, cwd=ROOT, text=True, stdout=subprocess.PIPE,
                               stderr=subprocess.STDOUT)
    print(completed.stdout, end="", flush=True)
    match = re.search(r"Ran (\d+) tests? in ", completed.stdout)
    count = int(match[1]) if match else 0
    if completed.returncode or not count or (expected is not None and count != expected):
        raise ValueError(f"Source-only suite failed or test population changed: {name}")
    return {"suite": name, "tests": count, "status": "PASS"}


def main(argv=None):
    args = validated_args(argv)
    started = datetime.now(timezone.utc).isoformat()
    try:
        source = check_source_state()
        print("PASS: pinned assembly, maintained symbols, introduction, EQU layout and edited comments",
              flush=True)
        # The suites are read-only and independent. Running four at a time
        # keeps the complete source check within normal command time while
        # retaining each suite's own process and exact test-count guard.
        with ThreadPoolExecutor(max_workers=min(4, len(TEST_SUITES))) as executor:
            suites = list(executor.map(
                lambda item: run_suite(item[0], item[1]), TEST_SUITES
            ))
        assembly = {"status": "NOT_RUN", "reason": "explicit --static-only"}
        if not args.static_only:
            build = ROOT / "build"
            build.mkdir(exist_ok=True)
            output = Path(tempfile.mkdtemp(prefix="source-check-", dir=build)) / "reconstructed.bin"
            native_report = output.with_suffix(".native.json")
            command = [sys.executable, "-B", str(ROOT / "tools/verify.py"),
                       "--assembler", str(args.assembler.resolve()),
                       "--include-dir", str(args.include_dir.resolve()),
                       "--output", str(output),
                       "--report", str(native_report)]
            if args.original:
                command.extend(["--original", str(args.original.resolve())])
            subprocess.run(command, cwd=ROOT, check=True)
            assembly = json.loads(native_report.read_text())
            assembly["output_path"] = str(output.relative_to(ROOT))
            assembly["report_path"] = str(native_report.relative_to(ROOT))
        result = {"schema": "ikplus-r66-source-checks-v1", "status": "PASS",
                  "tier": "static-only" if args.static_only else "source-and-assembly",
                  "started_utc": started, "finished_utc": datetime.now(timezone.utc).isoformat(),
                  "source": source, "suites": suites, "test_count": sum(s["tests"] for s in suites),
                  "assembly": assembly,
                  "historical_evidence_tests": {"status": "NOT_RUN",
                                               "reason": "separate evidence-dependent tier"},
                  "new_emulator_captures": 0}
        if args.report:
            with args.report.open("x") as stream:
                stream.write(json.dumps(result, indent=2) + "\n")
        print(json.dumps(result, indent=2), flush=True)
        return 0
    except (ValueError, KeyError, TypeError, OSError, subprocess.CalledProcessError) as error:
        print("FAIL:", error, file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
