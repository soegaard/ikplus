#!/usr/bin/env python3
"""Name eighteen verified effect immediates using existing include/data symbols.

SOURCE --original IMAGE [--check]. This pass inserts no equates, changes only
the selected immediate expressions, and preserves unrelated source/comments.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import runpy

PROJECT = Path(__file__).resolve().parents[1]
AUDIT = runpy.run_path(str(PROJECT/'tools/analyze-effect-operands.py'))
require = AUDIT['require']


def normalize_source(source, image):
    catalog = AUDIT['analyze'](image, source)
    require(json.loads((PROJECT/'docs/effect-operands.json').read_text()) == catalog,
            'Maintained effect-operand catalog differs')
    if '\r\n' in source:
        require('\n' not in source.replace('\r\n', ''), 'Mixed source newline conventions')
    targets = {entry['address']: entry for entry in catalog['instruction_rewrites']}
    output, seen = [], set()
    for line in source.splitlines(keepends=True):
        match = AUDIT['ROW'].fullmatch(line)
        if not match or int(match['address'], 16) not in targets:
            output.append(line)
            continue
        address = int(match['address'], 16)
        require(address not in seen, 'Repeated effect instruction while rewriting')
        seen.add(address)
        canonical = targets[address]['canonical_operands']
        if AUDIT['compact'](match['operand']) == canonical:
            output.append(line)
        else:
            comma = match['operand'].index(',')
            operand = canonical.partition(',')[0] + match['operand'][comma:]
            output.append(line[:match.start('operand')] + operand + line[match.end('operand'):])
    require(seen == set(targets), 'A pinned effect instruction was not rewritten')
    result = ''.join(output)
    require(AUDIT['analyze'](image, result) == catalog, 'Effect rewrite changed the derived contract')
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('--original', required=True, type=Path)
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    try:
        source = args.source.read_bytes().decode()
        result = normalize_source(source, args.original.read_bytes())
        if args.check:
            require(result == source, 'Effect operand spellings are not canonical')
        elif result != source:
            args.source.write_bytes(result.encode())
    except (ValueError, OSError) as error:
        parser.exit(1, f'FAIL: {error}\n')
    print('PASS: 18 effect immediate operands; 10 external constants and two existing data addresses')


if __name__ == '__main__':
    main()
