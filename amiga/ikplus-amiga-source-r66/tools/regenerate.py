#!/usr/bin/env python3
"""Regenerate source from an independently supplied unpacked retail image.

Requires IRA V2.09, vasm M68k, and the user's checkout of Amiga includes.
The 362,496-byte retail image is NEVER bundled with this project.
The default is source-only. --with-evidence additionally validates the
complete retained research corpus; missing evidence is an error, not a skip.
"""

from __future__ import annotations

import argparse
import hashlib
import shutil
import subprocess
import sys
from pathlib import Path

from source_edition import preflight_evidence


PROJECT = Path(__file__).resolve().parents[1]
EXPECTED = "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d"


def run(command: list[str], cwd: Path = PROJECT) -> None:
    result = subprocess.run(command, cwd=cwd, text=True, stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT)
    if result.returncode:
        print(result.stdout[-4000:], file=sys.stderr)
        raise SystemExit(f"Command failed ({result.returncode}): {command[0]}")


def main(argv=None) -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--original", required=True, type=Path,
                        help="the unpacked 362,496-byte Amiga retail executable")
    parser.add_argument("--ira", required=True, type=Path, help="IRA binary")
    parser.add_argument("--assembler", required=True, type=Path,
                        help="vasmm68k_mot executable")
    parser.add_argument("--include-dir", required=True, type=Path,
                        help="meithecatte/amiga-includes/Include")
    parser.add_argument("--with-evidence", action="store_true",
                        help="also run legacy evidence audits; requires the full R35 corpus")
    args = parser.parse_args(argv)

    # Availability is checked before even the temporary original or merged
    # config is written. The lean source edition does not contain this corpus.
    if args.with_evidence:
        try:
            preflight_evidence(PROJECT)
        except (ValueError, KeyError, TypeError, OSError) as error:
            parser.error(str(error))

    original = args.original.resolve()
    raw = original.read_bytes()
    if hashlib.sha256(raw).hexdigest() != EXPECTED:
        parser.error("Input is not the exact known unpacked IK+ retail image")
    if not args.ira.is_file():
        parser.error("--ira must point to the IRA executable")
    if not args.assembler.is_file():
        parser.error("--assembler must point to vasmm68k_mot")
    if not (args.include_dir / "hardware/custom.i").is_file():
        parser.error("--include-dir must contain hardware/custom.i")

    build = PROJECT / "build"
    build.mkdir(exist_ok=True)
    temporary_binary = build / "retail_annotated.bin"
    temporary_config = build / "retail_annotated.cnf"
    ira_output = PROJECT / "disassembly" / "ikplus-annotated"
    shutil.copyfile(original, temporary_binary)

    merge_command = [
        sys.executable, str(PROJECT / "tools" / "merge-ira-config.py"),
        str(PROJECT / "disassembly" / "ikplus-automatic.cnf"),
        str(PROJECT / "disassembly" / "ikplus.cnf"), str(temporary_config),
    ]
    for fragment in sorted((PROJECT / "disassembly" / "annotations").glob("*.cnf")):
        merge_command.extend(["--extra", str(fragment)])
    run(merge_command)

    # IRA finds its config next to its input *basename* in its current
    # working directory. -CONFIG consumes the saved -PREPROC map; do not
    # combine -PREPROC and -CONFIG in the same IRA invocation.
    run([str(args.ira.resolve()), "-BINARY", "-OFFSET=0x600", "-A",
         "-CONFIG", "-NEWSTYLE", "-COMPAT=bi", temporary_binary.name,
         str(ira_output)], cwd=build)

    run([sys.executable, str(PROJECT / "tools" / "finish-source.py"),
         str(ira_output), str(PROJECT / "source" / "ikplus.asm")])

    run([sys.executable, str(PROJECT / "tools" / "decode-memory-rotates.py"),
         str(PROJECT / "source" / "ikplus.asm")])

    run([sys.executable, str(PROJECT / "tools" / "format-fighter-tables.py"),
         str(PROJECT / "source" / "ikplus.asm")])

    run([sys.executable, str(PROJECT / "tools" / "format-contact-tables.py"),
         str(PROJECT / "source" / "ikplus.asm")])

    run([sys.executable, str(PROJECT / "tools" / "format-dispatch-tables.py"),
         str(PROJECT / "source" / "ikplus.asm"), "--original", str(original)])

    run([sys.executable, str(PROJECT / "tools" / "format-round-tables.py"),
         str(PROJECT / "source" / "ikplus.asm"), "--original", str(original)])

    run([sys.executable, str(PROJECT / "tools" / "format-keyboard-tables.py"),
         str(PROJECT / "source" / "ikplus.asm"), "--original", str(original)])

    run([sys.executable, str(PROJECT / "tools" / "format-copper-lists.py"),
         str(PROJECT / "source" / "ikplus.asm"), "--original", str(original)])

    run([sys.executable, str(PROJECT / "tools" / "format-text-scripts.py"),
         str(PROJECT / "source" / "ikplus.asm"), "--original", str(original)])

    run([sys.executable, str(PROJECT / "tools" / "format-highscore-tables.py"),
         str(PROJECT / "source" / "ikplus.asm"), "--original", str(original)])

    run([sys.executable, str(PROJECT / "tools" / "format-effect-tables.py"),
         str(PROJECT / "source" / "ikplus.asm"), "--original", str(original)])

    run([sys.executable, str(PROJECT / "tools" / "format-counted-name-records.py"),
         str(PROJECT / "source" / "ikplus.asm"), "--original", str(original)])

    run([sys.executable, str(PROJECT / "tools" / "format-scenery-scripts.py"),
         str(PROJECT / "source" / "ikplus.asm"), "--original", str(original)])

    run([sys.executable, str(PROJECT / "tools" / "format-scenery-tables.py"),
         str(PROJECT / "source" / "ikplus.asm"), "--original", str(original)])

    run([sys.executable, str(PROJECT / "tools" / "format-title-tables.py"),
         str(PROJECT / "source" / "ikplus.asm"), "--original", str(original)])

    run([sys.executable, str(PROJECT / "tools" / "format-music-data.py"),
         str(PROJECT / "source" / "ikplus.asm"), "--original", str(original)])

    run([sys.executable, str(PROJECT / "tools" / "format-water-data.py"),
         str(PROJECT / "source" / "ikplus.asm"), "--original", str(original)])

    run([sys.executable, str(PROJECT / "tools" / "format-hud-font-data.py"),
         str(PROJECT / "source" / "ikplus.asm"), "--original", str(original)])

    run([sys.executable, str(PROJECT / "tools" / "normalize-music-fields.py"),
         str(PROJECT / "source" / "ikplus.asm"), "--original", str(original)])

    for name in ("normalize-particle-fields.py", "normalize-planar-operands.py",
                 "normalize-effect-operands.py"):
        run([sys.executable, str(PROJECT / "tools" / name),
             str(PROJECT / "source" / "ikplus.asm"), "--original", str(original)])

    run([sys.executable, str(PROJECT / "tools" / "normalize-address-expressions.py"),
         str(PROJECT / "source" / "ikplus.asm"), "--original", str(original)])

    run([sys.executable, str(PROJECT / "tools" / "format-equates.py"),
         str(PROJECT / "source" / "ikplus.asm")])

    run([sys.executable, str(PROJECT / "tools" / "verify.py"),
         "--assembler", str(args.assembler.resolve()),
         "--include-dir", str(args.include_dir.resolve()),
         "--original", str(original)])

    run([sys.executable, str(PROJECT / "tools" / "build-source-index.py")])

    run([sys.executable, str(PROJECT / "tools" / "check-source.py"), "--static-only"])
    if not args.with_evidence:
        print("PASS: source regenerated, assembled byte-identically, and source-only "
              "checks passed. Historical evidence audits were not requested.")
        return

    # The explicit research tier retains the historical validators. It reads
    # existing evidence/reports and does not start a new emulator campaign.
    run([sys.executable, str(PROJECT / "tools" / "analyze-label-audit.py"), "--check"])

    for name in ("analyze-code-boundaries.py", "analyze-unresolved-low-state.py",
                 "analyze-unresolved-scenery-state.py", "analyze-music-layout.py",
                 "analyze-water-layout.py", "render-font-atlas.py",
                 "analyze-machine-ownership.py", "analyze-music-runtime-contracts.py",
                 "analyze-title-particle-contracts.py", "analyze-sprite-contracts.py",
                 "analyze-effect-runtime-contracts.py"):
        run([sys.executable, str(PROJECT / "tools" / name),
             "--image", str(build / "reconstructed.bin"),
             "--source", str(PROJECT / "source" / "ikplus.asm"), "--check"])

    run([sys.executable, str(PROJECT / "tools" / "analyze-music-fields.py"),
         "--image", str(build / "reconstructed.bin"),
         "--source", str(PROJECT / "source" / "ikplus.asm"),
         "--listing", str(build / "reconstructed.lst"), "--check"])

    for name in ("analyze-particle-fields.py", "analyze-planar-operands.py",
                 "analyze-effect-operands.py"):
        run([sys.executable, str(PROJECT / "tools" / name),
             "--image", str(build / "reconstructed.bin"),
             "--source", str(PROJECT / "source" / "ikplus.asm"),
             "--listing", str(build / "reconstructed.lst"), "--check"])

    run([sys.executable, str(PROJECT / "tools" / "analyze-effect-samples.py"),
         str(build / "reconstructed.bin"), "--source", str(PROJECT / "source" / "ikplus.asm"),
         "--check"])

    run([sys.executable, str(PROJECT / "tools" / "analyze-native-runtime.py"), "--check"])
    run([sys.executable, str(PROJECT / "tools" / "analyze-physical-runtime.py"), "--check"])

    for name in ("analyze-instruction-coverage.py", "analyze-coverage-scenarios.py",
                 "analyze-highscore-runtime.py"):
        run([sys.executable, str(PROJECT / "tools" / name), "--check"])

    run([sys.executable, str(PROJECT / "tools" / "analyze-physical-runtime.py"),
         "--evidence-dir", str(PROJECT / "runtime" / "coverage-evidence"),
         "--output", str(PROJECT / "docs" / "coverage-physical.json"), "--check"])

    for name in ("analyze-targeted-coverage.py", "analyze-targeted-runtime.py",
                 "analyze-fighter-bomb-probes.py", "analyze-retail-disk-path.py"):
        run([sys.executable, str(PROJECT / "tools" / name), "--check"])
    run([sys.executable, str(PROJECT / "tools" / "analyze-music-reachability.py"),
         "--image", str(build / "reconstructed.bin"), "--check"])
    run([sys.executable, str(PROJECT / "tools" / "analyze-physical-runtime.py"),
         "--evidence-dir", str(PROJECT / "runtime" / "targeted-evidence"),
         "--output", str(PROJECT / "docs" / "targeted-physical.json"), "--check"])

    for name in ("analyze-bonus-coverage.py", "analyze-opposite-kick.py",
                 "analyze-bomb-survival.py", "analyze-bomb-contact.py"):
        run([sys.executable, str(PROJECT / "tools" / name), "--check"])
    run([sys.executable, str(PROJECT / "tools" / "analyze-mask-reachability.py"),
         "--image", str(build / "reconstructed.bin"), "--check"])
    run([sys.executable, str(PROJECT / "tools" / "analyze-physical-runtime.py"),
         "--evidence-dir", str(PROJECT / "runtime" / "bonus-evidence"),
         "--output", str(PROJECT / "docs" / "bonus-physical.json"), "--check"])

    for name in ("analyze-late-bomb-coverage.py", "analyze-late-bomb-runtime.py",
                 "compare-planner-chipram.py"):
        run([sys.executable, str(PROJECT / "tools" / name), "--check"])
    run([sys.executable, str(PROJECT / "tools" / "analyze-published-bomb-mask.py"),
         "--image", str(build / "reconstructed.bin"), "--check"])
    run([sys.executable, str(PROJECT / "tools" / "analyze-physical-runtime.py"),
         "--evidence-dir", str(PROJECT / "runtime" / "late-bomb-evidence"),
         "--output", str(PROJECT / "docs" / "late-bomb-physical.json"), "--check"])

    for name in ("analyze-ball-completion-runtime.py", "analyze-ball-completion-coverage.py",
                 "compare-ball-planner-chipram.py"):
        run([sys.executable, str(PROJECT / "tools" / name), "--check"])
    run([sys.executable, str(PROJECT / "tools" / "analyze-physical-runtime.py"),
         "--evidence-dir", str(PROJECT / "runtime" / "ball-completion-evidence"),
         "--output", str(PROJECT / "docs" / "ball-completion-physical.json"), "--check"])
    run([sys.executable, str(PROJECT / "runtime" / "ball-completion" / "replay.py"),
         "--validate-only"])

    run([sys.executable, str(PROJECT / "tools" / "analyze-unvisited-regions.py"),
         "--image", str(build / "reconstructed.bin"), "--check"])
    run([sys.executable, str(PROJECT / "tests" / "test-unvisited-regions.py")])

    run([sys.executable, str(PROJECT / "runtime" / "phase1" / "replay.py"), "--validate-only"])
    for name in ("build-phase1-plan.py", "analyze-phase1-coverage.py", "analyze-phase1-progress.py",
                 "analyze-phase1-scenery.py", "analyze-phase1-german.py", "analyze-phase1-auxiliary.py"):
        run([sys.executable, str(PROJECT / "tools" / name), "--check"])

    run([sys.executable, str(PROJECT / "runtime" / "rounds" / "replay.py"), "--validate-only"])
    for name in ("build-rounds-plan.py", "analyze-rounds-coverage.py", "analyze-rounds-progress.py",
                 "analyze-round-ties.py"):
        run([sys.executable, str(PROJECT / "tools" / name), "--check"])
    run([sys.executable, str(PROJECT / "tools" / "analyze-round-inactivity.py"),
         "--check", str(PROJECT / "docs" / "round-inactivity.json")])

    run([sys.executable, str(PROJECT / "runtime" / "highscore" / "replay.py"), "--validate-only"])
    for name in ("build-highscore-plan.py", "analyze-highscore-coverage.py",
                 "analyze-highscore-progress.py", "analyze-highscore-candidates.py"):
        run([sys.executable, str(PROJECT / "tools" / name), "--check"])
    run([sys.executable, str(PROJECT / "tools" / "analyze-highscore-presentation.py"),
         "--check", str(PROJECT / "docs" / "highscore-presentation.json")])

    run([sys.executable, str(PROJECT / "runtime" / "placement" / "replay.py"), "--validate-only"])
    for name in ("build-placement-plan.py", "analyze-placement-coverage.py",
                 "analyze-placement-progress.py", "analyze-placement-runtime.py"):
        run([sys.executable, str(PROJECT / "tools" / name), "--check"])
    for name in ("test-placement-geometry.py", "test-placement-replay.py",
                 "test-placement-runtime.py"):
        run([sys.executable, str(PROJECT / "tests" / name)])

    run([sys.executable, str(PROJECT / "runtime" / "contact" / "replay.py"), "--validate-only"])
    run([sys.executable, str(PROJECT / "tools" / "generate-contact-inputs.py"), "--check"])
    for name in ("build-contact-plan.py", "analyze-contact-coverage.py",
                 "analyze-contact-progress.py", "analyze-contact-runtime.py"):
        run([sys.executable, str(PROJECT / "tools" / name), "--check"])
    run([sys.executable, str(PROJECT / "tests" / "test-contact-runtime.py")])

    run([sys.executable, str(PROJECT / "runtime" / "progression" / "replay.py"), "--validate-only"])
    run([sys.executable, str(PROJECT / "tools" / "inventory-progression-checkpoints.py"), "--check"])
    for name in ("build-progression-plan.py", "analyze-progression-coverage.py",
                 "analyze-progression-progress.py", "analyze-progression-runtime.py"):
        run([sys.executable, str(PROJECT / "tools" / name), "--check"])
    run([sys.executable, str(PROJECT / "tests" / "test-progression-runtime.py")])

    run([sys.executable, str(PROJECT / "tools" / "analyze-producer-domains.py"),
         "--image", str(build / "reconstructed.bin"), "--check"])
    run([sys.executable, str(PROJECT / "tests" / "test-producer-domains.py")])

    run([sys.executable, str(PROJECT / "tools" / "generate-fighting-inputs.py"), "--check"])
    run([sys.executable, str(PROJECT / "runtime" / "fighting" / "replay.py"),
         "--validate-only"])
    run([sys.executable, str(PROJECT / "tools" / "export-fighting-frame.py"), "--check"])
    for name in ("analyze-fighting-coverage.py", "analyze-fighting-runtime.py"):
        run([sys.executable, str(PROJECT / "tools" / name), "--check"])
    run([sys.executable, str(PROJECT / "tests" / "test-fighting-runtime.py")])

    run([sys.executable, str(PROJECT / "runtime" / "special-contact" / "replay.py"),
         "--validate-only"])
    for name in ("build-special-contact-plan.py", "export-special-contact-frames.py",
                 "analyze-special-contact-coverage.py", "analyze-special-contact-runtime.py"):
        run([sys.executable, str(PROJECT / "tools" / name), "--check"])
    for name in ("test-special-contact-model.py", "test-special-contact-runtime.py"):
        run([sys.executable, str(PROJECT / "tests" / name)])

    print("PASS: byte-identical source reconstruction and explicitly requested "
          "historical evidence audits. No new gameplay capture was performed.")


if __name__ == "__main__":
    main()
