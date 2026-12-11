#!/usr/bin/env python3
"""Name 72 verified geometry operands in the shared CPU sprite helpers.

SOURCE --original IMAGE [--check]. Adds four separately scoped byte-distance
equates and rewrites only the pinned numeric tokens. --check never writes.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import runpy

from equate_layout import canonicalize_block

PROJECT = Path(__file__).resolve().parents[1]
AUDIT = runpy.run_path(str(PROJECT/'tools/analyze-planar-operands.py'))
require = AUDIT['require']


def normalize_source(source, image):
    catalog = AUDIT['analyze'](image, source)
    require(json.loads((PROJECT/'docs/planar-operands.json').read_text()) == catalog,
            'Maintained planar operand catalog differs')
    equates, block, org_index = AUDIT['equate_block'](source)
    targets = {item['address']: item for item in AUDIT['TARGETS']}
    newline = '\r\n' if '\r\n' in source else '\n'
    if newline == '\r\n':
        require('\n' not in source.replace('\r\n', ''), 'Mixed source newline conventions')
    output, seen = [], set()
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
            require(address not in seen, 'Repeated geometry instruction while rewriting')
            seen.add(address)
            operand = AUDIT['canonical_operand'](match['operand'], targets[address], equates)
            output.append(line[:match.start('operand')] + operand + line[match.end('operand'):])
        else:
            output.append(line)
    require(seen == set(targets), 'A pinned geometry operand was not rewritten')
    result = ''.join(output)
    require(AUDIT['analyze'](image, result) == catalog, 'Geometry rewrite changed the derived contract')
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('--original', required=True, type=Path)
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    try:
        source = args.source.read_bytes().decode('utf-8')
        result = normalize_source(source, args.original.read_bytes())
        if args.check:
            require(result == source, 'Planar geometry operands are not in canonical form')
        elif result != source:
            args.source.write_bytes(result.encode('utf-8'))
    except (ValueError, OSError) as error:
        parser.exit(1, f'FAIL: {error}\n')
    print('PASS: 72 planar geometry operands in 72 instructions; four byte-distance equates')


if __name__ == '__main__':
    main()
