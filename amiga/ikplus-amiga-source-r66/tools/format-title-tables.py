#!/usr/bin/env python3
"""Format verified title history, replica, palette and help-stream tables.

SOURCE --original IMAGE [--check]. Twelve literal-data spans are pinned to
all bytes of the original image. In-span labels must match maintained CNFs.
Every label, banner, comment and original inline comment keeps its byte
offset. Unknown expressions, labels, instructions or bytes fail before the
single final write. Runtime history pointers stay numeric because they are
outside the loaded image; full assembly verifies their unchanged values.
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
    ('TitleLargeHistoryPointers',0x26EE,'DrawTitleFighterReplicas',0x280A),
    ('TitleBlackPalette',0x2A1A,'ResetTitleStageState',0x2A7A),
    ('TitleParticleAccentPalette',0x4E36,'TitleStageFadeParticleAccent',0x4E56),
    ('TitleParticleBlackTarget',0x4E6A,'TitleStageFadeParticlesToBlack',0x4E8A),
    ('TitleLogoPalette1',0x4F02,'TitleStageFadeLogoPalette1',0x4F22),
    ('TitleLogoPalette2',0x4F32,'TitleStageFadeLogoPalette2',0x4F52),
    ('TitleLogoPalette3',0x4F62,'TitleStageFadeLogoPalette3',0x4F82),
    ('TitlePreviewReadyPalette',0x4F92,'TitleStageRevealFighterPreview',0x4FB2),
    ('TitleRedCreditPalette',0x4FE2,'TitleStageFadeCreditsRed',0x5002),
    ('TitleHiddenCreditPalette',0x5012,'TitleStageHideCredits',0x5032),
    ('TitleIsolatedCreditPalette',0x5042,'TitleStageIsolateCredits',0x5062),
    ('TitleHelpColorLeadIn',0x578C,'TitleStageAnimateHelpColors',0x58E0),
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
    result=[]
    def add(name,start,end,width,per_row=8,signed=False,help_stream=False):
        result.append({'name':name,'start':start,'end':end,'width':width,
                       'per_row':per_row,'signed':signed,'help_stream':help_stream})
    add('large history pointers',0x26EE,0x272E,4,1)
    add('small history pointers',0x272E,0x276E,4,1)
    add('replica phases',0x276E,0x2784,1,11,True)
    add('phase padding',0x2784,0x2785,1,1)
    add('mirror flags',0x2785,0x279B,1,11)
    add('replica heights',0x279B,0x27B1,1,11,True)
    add('height padding',0x27B1,0x27B2,1,1)
    add('replica destinations',0x27B2,0x280A,4,1)
    add('black palette',0x2A1A,0x2A3A,2,4)
    add('particle base palette',0x2A3A,0x2A5A,2,4)
    add('current palette',0x2A5A,0x2A7A,2,4)
    for name,start,end in (
        ('particle accent palette',0x4E36,0x4E56),('particle black target',0x4E6A,0x4E8A),
        ('logo palette 1',0x4F02,0x4F22),('logo palette 2',0x4F32,0x4F52),
        ('logo palette 3',0x4F62,0x4F82),('preview-ready palette',0x4F92,0x4FB2),
        ('red credit palette',0x4FE2,0x5002),('hidden credit palette',0x5012,0x5032),
        ('isolated credit palette',0x5042,0x5062)):
        add(name,start,end,2,4)
    add('help lead-in',0x578C,0x579C,2,4)
    add('help stream',0x579C,0x58E0,2,1,help_stream=True)
    require(len(result)==22 and sum(r['end']-r['start'] for r in result)==1008,
            'Unexpected title-table population')
    for _,start,_,end in SPANS:
        included=[r for r in result if start<=r['start']<end]
        require(included[0]['start']==start and included[-1]['end']==end and
                all(a['end']==b['start'] for a,b in zip(included,included[1:])),
                'Title regions do not cover a span exactly')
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
                'Title data boundaries differ from maintained labels')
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
            f'Missing/duplicate/out-of-order title boundaries {name}/{following}')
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
    if region['help_stream']:
        require(len(data)==2, 'A help stream row must contain one word')
        word=int.from_bytes(data,'big')
        return f"{address:05x}: title: help word {first}; low12=${word&4095:03X}; high4={word>>12}"
    extent = f'entry {first}' if first == last else f'entries {first}..{last}'
    return f"{address:05x}: title: {region['name']}; {extent}"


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
                    f'Unknown/misplaced title label {label[1]} at ${address:05X}')
            seen.append(label[1])
            markers.append((address, line))
            continue
        body, separator, comment = plain.partition(';')
        if not body.strip():
            markers.append((address, line))
            continue
        match = DIRECTIVE.fullmatch(body.strip())
        require(match is not None, f'Unexpected title content at ${address:05X}: {body.strip()!r}')
        annotated = ADDRESS.match(comment) if separator else None
        require(annotated is not None and int(annotated[1], 16) == address,
                f'Missing or incorrect title row address at ${address:05X}')
        operation, size, operands = match.groups()
        width = {'B': 1, 'W': 2, 'L': 4}[size.upper()]
        region = next((r for r in table_regions if r['start'] <= address < r['end']), None)
        require(region is not None, 'Title row has no declared table region')
        if operation.upper() == 'DS':
            count = number(operands)
            require(0 < count*width <= end-address, 'DS span exceeds title region')
            emitted = bytes(count*width)
        else:
            values = []
            for token in operands.split(','):
                token = token.strip()
                value = number(token)
                require(-(1 << (8*width-1)) <= value < (1 << (8*width)), 'Out-of-range title literal')
                values.append((value & ((1 << (8*width))-1)).to_bytes(width, 'big'))
            emitted = b''.join(values)
            require(emitted and address+len(emitted) <= end, 'DC row crosses title span end')
        require(emitted == image[address-ORIGIN:address-ORIGIN+len(emitted)],
                f'Title source bytes differ from reference at ${address:05X}')
        if comment != row_note(address, emitted, region):
            indent = re.match(r'[ \t]*', plain)[0]
            markers.append((address, indent+';'+comment+newline))
        data.extend(emitted)
    require(bytes(data) == image[start-ORIGIN:end-ORIGIN], 'Incomplete title span')
    require(seen == [name for name, _ in sorted(expected.items(), key=lambda pair: pair[1])],
            'Missing/repeated/out-of-order title labels')
    return bytes(data), markers


def render(span, image, table_regions, markers, newline, labels):
    _, start, _, end = span
    retained = {}
    for address, line in markers:
        retained.setdefault(address, []).append(line)
    cuts = sorted(retained)
    output = []
    for region in table_regions:
        if not start <= region['start'] < end:
            continue
        address, width = region['start'], region['width']
        while address < region['end']:
            output.extend(retained.pop(address, []))
            stop = min(region['end'], address+width*region['per_row'])
            stop = min((cut for cut in cuts if address < cut < stop), default=stop)
            require((stop-address) % width == 0, 'An annotation splits a title scalar')
            chunk = image[address-ORIGIN:stop-ORIGIN]
            values = [int.from_bytes(chunk[i:i+width], 'big', signed=region['signed'])
                      for i in range(0, len(chunk), width)]
            operands = ','.join(str(value) if region['signed'] else f'${value:0{width*2}X}' for value in values)
            note = row_note(address, chunk, region)
            require(note is not None, 'Invalid canonical title row')
            size = {1: 'B', 2: 'W', 4: 'L'}[width]
            output.append(f"\tDC.{size}\t{operands}\t;{note}{newline}")
            address = stop
    output.extend(retained.pop(end, []))
    require(not retained, 'A title annotation was not emitted')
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
        require((after_data, after_markers) == (data, markers), 'Formatting changed title bytes or annotations')
        require(render(span, image, table_regions, after_markers, newline, labels) == replacement,
                'Title formatting is not idempotent')
        changes.append((start, end, replacement))
    require(all(a[1] <= b[0] for a, b in zip(changes, changes[1:])), 'Title source spans overlap')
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
        require(formatted == source, 'Title tables are not in canonical byte/word format')
    elif formatted != source:
        args.source.write_bytes(formatted.encode('utf-8'))
    print(json.dumps({'status': 'verified' if args.check else 'unchanged' if formatted == source else 'formatted',
                      'spans': len(SPANS), 'regions': len(regions()), 'data_bytes': 1008,
                      'runtime_history_pointers': 32, 'help_stream_words': 162}))


if __name__ == '__main__':
    main()
