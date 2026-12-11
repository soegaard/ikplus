#!/usr/bin/env python3
"""Format 16 plane-mask records and 64 HUD glyphs, preserving all 640 bytes.

SOURCE --original IMAGE [--check]. Reuses the R16 strict DC/DS reader on this
separate span, with a private font-comment formatter. Meaningful comments and
labels retain their byte positions. Unknown expressions, changed bytes,
misplaced labels and markers inside scalar words fail before any source write.
"""
from __future__ import annotations

import argparse
import importlib.util
import json
from pathlib import Path
import runpy

PROJECT = Path(__file__).resolve().parents[1]


def require(condition, message):
    if not condition:
        raise ValueError(message.replace('Music', 'HUD font').replace('music', 'HUD font'))


def row_comment(address, data, row):
    first = row['address']
    whole = bytes.fromhex(row['bytes'])
    offset = address-first
    if not (0 <= offset < len(whole) and data and offset+len(data) <= len(whole)
            and offset % row['width'] == 0 and len(data) % row['width'] == 0
            and data == whole[offset:offset+len(data)]):
        return None
    note = row['note']
    if offset or len(data) != len(whole):
        note += f'; record bytes {offset}..{offset+len(data)-1}'
    return f'{address:05x}: font: {note}'


def strict_reader():
    # Each call receives an isolated module namespace. No existing tool or
    # file is modified; only these parser/emitter callbacks are specialized.
    spec = importlib.util.spec_from_file_location('_ikplus_font_data_reader',
                                                  PROJECT/'tools/format-music-data.py')
    require(spec is not None and spec.loader is not None, 'Missing strict data reader')
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    module.row_comment = row_comment
    module.require = require
    return module


def format_source(text, image):
    analyzer = runpy.run_path(str(PROJECT/'tools/render-font-atlas.py'))
    catalog = analyzer['extract'](image, text)
    require(catalog == json.loads((PROJECT/'docs/font-layout.json').read_text()),
            'Font layout catalog is stale')
    reader = strict_reader()
    labels = analyzer['configured_labels']()
    span = catalog['span']
    start, end = span['start'], span['end_exclusive']
    positions = reader.label_positions(text)
    first = [p for p in positions if p[0] == span['start_label']]
    last = [p for p in positions if p[0] == span['end_label']]
    require(len(first) == len(last) == 1 and first[0][1] < last[0][1],
            'Missing, duplicate or reversed font span boundary')
    require(labels[span['start_label']] == start and labels[span['end_label']] == end,
            'Configured font boundary changed')
    for line in text[last[0][2]:].splitlines():
        body, separator, comment = line.partition(';')
        if not body.strip() or reader.LABEL.fullmatch(line):
            continue
        address = reader.ADDRESS.match(comment) if separator else None
        require(address is not None and int(address[1], 16) == end,
                'Font end label moved from its addressed row')
        break
    else:
        raise ValueError('Font end boundary has no following row')
    left, right = first[0][1], last[0][1]
    markers = reader.parse_segment(text[left:right], start, end, image, labels, catalog['rows'])
    newline = '\r\n' if '\r\n' in text else '\n'
    replacement = reader.emit_segment(catalog['rows'], markers, start, end, newline)
    reparsed = reader.parse_segment(replacement, start, end, image, labels, catalog['rows'])
    require(reparsed == markers, 'HUD formatting changed a label or meaningful comment')
    return text[:left]+replacement+text[right:]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('--original', required=True, type=Path)
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    try:
        original = args.source.read_bytes()
        text = original.decode('utf-8')
        formatted = format_source(text, args.original.read_bytes()).encode('utf-8')
        if args.check:
            require(formatted == original, 'HUD font data is not in canonical form')
        elif formatted != original:
            args.source.write_bytes(formatted)
    except (ValueError, KeyError, OSError) as error:
        parser.exit(1, f'FAIL: {error}\n')
    print('PASS: 16 plane-mask records and 64 HUD glyphs preserve all 640 bytes')


if __name__ == '__main__':
    main()
