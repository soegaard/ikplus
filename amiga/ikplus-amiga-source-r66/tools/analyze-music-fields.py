#!/usr/bin/env python3
"""Audit numeric music-voice displacements and their readable field names.

The catalog is invariant under the supported numeric-to-symbolic rewrite.
--check is read-only; otherwise only docs/music-fields.json is written.
An optional --listing checks every offset equate against vasm's symbols.
"""
from __future__ import annotations

import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
import re
import runpy

from equate_layout import format_equate

PROJECT = Path(__file__).resolve().parents[1]
ORIGIN = 0x600
IMAGE_SIZE = 362496
IMAGE_SHA256 = '009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d'
R6_CATALOG_SHA256 = 'afceef0245bd99c45df0125379e67570ed7c0cbe6c70922cacc435346e49035f'
LAYOUT_SHA256 = '84fd6aff030f760e3341fb3a8d8854451fee369ae35db9138a0530646494ab5f'
REGIONS = ((0xD284, 0xD4C2), (0xD4CA, 0xD4EE), (0xD51A, 0xD5D2))
BEGIN = '; BEGIN MUSIC VOICE FIELD EQUATES'
END = '; END MUSIC VOICE FIELD EQUATES'
LEGACY_BEGIN = '; BEGIN R17 MUSIC VOICE FIELD EQUATES'
LEGACY_END = '; END R17 MUSIC VOICE FIELD EQUATES'
FIELDS = (
    (0, 2, 'MusicVoiceBypassWord', 'bypass_word'),
    (2, 2, 'MusicVoiceRemainingDuration', 'remaining_duration'),
    (4, 2, 'MusicVoiceSampleModePhase', 'sample_mode_phase'),
    (6, 2, 'MusicVoiceCurrentPeriod', 'current_period'),
    (8, 2, 'MusicVoiceSlideMode', 'period_slide_mode'),
    (10, 2, 'MusicVoiceSlideStep', 'period_slide_step'),
    (12, 2, 'MusicVoiceSlideLimit', 'period_slide_limit'),
    (14, 2, 'MusicVoiceSlideDelay', 'period_slide_delay'),
    (16, 2, 'MusicVoiceModulationPhase', 'pitch_modulation_phase'),
    (18, 4, 'MusicVoiceEnvelopeCursor', 'envelope_cursor'),
    (22, 4, 'MusicVoiceEventCursor', 'event_cursor'),
    (26, 4, 'MusicVoiceNextPatternCursor', 'next_pattern_cursor'),
    (30, 4, 'MusicVoicePatternListRestart', 'pattern_list_restart'),
    (34, 4, 'MusicVoiceEnvelopeStart', 'envelope_start'),
    (38, 4, 'MusicVoiceAttackSampleAddress', 'attack_sample_address'),
    (42, 2, 'MusicVoiceAttackLengthWords', 'attack_length_words'),
    (44, 4, 'MusicVoiceLoopSampleAddress', 'loop_sample_address'),
    (48, 2, 'MusicVoiceLoopLengthWords', 'loop_length_words'),
    (50, 2, 'MusicVoiceModulationCountdown', 'modulation_countdown'),
    (52, 2, 'MusicVoiceModulationReload', 'modulation_reload'),
    (54, 2, 'MusicVoiceModulationAddStep', 'modulation_add_step'),
    (56, 2, 'MusicVoiceModulationSubtractStep', 'modulation_subtract_step'),
    (58, 2, 'MusicVoiceUnresolved58', 'unread_parameter_word'),
    (60, 2, 'MusicVoiceUnresolved60', 'copied_parameter_word'),
)
CONSTANTS = {name: offset for offset, _, name, _ in FIELDS}
CONSTANTS['MusicVoiceSize'] = 62
EXPRESSIONS = {offset: name for offset, _, name, _ in FIELDS}
EXPRESSIONS[46] = 'MusicVoiceLoopSampleAddress+2'
EXPRESSIONS[62] = 'MusicVoiceSize'
ROW = re.compile(
    r'(?P<prefix>[ \t]*(?P<mnemonic>[A-Za-z][A-Za-z0-9]*(?:\.[A-Za-z])?)[ \t]+)'
    r'(?P<operand>[^;\r\n]*?)(?P<spacing>[ \t]*)'
    r'(?P<comment>;(?P<address>[0-9a-fA-F]{5,6}):[ \t]*'
    r'(?P<encoded>[0-9a-fA-F]+)(?:[ \t]*(?:;[^\r\n]*)?))(?P<newline>\r?\n)?')
