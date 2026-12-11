#!/usr/bin/env python3
"""Format verified ambient-animation tables as byte/word/pointer rows.

SOURCE --original IMAGE [--check]. All six spans are literal data, pinned
to the complete original image. Labels must agree with maintained CNFs.
Every label, banner, comment and original inline comment stays at its
byte offset. Unknown instructions, expressions, labels or bytes fail
before the single final source write. No audit analyzer is executed.
Pointer values come from maintained CNFs; the full assembly verification
checks the actual source definitions of their targets outside these spans.
IRA's quoted fish-Y row is accepted only at its exact address with matching
standalone address and numeric-byte comments, all checked against the image.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re

PROJECT = Path(__file__).resolve().parents[1]
ORIGIN = 0x600
IMAGE_SIZE = 362496
IMAGE_SHA256 = '009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d'
SPANS = (
    ('BasicSceneryEventIds', 0x19366, 'AnimateFlyingBirds', 0x193E6),
    ('BirdFrameBanks', 0x1944A, 'RestoreBirdBackgrounds', 0x194EA),
    ('SpiderBitplaneFrames', 0x1981A, 'RestorePreviousCrawlerMark', 0x19904),
    ('CrawlerAnimationEndX', 0x199CC, 'AnimateJumpingFish', 0x19A04),
    ('LeafDriftDeltas', 0x19C84, 'AnimateFallingLeaves', 0x19CE4),
    ('PacmanPathSteps', 0x19E68, 'AnimatePacmanVisitor', 0x19ED8),
)
LABEL = re.compile(r'[ \t]*([A-Za-z_][A-Za-z_0-9]*):[ \t]*(?:;[^\r\n]*)?')
DIRECTIVE = re.compile(r'(DC|DS)\.([BWL])[ \t]+(.+)', re.IGNORECASE)
ADDRESS = re.compile(r'\s*([0-9a-fA-F]{5,8})(?=:|\s|$)')
LITERAL = re.compile(r'\$[0-9a-fA-F]+|-?[0-9]+')


def require(condition, message):
    if not condition:
        raise ValueError(message)


def number(token):
    token = token.strip()
    require(LITERAL.fullmatch(token) is not None, f'Unsupported data expression {token!r}')
    return int(token[1:], 16) if token.startswith('$') else int(token)


def regions():
    """Each region has one consumer-established scalar width and row bound."""
    result = []

    def add(name, start, end, width=1, per_row=8, signed=False, symbolic=False):
        require(start < end and (end-start) % width == 0, 'Invalid table extent')
        result.append({'name': name, 'start': start, 'end': end, 'width': width,
                       'per_row': per_row, 'signed': signed, 'symbolic': symbolic})

    for name, start, end in (
        ('event IDs', 0x19366, 0x1936A), ('group defaults', 0x1936A, 0x1936E),
        ('spider phase limits', 0x1936E, 0x19376), ('candidate X', 0x19376, 0x19396),
        ('candidate Y', 0x19396, 0x193B6), ('candidate color', 0x193B6, 0x193D6),
        ('bird direction flags', 0x193D6, 0x193DE), ('bird endpoints', 0x193DE, 0x193E6)):
        add(name, start, end)
    for bank in range(4):
        for frame in range(4):
            start = 0x1944A+40*bank+10*frame
            add(f'bird bank {bank}, frame {frame}', start, start+10, 2, 5)
    add('spider pose 0 words', 0x1981A, 0x1983A, 2)
    add('spider pose 1 words', 0x1983A, 0x1985A, 2)
    add('spider destination row offsets', 0x1985A, 0x198AC, 2)
    add('spider source reveal offsets', 0x198AC, 0x198FE, 2)
    add('spider reveal-offset unused tail', 0x198FE, 0x19904, 2)
    for name, start, end in (
        ('crawler endpoints', 0x199CC, 0x199D4), ('fish starting X', 0x199D4, 0x199E4),
        ('fish starting Y', 0x199E4, 0x199F4), ('fish repeat counts', 0x199F4, 0x19A04)):
        add(name, start, end)
    add('leaf drift steps', 0x19C84, 0x19CA4, 2, signed=True)
    add('leaf starting X', 0x19CA4, 0x19CC4, 2)
    add('leaf starting Y', 0x19CC4, 0x19CE4, 2)
    add('visitor signed X steps', 0x19E68, 0x19E70, 2, 4, True)
    add('visitor starting X', 0x19E70, 0x19E78, 2, 4)
    add('visitor endpoint X', 0x19E78, 0x19E80, 2, 4)
    add('visitor Y', 0x19E80, 0x19E88, 2, 4)
    add('visitor left frame pointers', 0x19E88, 0x19EB0, 4, 1, symbolic=True)
    add('visitor right frame pointers', 0x19EB0, 0x19ED8, 4, 1, symbolic=True)
    require(len(result) == 42 and sum(r['end']-r['start'] for r in result) == 786,
            'Unexpected ambient table population')
    for _, start, _, end in SPANS:
        included = [r for r in result if start <= r['start'] < end]
        require(included[0]['start'] == start and included[-1]['end'] == end
                and all(a['end'] == b['start'] for a, b in zip(included, included[1:])),
                'Ambient regions do not cover a span exactly')
    return result


def configured_labels():
    result, addresses = {}, {}
    for path in [PROJECT/'disassembly/ikplus.cnf', *sorted((PROJECT/'disassembly/annotations').glob('*.cnf'))]:
        for line in path.read_text().splitlines():
            match = re.fullmatch(r'(?:LABEL|SYMBOL)\s+(\w+)\s+\$([0-9a-fA-F]+)', line)
            if match:
                name, address = match[1], int(match[2], 16)
                require(name not in result and address not in addresses, 'Maintained label collision')
                result[name], addresses[address] = address, name
    for name, start, following, end in SPANS:
        require(result.get(name) == start and result.get(following) == end,
                'Ambient data boundaries differ from maintained labels')
    return result


def labels_in(text):
    found, position = [], 0
    for line in text.splitlines(keepends=True):
        match = LABEL.fullmatch(line.rstrip('\r\n'))
        if match:
            found.append((match[1], position, position+len(line)))
        position += len(line)
    return found


def source_bounds(text, span):
    name, _, following, end_address = span
    found = labels_in(text)
    first = [r for r in found if r[0] == name]
    last = [r for r in found if r[0] == following]
    require(len(first) == len(last) == 1 and first[0][1] < last[0][1],
            f'Missing/duplicate/out-of-order ambient boundaries {name}/{following}')
    for line in text[last[0][2]:].splitlines():
        body, separator, comment = line.partition(';')
        if not body.strip() or LABEL.fullmatch(line):
            continue
        address = ADDRESS.match(comment) if separator else None
        require(address is not None and int(address[1], 16) == end_address,
                f'{following} does not mark ${end_address:05X}')
        break
    else:
        raise ValueError(f'Missing addressed row after {following}')
    return first[0][1], last[0][1]


def row_note(address, data, region):
    width = region['width']
    if not data or len(data) % width or len(data)//width > region['per_row']:
        return None
    if not (region['start'] <= address < address+len(data) <= region['end']):
        return None
    if (address-region['start']) % width:
        return None
    first, last = (address-region['start'])//width, (address+len(data)-region['start'])//width-1
    extent = f'entry {first}' if first == last else f'entries {first}..{last}'
    return f"{address:05x}: ambient: {region['name']}; {extent}"


def read_segment(segment, span, image, labels, table_regions, newline):
    _, start, _, end = span
    expected = {name: address for name, address in labels.items() if start <= address < end}
    data, markers, seen = bytearray(), [], []
    for line in segment.splitlines(keepends=True):
        address = start+len(data)
        plain = line.rstrip('\r\n')
        label = LABEL.fullmatch(plain)
        if label:
            require(label[1] in expected and expected[label[1]] == address,
                    f'Unknown/misplaced ambient label {label[1]} at ${address:05X}')
            seen.append(label[1])
            markers.append((address, line))
            continue
        body, separator, comment = plain.partition(';')
        if not body.strip():
            markers.append((address, line))
            continue
        if '"' in body:
            # IRA guesses that these sixteen printable coordinate bytes
            # are text. Accept only its fully backed, exact fish-Y form.
            literal = re.fullmatch(r'[ \t]*DC\.B[ \t]+"([\x20-\x21\x23-\x7e]*)"[ \t]*', body, re.IGNORECASE)
            require(address == 0x199E4 and not separator and literal is not None,
                    f'Unexpected ambient string at ${address:05X}')
            require(len(markers) >= 2 and all(a == address for a, _ in markers[-2:]),
                    'Fish-Y string lacks its two preceding evidence comments')
            header, numeric = (text.strip() for _, text in markers[-2:])
            require(re.fullmatch(r';[ \t]*199e4', header, re.IGNORECASE) is not None,
                    'Fish-Y string lacks its exact standalone address')
            raw = re.fullmatch(r';[ \t]*DC\.B[ \t]+(.+)', numeric, re.IGNORECASE)
            require(raw is not None, 'Fish-Y string lacks its numeric byte comment')
            values = [number(token) for token in raw[1].split(',')]
            require(len(values) == 16 and all(0 <= value <= 255 for value in values),
                    'Invalid Fish-Y numeric byte comment')
            emitted = literal[1].encode('ascii')
            require(emitted == bytes(values) == image[address-ORIGIN:address-ORIGIN+16],
                    'Fish-Y string/comment bytes differ from reference')
            data.extend(emitted)
            continue
        match = DIRECTIVE.fullmatch(body.strip())
        require(match is not None, f'Unexpected ambient content at ${address:05X}: {body.strip()!r}')
        annotated = ADDRESS.match(comment) if separator else None
        require(annotated is not None and int(annotated[1], 16) == address,
                f'Missing or incorrect ambient row address at ${address:05X}')
        operation, size, operands = match.groups()
        width = {'B': 1, 'W': 2, 'L': 4}[size.upper()]
        region = next((r for r in table_regions if r['start'] <= address < r['end']), None)
        require(region is not None, 'Ambient row has no declared table region')
        if operation.upper() == 'DS':
            count = number(operands)
            require(0 < count*width <= end-address, 'DS span exceeds ambient region')
            emitted = bytes(count*width)
        else:
            values = []
            for token in operands.split(','):
                token = token.strip()
                if region['symbolic'] and width == 4 and token in labels:
                    value = labels[token]
                else:
                    value = number(token)
                require(-(1 << (8*width-1)) <= value < (1 << (8*width)), 'Out-of-range ambient literal')
                values.append((value & ((1 << (8*width))-1)).to_bytes(width, 'big'))
            emitted = b''.join(values)
            require(emitted and address+len(emitted) <= end, 'DC row crosses ambient span end')
        require(emitted == image[address-ORIGIN:address-ORIGIN+len(emitted)],
                f'Ambient source bytes differ from reference at ${address:05X}')
        if comment != row_note(address, emitted, region):
            indent = re.match(r'[ \t]*', plain)[0]
            markers.append((address, indent+';'+comment+newline))
        data.extend(emitted)
    require(bytes(data) == image[start-ORIGIN:end-ORIGIN], 'Incomplete ambient span')
    require(seen == [name for name, _ in sorted(expected.items(), key=lambda pair: pair[1])],
            'Missing/repeated/out-of-order ambient labels')
    return bytes(data), markers


def render(span, image, table_regions, markers, newline, labels):
    _, start, _, end = span
    retained = {}
    for address, line in markers:
        retained.setdefault(address, []).append(line)
    cuts = sorted(retained)
    names_at = {address: name for name, address in labels.items()}
    output = []
    for region in table_regions:
        if not start <= region['start'] < end:
            continue
        address, width = region['start'], region['width']
        while address < region['end']:
            output.extend(retained.pop(address, []))
            stop = min(region['end'], address+width*region['per_row'])
            stop = min((cut for cut in cuts if address < cut < stop), default=stop)
            require((stop-address) % width == 0, 'An annotation splits an ambient scalar')
            chunk = image[address-ORIGIN:stop-ORIGIN]
            values = [int.from_bytes(chunk[i:i+width], 'big', signed=region['signed'])
                      for i in range(0, len(chunk), width)]
            if region['symbolic']:
                require(all(value in names_at for value in values), 'An ambient pointer lacks a maintained source label')
                operands = ','.join(names_at[value] for value in values)
            else:
                operands = ','.join(str(value) if region['signed'] else f'${value:0{width*2}X}' for value in values)
            note = row_note(address, chunk, region)
            require(note is not None, 'Invalid canonical ambient row')
            size = {1: 'B', 2: 'W', 4: 'L'}[width]
            output.append(f"\tDC.{size}\t{operands}\t;{note}{newline}")
            address = stop
    output.extend(retained.pop(end, []))
    require(not retained, 'An ambient annotation was not emitted')
    return ''.join(output)


def format_source(source, image, labels):
    require(len(image) == IMAGE_SIZE and hashlib.sha256(image).hexdigest() == IMAGE_SHA256,
            'Original image is not the pinned reconstruction')
    if '\r' in source:
        rest = source.replace('\r\n', '')
        require('\r' not in rest and '\n' not in rest, 'Mixed/unsupported source line endings')
        newline = '\r\n'
    else:
        newline = '\n'
    table_regions, changes = regions(), []
    for span in SPANS:
        start, end = source_bounds(source, span)
        data, markers = read_segment(source[start:end], span, image, labels, table_regions, newline)
        replacement = render(span, image, table_regions, markers, newline, labels)
        after_data, after_markers = read_segment(replacement, span, image, labels, table_regions, newline)
        require((after_data, after_markers) == (data, markers), 'Formatting changed ambient bytes or annotations')
        require(render(span, image, table_regions, after_markers, newline, labels) == replacement,
                'Ambient formatting is not idempotent')
        changes.append((start, end, replacement))
    require(all(a[1] <= b[0] for a, b in zip(changes, changes[1:])), 'Ambient source spans overlap')
    result = source
    for start, end, replacement in reversed(changes):
        result = result[:start]+replacement+result[end:]
    require([n for n, _, _ in labels_in(result)] == [n for n, _, _ in labels_in(source)],
            'Formatting changed source labels')
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('--original', required=True, type=Path)
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    source = args.source.read_bytes().decode('utf-8')
    formatted = format_source(source, args.original.read_bytes(), configured_labels())
    if args.check:
        require(formatted == source, 'Ambient tables are not in canonical byte/word format')
    elif formatted != source:
        args.source.write_bytes(formatted.encode('utf-8'))
    print(json.dumps({'status': 'verified' if args.check else 'unchanged' if formatted == source else 'formatted',
                      'spans': len(SPANS), 'regions': len(regions()), 'data_bytes': 786,
                      'symbolic_pointers': 20}))


if __name__ == '__main__':
    main()
