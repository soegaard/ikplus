#!/usr/bin/env python3
"""Name 76 verified A0 field displacements in 70 music-player instructions.

SOURCE --original IMAGE [--check]. Adds one delimited offset-equate block,
preserves opcode comments and all unrelated text, and accepts both the original
numeric fields and its verified canonical form. --check never writes.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import runpy

from equate_layout import canonicalize_block

PROJECT = Path(__file__).resolve().parents[1]
AUDIT = runpy.run_path(str(PROJECT/'tools/analyze-music-fields.py'))
require = AUDIT['require']


def normalize_source(source, image):
    catalog = AUDIT['analyze'](image, source)
    require(json.loads((PROJECT/'docs/music-fields.json').read_text()) == catalog,
            'Maintained music-field catalog differs')
    equates, block, org_index = AUDIT['equate_block'](source)
    # The analyzer has already verified every original operand, its encoded
    # width/displacement and all 184 instruction boundaries in this region.
    targets = {entry[0] for entry in AUDIT['TARGETS']}
    lines = source.splitlines(keepends=True)
    output = []
    seen = set()
    newline = '\r\n' if '\r\n' in source else '\n'
    if newline == '\r\n':
        require('\n' not in source.replace('\r\n', ''), 'Mixed source newline conventions')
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
            require(address not in seen, 'Repeated music instruction while rewriting')
            seen.add(address)
            def replace(displacement):
                value = AUDIT['expression_value'](displacement[1], equates)
                return f"({AUDIT['EXPRESSIONS'][value]},A0)"
            operands = AUDIT['DISPLACEMENT'].sub(replace, match['operand'])
            output.append(line[:match.start('operand')] + operands + line[match.end('operand'):])
        else:
            output.append(line)
    require(seen == targets, 'A pinned music instruction was not rewritten')
    result = ''.join(output)
    require(AUDIT['analyze'](image, result) == catalog,
            'Music field rewrite changed the derived contract')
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
            require(result == source, 'Music field operands are not in canonical form')
        elif result != source:
            args.source.write_bytes(result.encode('utf-8'))
    except (ValueError, OSError) as error:
        parser.exit(1, f'FAIL: {error}\n')
    print('PASS: 76 music field displacements in 70 instructions; 25 offset/stride equates')


if __name__ == '__main__':
    main()