DISPLACEMENT = re.compile(r'\(([^,()]+),[ \t]*A0\)', re.I)
ORG = re.compile(r'[ \t]*ORG[ \t]+\$0*600[ \t]*(?:;[^\r\n]*)?', re.I)

# Each affected source instruction is pinned in addition to the full numeric
# instruction census. Operand spelling is accepted only after resolving the
# A0 field expressions back to these original displacements.
TARGETS = (
    (0xD312, 'CMPI.W', '0c6800000002', '#$0000,(2,A0)'),
    (0xD31C, 'CMPI.W', '0c6800010002', '#$0001,(2,A0)'),
    (0xD326, 'CMPI.W', '0c6800030004', '#$0003,(4,A0)'),
    (0xD330, 'SUBQ.W', '53680002', '#1,(2,A0)'),
    (0xD33A, 'MOVE.W', '34280006', '(6,A0),D2'),
    (0xD33E, 'TST.W', '4a680008', '(8,A0)'),
    (0xD346, 'TST.W', '4a68000e', '(14,A0)'),
    (0xD34E, 'SUBQ.W', '5368000e', '#1,(14,A0)'),
    (0xD35C, 'MOVE.W', '3628000a', '(10,A0),D3'),
    (0xD360, 'MOVE.W', '3828000c', '(12,A0),D4'),
    (0xD364, 'CMPI.W', '0c6800010008', '#$0001,(8,A0)'),
    (0xD384, 'CLR.W', '42680008', '(8,A0)'),
    (0xD388, 'TST.W', '4a680010', '(16,A0)'),
    (0xD390, 'TST.W', '4a680032', '(50,A0)'),
    (0xD398, 'SUBQ.W', '53680032', '#1,(50,A0)'),
    (0xD3A0, 'MOVE.W', '316800340032', '(52,A0),(50,A0)'),
    (0xD3AC, 'CMPI.W', '0c6800030010', '#$0003,(16,A0)'),
    (0xD3B6, 'MOVE.W', '36280038', '(56,A0),D3'),
    (0xD3BC, 'ADDQ.W', '52680010', '#1,(16,A0)'),
    (0xD3C4, 'MOVE.W', '36280036', '(54,A0),D3'),
    (0xD3CA, 'ADDQ.W', '52680010', '#1,(16,A0)'),
    (0xD3CE, 'CMPI.W', '0c6800050010', '#$0005,(16,A0)'),
    (0xD3D8, 'MOVE.W', '317c00010010', '#$0001,(16,A0)'),
    (0xD3E8, 'MOVE.W', '31420006', 'D2,(6,A0)'),
    (0xD3F0, 'MOVEA.L', '22680012', '(18,A0),A1'),
    (0xD412, 'MOVE.L', '21490012', 'A1,(18,A0)'),
    (0xD418, 'MOVE.W', '317c00030004', '#$0003,(4,A0)'),
    (0xD41E, 'MOVE.L', '24a80026', '(38,A0),(A2)'),
    (0xD422, 'MOVE.W', '3568002a0004', '(42,A0),(4,A2)'),
    (0xD430, 'MOVE.L', '24a8002c', '(44,A0),(A2)'),
    (0xD434, 'MOVE.W', '356800300004', '(48,A0),(4,A2)'),
    (0xD43A, 'SUBQ.W', '53680002', '#1,(2,A0)'),
    (0xD43E, 'MOVE.W', '317c00010004', '#$0001,(4,A0)'),
    (0xD448, 'MOVEA.L', '22680016', '(22,A0),A1'),
    (0xD456, 'MOVE.W', '31400006', 'D0,(6,A0)'),
    (0xD45E, 'MOVE.W', '31590002', '(A1)+,(2,A0)'),
    (0xD462, 'SUBQ.W', '53680002', '#1,(2,A0)'),
    (0xD466, 'MOVE.L', '21490016', 'A1,(22,A0)'),
    (0xD46A, 'MOVE.L', '216800220012', '(34,A0),(18,A0)'),
    (0xD470, 'MOVE.W', '3168003e003c', '(62,A0),(60,A0)'),
    (0xD476, 'TST.W', '4a680010', '(16,A0)'),
    (0xD47E, 'MOVE.W', '317c00010010', '#$0001,(16,A0)'),
    (0xD484, 'CMPI.W', '0c6800000004', '#$0000,(4,A0)'),
    (0xD49A, 'MOVE.W', '31590002', '(A1)+,(2,A0)'),
    (0xD49E, 'SUBQ.W', '53680002', '#1,(2,A0)'),
    (0xD4A2, 'MOVE.L', '21490016', 'A1,(22,A0)'),
    (0xD4A6, 'MOVE.L', '216800220012', '(34,A0),(18,A0)'),
    (0xD4AC, 'MOVE.W', '3168003e003c', '(62,A0),(60,A0)'),
    (0xD4B8, 'MOVE.L', '217c0000d4c20012', '#$0000d4c2,(18,A0)'),
    (0xD4CA, 'CMPI.W', '0c6800000004', '#$0000,(4,A0)'),
    (0xD4DA, 'SUBQ.W', '53680002', '#1,(2,A0)'),
    (0xD540, 'MOVE.W', '315b0004', '(A3)+,(4,A0)'),
    (0xD550, 'MOVE.W', '315b0004', '(A3)+,(4,A0)'),
    (0xD554, 'MOVE.L', '215b0026', '(A3)+,(38,A0)'),
    (0xD558, 'MOVE.L', '215b002a', '(A3)+,(42,A0)'),
    (0xD55C, 'MOVE.L', '2153002e', '(A3),(46,A0)'),
    (0xD566, 'MOVEA.L', '2268001a', '(26,A0),A1'),
    (0xD574, 'ADDQ.L', '58a8001a', '#4,(26,A0)'),
    (0xD580, 'MOVE.L', '21590022', '(A1)+,(34,A0)'),
    (0xD588, 'MOVE.L', '21590008', '(A1)+,(8,A0)'),
    (0xD58C, 'MOVE.L', '2159000c', '(A1)+,(12,A0)'),
    (0xD594, 'MOVE.W', '317c00010010', '#$0001,(16,A0)'),
    (0xD59A, 'MOVE.L', '21590032', '(A1)+,(50,A0)'),
    (0xD59E, 'MOVE.L', '21590036', '(A1)+,(54,A0)'),
    (0xD5A2, 'MOVE.L', '2159003a', '(A1)+,(58,A0)'),
    (0xD5AA, 'CLR.W', '42680008', '(8,A0)'),
    (0xD5B2, 'CLR.W', '42680010', '(16,A0)'),
    (0xD5BC, 'MOVE.L', '2168001e001a', '(30,A0),(26,A0)'),
    (0xD5C2, 'MOVEA.L', '2268001a', '(26,A0),A1'),
    (0xD5C6, 'ADDQ.L', '58a8001a', '#4,(26,A0)'),
)


