#!/usr/bin/env python3
"""Verify the retail-image bytes and the assembled semantic-label addresses.

The verifier accepts both current VASM listings (``name A:hex``/``name E:hex``)
and older VASM 1.8 listings (``name EXPR(decimal=0xhex) ABS/EQU``).  It first
requests ``-Lall`` and retries without that option only when the assembler
explicitly reports that the option is unknown.  The fallback keeps the build
strict while allowing the source edition to be checked with independently
packaged VASM builds that predate ``-Lall``.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import runpy
import subprocess
from datetime import datetime, timezone
from pathlib import Path


PROJECT = Path(__file__).resolve().parents[1]
EXPECTED_LENGTH = 362_496
EXPECTED_SHA256 = "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d"
ORIGIN = 0x600
REQUIRED_INCLUDES = (
    "hardware/custom.i",
    "hardware/cia.i",
    "hardware/intbits.i",
    "hardware/dmabits.i",
)


def identity(path: Path) -> dict[str, int | str]:
    data = path.read_bytes()
    return {"bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()}


def assembler_banner(assembler: Path) -> str:
    """Return VASM's version banner without treating its no-input exit as failure."""
    completed = subprocess.run(
        [str(assembler.resolve()), "-Fbin", "-v"],
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
    )
    lines = [line.rstrip() for line in completed.stdout.splitlines() if line.strip()]
    # Old VASM reports the unknown -v option before printing its version. Keep
    # only the stable product/version lines and omit the expected no-input text.
    kept = [line for line in lines if line.startswith(("vasm ", "vasm M68k/", "vasm motorola ",
                                                       "vasm binary "))]
    if not kept:
        raise ValueError("Unable to read a VASM version banner")
    return "\n".join(kept)


def parse_listing_symbols(text: str) -> tuple[dict[str, int], str]:
    """Parse symbol values from new and old VASM listing formats."""
    current = {
        match[1]: int(match[2], 16)
        for match in re.finditer(
            r"^([A-Za-z_]\w*)\s+[AE]:([0-9A-Fa-f]+)\s*$", text, re.MULTILINE
        )
    }
    legacy = {}
    for match in re.finditer(
        r"^([A-Za-z_]\w*)\s+EXPR\((-?\d+)=0x[0-9A-Fa-f]+\)\s+.*$",
        text,
        re.MULTILINE,
    ):
        value = int(match[2], 10)
        # VASM 1.8 prints high absolute addresses as signed 32-bit decimal
        # values while the configured source uses their unsigned hex form.
        legacy[match[1]] = value & 0xFFFFFFFF
    symbols = {**legacy, **current}
    if not symbols:
        raise ValueError("VASM listing contains no recognized symbol table")
    if current and legacy:
        style = "mixed"
    elif current:
        style = "current-a-e"
    else:
        style = "legacy-expr"
    return symbols, style


def verify_symbol_addresses(listing: Path) -> dict[str, int | str]:
    """Check actual assembler values, independently of IRA address comments."""
    symbols, listing_style = parse_listing_symbols(listing.read_text())
    expected: dict[str, int] = {}
    configs = [PROJECT / "disassembly" / "ikplus.cnf",
               *sorted((PROJECT / "disassembly" / "annotations").glob("*.cnf"))]
    for path in configs:
        for line in path.read_text().splitlines():
            fields = line.split()
            if not fields or fields[0] not in {"LABEL", "SYMBOL"}:
                continue
            name, address = fields[1], int(fields[2].replace("$", "0x"), 0)
            if name in expected and expected[name] != address:
                raise SystemExit(f"FAIL: conflicting configured addresses for {name}")
            expected[name] = address
    if not expected:
        raise SystemExit("FAIL: no maintained labels found for address verification")
    mismatches = []
    for name, address in expected.items():
        actual = symbols.get(name)
        if actual != address:
            value = "missing" if actual is None else f"${actual:06X}"
            mismatches.append(f"{name}: expected ${address:06X}, assembled {value}")
    if mismatches:
        raise SystemExit("FAIL: maintained label-address mismatch\n" + "\n".join(mismatches))
    print(f"Maintained label addresses: {len(expected)} / {len(expected)} match")

    namespace = runpy.run_path(str(PROJECT / "tools" / "build-source-index.py"))
    inventory = namespace["source_constant_inventory"](
        (PROJECT / "source" / "ikplus.asm").read_text(), PROJECT / "docs"
    )
    counts: dict[str, int] = {}
    for group, description in (("source", "Source assembly constants"),
                               ("includes", "Selected audio include constants")):
        entries = inventory[group]
        failed = [item["name"] for item in entries
                  if symbols.get(item["name"]) != item["value"]]
        if failed:
            raise SystemExit("FAIL: assembled constant values differ: " + ", ".join(failed))
        print(f"{description}: {len(entries)} / {len(entries)} match")
        counts[group] = len(entries)
    return {
        "maintained_labels": len(expected),
        "source_constants": counts["source"],
        "selected_include_constants": counts["includes"],
        "listing_style": listing_style,
        "listing_symbols": len(symbols),
    }


