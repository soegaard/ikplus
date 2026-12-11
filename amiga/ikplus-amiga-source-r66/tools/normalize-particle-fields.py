#!/usr/bin/env python3
"""Name eighteen verified particle operands without changing instruction bytes.

SOURCE --original IMAGE [--check]. Adds a ten-constant equate block. Original
and canonical operands are accepted; unrelated text and comments are retained.
--check compares the canonical result without writing the source.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import runpy

from equate_layout import canonicalize_block

PROJECT = Path(__file__).resolve().parents[1]
AUDIT = runpy.run_path(str(PROJECT/'tools/analyze-particle-fields.py'))
require = AUDIT['require']


def normalize_source(source, image):
    catalog = AUDIT['analyze'](image, source)
    require(json.loads((PROJECT/'docs/particle-fields.json').read_text()) == catalog,
            'Maintained particle-field catalog differs')
    _, block, org_index = AUDIT['equate_block'](source)
    targets = {entry[0]: entry for entry in AUDIT['TARGETS']}
    output, seen = [], set()
    newline = '\r\n' if '\r\n' in source else '\n'
    if newline == '\r\n':
        require('\n' not in source.replace('\r\n', ''), 'Mixed source newline conventions')
    lines = source.splitlines(keepends=True)
    for index, line in enumerate(lines):
        if block is not None and block[0] <= index <= block[1]:
            if index == block[0]:
                output.append(canonicalize_block(lines[block[0]:block[1] + 1],
                                                AUDIT['BEGIN'], AUDIT['END'], newline))
            continue
        if block is None and index == org_index:
            output.append(AUDIT['canonical_block'](newline) + newline)
        match = AUDIT['ROW'].fullmatch(line)
        if match and int(match['address'], 16) in targets:
            address = int(match['address'], 16)
            require(address not in seen, 'Repeated particle instruction while rewriting')
            seen.add(address)
            operands = AUDIT['rewrite_operand'](match['operand'], targets[address])
            output.append(line[:match.start('operand')] + operands + line[match.end('operand'):])
        else:
            output.append(line)
    require(seen == set(targets), 'A pinned particle instruction was not rewritten')
    result = ''.join(output)
    require(AUDIT['analyze'](image, result) == catalog, 'Particle rewrite changed the derived contract')
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('--original', type=Path, required=True)
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    try:
        source = args.source.read_bytes().decode('utf-8')
        result = normalize_source(source, args.original.read_bytes())
        if args.check:
            require(result == source, 'Particle operands are not in canonical form')
        elif result != source:
            args.source.write_bytes(result.encode('utf-8'))
    except (ValueError, OSError) as error:
        parser.exit(1, f'FAIL: {error}\n')
    print('PASS: eighteen particle operands; six field offsets, stride, two counts and Q6 shift')


if __name__ == '__main__':
    main()