def require(condition, message):
    if not condition:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def compact(text):
    return re.sub(r'\s+', '', text).upper()


def expression_value(expression, equates):
    token = re.sub(r'\s+', '', expression)
    if re.fullmatch(r'\$[0-9a-fA-F]+', token):
        return int(token[1:], 16)
    if re.fullmatch(r'[0-9]+', token):
        return int(token)
    match = re.fullmatch(r'([A-Za-z_]\w*)(?:\+(2))?', token)
    require(match is not None and match[1] in equates,
            f'Unsupported or undefined music field expression: {expression!r}')
    value = equates[match[1]] + (2 if match[2] else 0)
    require(token == EXPRESSIONS.get(value), 'Unsupported music field alias')
    return value


def equate_block(source):
    """Validate an existing block; never discard user comments or whitespace."""
    lines = source.splitlines(keepends=True)
    starts = [i for i, line in enumerate(lines) if line.strip() in (BEGIN, LEGACY_BEGIN)]
    ends = [i for i, line in enumerate(lines) if line.strip() in (END, LEGACY_END)]
    orgs = [i for i, line in enumerate(lines) if ORG.fullmatch(line.rstrip('\r\n'))]
    require(len(orgs) == 1, 'Expected exactly one ORG $600 source anchor')
    require((not starts and not ends) or len(starts) == len(ends) == 1,
            'Missing or duplicate music equate-block markers')
    found = {}
    bounds = None
    if starts:
        lo, hi = starts[0], ends[0]
        require((lines[lo].strip(), lines[hi].strip()) in
                ((BEGIN, END), (LEGACY_BEGIN, LEGACY_END)),
                'Mixed music equate-block marker versions')
        require(lo < hi < orgs[0], 'Music equates must precede ORG $600')
        bounds = (lo, hi)
        for line in lines[lo+1:hi]:
            code = line.partition(';')[0].strip()
            if not code:
                continue
            match = re.fullmatch(r'([A-Za-z_]\w*)\s+EQU\s+\$([0-9a-fA-F]+)', code, re.I)
            require(match is not None, 'Unexpected statement in music equate block')
            name, value = match[1], int(match[2], 16)
            require(name in CONSTANTS and name not in found and CONSTANTS[name] == value,
                    f'Missing, duplicate or changed music equate: {name}')
            found[name] = value
        require(found == CONSTANTS, 'Incomplete music equate block')
    reserved = {name.casefold() for name in CONSTANTS}
    for i, line in enumerate(lines):
        if bounds and bounds[0] <= i <= bounds[1]:
            continue
        # A symbol in the label position can be redefined with SET, FEQU, RS,
        # or a bare label as well as EQU/=/colon. Reject the reserved leading
        # identifier itself instead of trying to enumerate every directive.
        leading = re.match(r'\s*([A-Za-z_]\w*)', line.partition(';')[0])
        require(leading is None or leading[1].casefold() not in reserved,
                'Music field constant used as a leading identifier outside its generated block')
    return found, bounds, orgs[0]