def verify(binary: bytes, label: str) -> dict[str, int | str]:
    digest = hashlib.sha256(binary).hexdigest()
    print(f"{label}: {len(binary):,} bytes; SHA-256 {digest}")
    if len(binary) != EXPECTED_LENGTH or digest != EXPECTED_SHA256:
        raise SystemExit(f"FAIL: {label} does not match the unpacked IK+ reference")
    return {"bytes": len(binary), "sha256": digest}


def assemble(assembler: Path, include_dir: Path, source: Path,
             output: Path, listing: Path) -> dict[str, str | bool]:
    base = [
        str(assembler.resolve()), "-no-opt", "-Fbin",
        "-L", str(listing),
        f"-I{include_dir.resolve()}",
        "-o", str(output), str(source),
    ]
    attempts = [
        (base[:5] + ["-Lall"] + base[5:], "explicit-Lall"),
        (base, "default-symbol-table"),
    ]
    for index, (command, mode) in enumerate(attempts):
        output.unlink(missing_ok=True)
        listing.unlink(missing_ok=True)
        completed = subprocess.run(
            command,
            cwd=PROJECT,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
        )
        if completed.returncode == 0:
            print(completed.stdout, end="")
            return {"status": "PASS", "listing_option": mode,
                    "fallback_used": index == 1}
        unknown_lall = index == 0 and re.search(
            r"unknown option\s*<\s*-Lall\s*>", completed.stdout, re.IGNORECASE
        )
        if unknown_lall:
            print("VASM does not support -Lall; retrying with its default symbol table.")
            continue
        print(completed.stdout, end="")
        raise subprocess.CalledProcessError(completed.returncode, command,
                                            output=completed.stdout)
    raise ValueError("VASM listing-option fallback did not produce an output image")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--assembler", required=True, type=Path,
                        help="vasmm68k_mot executable")
    parser.add_argument("--include-dir", required=True, type=Path,
                        help="meithecatte/amiga-includes/Include")
    parser.add_argument("--original", type=Path, default=None,
                        help="optional independently unpacked IK+ retail binary")
    parser.add_argument("--output", type=Path,
                        default=PROJECT / "build" / "reconstructed.bin")
    parser.add_argument("--report", type=Path,
                        help="write a new JSON native-build report")
    args = parser.parse_args()

    missing = [name for name in REQUIRED_INCLUDES if not (args.include_dir / name).is_file()]
    if missing:
        parser.error("--include-dir lacks required file(s): " + ", ".join(missing))
    if not args.assembler.is_file():
        parser.error("--assembler must be a file")
    if args.report is not None and args.report.exists():
        parser.error("refusing to overwrite an existing native-build report")

    args.output.parent.mkdir(parents=True, exist_ok=True)
    listing = args.output.with_suffix(".lst")
    started = datetime.now(timezone.utc).isoformat()
    assembly_mode = assemble(
        args.assembler, args.include_dir, PROJECT / "source" / "ikplus.asm",
        args.output, listing,
    )

    rebuilt = args.output.read_bytes()
    rebuilt_identity = verify(rebuilt, "Reconstructed source")
    symbols = verify_symbol_addresses(listing)

    direct_comparison = False
    original_identity = None
    if args.original is not None:
        original = args.original.read_bytes()
        original_identity = verify(original, "Unpacked retail reference")
        if rebuilt != original:
            first = next(i for i, pair in enumerate(zip(rebuilt, original))
                         if pair[0] != pair[1])
            raise SystemExit(f"FAIL: first difference at offset {first:#x}, "
                             f"runtime address ${first + ORIGIN:X}")
        direct_comparison = True
        print("Byte-for-byte comparison: identical")

    report = {
        "schema": "ikplus-r66-native-build-v1",
        "status": "PASS",
        "started_utc": started,
        "finished_utc": datetime.now(timezone.utc).isoformat(),
        "source": identity(PROJECT / "source" / "ikplus.asm"),
        "assembler": {
            **identity(args.assembler),
            "banner": assembler_banner(args.assembler),
        },
        "include_files": {
            name: identity(args.include_dir / name) for name in REQUIRED_INCLUDES
        },
        "assembly_invocation": assembly_mode,
        "output": rebuilt_identity,
        "listing": {**identity(listing), **symbols},
        "expected_origin": "0x600",
        "exact_reference_identity_match": True,
        "direct_original_comparison": direct_comparison,
        "original": original_identity,
    }
    if args.report is not None:
        args.report.parent.mkdir(parents=True, exist_ok=True)
        with args.report.open("x") as stream:
            stream.write(json.dumps(report, indent=2) + "\n")
    print("PASS: retail image bytes and maintained label addresses match")
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
