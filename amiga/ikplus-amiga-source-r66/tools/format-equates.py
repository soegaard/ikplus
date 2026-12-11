#!/usr/bin/env python3
"""Align all EQU columns with spaces. SOURCE [--check]; no other lines change."""

from __future__ import annotations

import argparse
from pathlib import Path

from equate_layout import format_equates, parse_equate


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("--check", action="store_true", help="Check without writing")
    args = parser.parse_args()
    try:
        source = args.source.read_bytes().decode("utf-8")
        formatted = format_equates(source)
        count = sum(parse_equate(line) is not None for line in source.splitlines(keepends=True))
        if args.check:
            if formatted != source:
                raise ValueError("EQU definitions are not in the maintained column layout")
        elif formatted != source:
            args.source.write_bytes(formatted.encode("utf-8"))
    except (OSError, UnicodeError, ValueError) as error:
        parser.exit(1, f"FAIL: {error}\n")
    print(f"PASS: {count} EQU definitions use consistent space-padded columns")


if __name__ == "__main__":
    main()