def canonical_block(newline):
    lines = [BEGIN,
             '; Byte offsets from A0 in StepMusicChannel; these are not runtime addresses.',
             '; Longword copies can span fields. +62 reads beyond this 62-byte record.',
             '; +58/+60 retain unresolved meaning; symbols do not establish an audible effect.']
    for offset, width, name, _ in FIELDS:
        suffix = '; purpose unresolved' if offset in (58, 60) else f'; {width}-byte field'
        lines.append(format_equate(name, f'${offset:04X}', suffix))
    lines += [format_equate('MusicVoiceSize', '$003E',
                           '; record stride; the +62 read is outside this record'), END]
    return newline.join(lines) + newline


def analyze(image, source):
    require(len(image) == IMAGE_SIZE and sha(image) == IMAGE_SHA256, 'Unexpected reference image')
    old = json.loads((PROJECT/'docs/music-data.json').read_text())
    require(sha(json.dumps(old, sort_keys=True, separators=(',', ':')).encode()) == R6_CATALOG_SHA256,
            'Retained R6 music catalog changed')
    require([(f['offset'], f['width_bytes'], f['field']) for f in old['state_layout']] ==
            [(offset, width, field) for offset, width, _, field in FIELDS], 'Voice-field layout changed')
    equates, _, _ = equate_block(source)
    rows, source_matches = {}, {}
    for line in source.splitlines(keepends=True):
        match = ROW.fullmatch(line)
        if not match:
            continue
        address = int(match['address'], 16)
        if not any(lo <= address < hi for lo, hi in REGIONS):
            continue
        require(address not in rows, 'Duplicate music instruction address')
        raw = bytes.fromhex(match['encoded'])
        require(raw == image[address-ORIGIN:address-ORIGIN+len(raw)], 'Music opcode comment changed')
        rows[address] = {'address': address, 'mnemonic': match['mnemonic'].upper(), 'bytes': raw.hex()}
        source_matches[address] = match
    census = [[a, r['mnemonic'], r['bytes']] for a, r in sorted(rows.items())]
    require(len(census) == 184 and sha(json.dumps(census, separators=(',', ':')).encode()) == LAYOUT_SHA256,
            'Music instruction census changed or a row is missing/malformed')
    for lo, hi in REGIONS:
        pc = lo
        while pc < hi:
            require(pc in rows, f'Missing music instruction at ${pc:05X}')
            pc += len(rows[pc]['bytes']) // 2
        require(pc == hi, 'Music instruction crosses data boundary')
    decode = runpy.run_path(str(PROJECT/'tools/analyze-unresolved-scenery-state.py'))['explicit_operands']
    accesses, all_body_operands = [], []
    target_map = {a: (mnemonic, encoded, operands) for a, mnemonic, encoded, operands in TARGETS}
    for address, row in sorted(rows.items()):
        decoded = decode(row)
        if address < 0xD308:
            continue
        all_body_operands.extend((address, ea) for ea in decoded)
        op = int(row['bytes'][:4], 16)
        base = row['mnemonic'].split('.')[0]
        require(not any(ea['mode'] == 1 and ea['register'] == 0 and ea['access'] in ('write', 'read_write')
                        for ea in decoded), 'Body writes address register A0')
        require(not any(ea['register'] == 0 and ea['kind'] in ('predecrement', 'postincrement')
                        for ea in decoded), 'Body changes A0 through auto-indexing')
        require(not (base in ('LEA', 'ADDA', 'SUBA') and (op >> 9) & 7 == 0),
                'Body changes A0 through an address-register instruction')
        require(base not in ('JSR', 'BSR', 'MOVEM', 'EXG', 'LINK', 'UNLK'),
                'Unreviewed body call or multi-register change')
        relevant = [ea for ea in decoded if ea['kind'] == 'displacement' and ea['register'] == 0]
        if not relevant:
            continue
        require(address in target_map, 'An A0-displacement instruction lacks a pinned rewrite')
        mnemonic, encoded, original_operand = target_map[address]
        require(row['mnemonic'] == mnemonic and row['bytes'] == encoded, 'Pinned music instruction changed')
        match = source_matches[address]
        parsed = []
        def restore(m):
            value = expression_value(m[1], equates)
            parsed.append(value)
            return f'({value},A0)'
        restored = DISPLACEMENT.sub(restore, match['operand'])
        require(compact(restored) == compact(original_operand),
                f'Original operand value/register changed at ${address:05X}')
        require(parsed == [ea['displacement'] for ea in relevant], 'Text and opcode displacement order differ')
        for index, ea in enumerate(relevant):
            offset, width = ea['displacement'], ea['width']
            require(offset in EXPRESSIONS and width in (2, 4), 'Unrecognized voice-field span')
            overlaps = [{'name': name, 'offset': start, 'width': size}
                        for start, size, name, _ in FIELDS if start < offset+width and offset < start+size]
            accesses.append({'address': address, 'operand_index_within_a0_displacements': index,
                             'mnemonic': mnemonic, 'bytes': encoded, 'offset': offset, 'width': width,
                             'access': ea['access'], 'expression': EXPRESSIONS[offset],
                             'overlapped_fields': overlaps, 'outside_record': offset >= 62})
    require(len(accesses) == 76 and {x['address'] for x in accesses} == set(target_map),
            'Expected exactly 76 displacements in 70 instructions')
    indirect = [(a, ea) for a, ea in all_body_operands if ea['register'] == 0 and ea['kind'] == 'indirect']
    require(len(indirect) == 1 and indirect[0][0] == 0xD308, 'Unexpected zero-offset indirect A0 operand')
    calls = []
    for setup, call, voice in ((0xD284, 0xD298, 0), (0xD29E, 0xD2B2, 1),
                               (0xD2B8, 0xD2CC, 2), (0xD2D2, 0xD300, 3)):
        record = 0xD5D4 + 62*voice
        require(rows[setup]['bytes'] == '41f9' + f'{record:08x}', 'Voice-base LEA changed')
        require(rows[call]['bytes'] == '4eb90000d308', 'Voice call changed')
        calls.append({'channel': voice, 'setup_address': setup, 'call_address': call, 'a0_base': record})
    command_targets = [int.from_bytes(image[a-ORIGIN:a-ORIGIN+4], 'big') for a in range(0xD4EE, 0xD51A, 4)]
    require(len(command_targets) == 11 and all(a in rows and a >= 0xD308 for a in command_targets),
            'Defined command handler escaped the pinned body')
    return {'schema_version': 1, 'version': 'R17',
            'provenance': {'origin': ORIGIN, 'image_bytes': IMAGE_SIZE, 'image_sha256': IMAGE_SHA256,
                           'retained_music_catalog_sha256': R6_CATALOG_SHA256,
                           'instruction_census_sha256': LAYOUT_SHA256},
            'summary': {'field_equates': 24, 'stride_equates': 1, 'equates_total': 25,
                        'displacement_references': 76, 'rewritten_instructions': 70,
                        'distinct_displacements': len({x['offset'] for x in accesses}),
                        'pinned_instruction_rows': len(rows), 'body_instruction_rows': 157,
                        'cross_field_accesses': sum(len(x['overlapped_fields']) > 1 for x in accesses),
                        'following_record_reads': sum(x['outside_record'] for x in accesses),
                        'new_absolute_labels': 0, 'new_instruction_bytes': 0},
            'constants': [{'name': name, 'value': value} for name, value in CONSTANTS.items()],
            'fields': [{'offset': offset, 'width': width, 'constant': name, 'retained_field_key': key}
                       for offset, width, name, key in FIELDS],
            'callers': calls, 'defined_command_targets': command_targets,
            'access_counts': dict(sorted(Counter(x['access'] for x in accesses).items())),
            'accesses': accesses, 'instruction_census': census,
            'limits': ['These equates are byte offsets, not additional runtime address labels or recovered author symbols.',
                       'The A0 contract is the four established callers and unchanged A0 within the pinned body; arbitrary external raw entry is not established.',
                       'The original indirect (A0) bypass read retains its shorter encoding rather than becoming displacement zero.',
                       'Longword accesses can span fields; offsets +58/+60 retain unresolved purpose.',
                       'The +62 word read lies outside the 62-byte record: next voice bypass or fourth-voice bootstrap.',
                       'No additional playback path, unlisted-record use or audible effect is inferred.']}


def check_listing(text):
    values = {}
    for match in re.finditer(r'^([A-Za-z_]\w*)\s+[AE]:([0-9a-fA-F]+)\s*$', text, re.M):
        if match[1] in CONSTANTS:
            require(match[1] not in values, 'Duplicate music equate in assembler symbols')
            values[match[1]] = int(match[2], 16)
    require(values == CONSTANTS, 'Assembled music field-equate values differ')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--image', type=Path, default=PROJECT/'build/reconstructed.bin')
    parser.add_argument('--source', type=Path, default=PROJECT/'source/ikplus.asm')
    parser.add_argument('--listing', type=Path)
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    try:
        result = analyze(args.image.read_bytes(), args.source.read_bytes().decode('utf-8'))
        target = PROJECT/'docs/music-fields.json'
        if args.check:
            require(json.loads(target.read_text()) == result, 'Music-field catalog differs')
        else:
            target.write_text(json.dumps(result, indent=2) + '\n')
        if args.listing:
            check_listing(args.listing.read_text())
    except (ValueError, OSError) as error:
        parser.exit(1, f'FAIL: {error}\n')
    print(json.dumps({'status': 'PASS', **result['summary'], 'assembler_equates_checked': bool(args.listing)}))


if __name__ == '__main__':
    main()
