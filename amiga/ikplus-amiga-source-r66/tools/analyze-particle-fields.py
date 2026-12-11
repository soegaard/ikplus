#!/usr/bin/env python3
"""Audit named offsets, counts and Q6 shifts in the title particle routines.

The manifest is invariant under the supported numeric-to-symbolic rewrite.
--check is read-only; otherwise only docs/particle-fields.json is written.
An optional --listing verifies the ten constants against vasm's symbols.
"""
from __future__ import annotations

import argparse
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
R11_CATALOG_SHA256 = 'c8c2be6010ed017e09236afd5cd038e54ce5fefd354757e5e906e2bd50799389'
CENSUS_SHA256 = '73699f0e90f1d9524d8b162cd11dfd3cd7d9b59ac50afdf9eb8f7038a57f1a36'
REGIONS = (
    ('InitializeTitleParticles', 0x2F1E, 0x2FBA, 54,
     'd51d03358a149b69acc92f9458d6c5214792f45480478ea633f510dbdb43f72d'),
    ('RedirectTitleLeadingParticles', 0x2FE2, 0x306C, 33,
     'f0f20a740857827291d6eaa699471da864d853fcb45c06e7059734dcdb3001b4'),
    ('StepAndDrawTitleParticles', 0x308E, 0x312C, 46,
     'f41820269dd87e4b9b98ae184a47813fded813a27bd08aa77d2e48a6e7a0bc62'),
)
BEGIN = '; BEGIN TITLE PARTICLE EQUATES'
END = '; END TITLE PARTICLE EQUATES'
LEGACY_BEGIN = '; BEGIN R18 TITLE PARTICLE EQUATES'
LEGACY_END = '; END R18 TITLE PARTICLE EQUATES'
FIELDS = (
    (0, 'TitleParticleXQ6', 'X Q6 word'),
    (2, 'TitleParticleYQ6', 'Y Q6 word'),
    (4, 'TitleParticleVelocityX', 'signed X increment word'),
    (6, 'TitleParticleVelocityY', 'signed Y increment word'),
    (8, 'TitleParticlePreviousMask', 'previous 16-bit pixel mask'),
    (10, 'TitleParticlePreviousOffset', 'previous byte displacement from $70078, used as signed word index'),
)
CONSTANT_ROWS = (
    *((name, value, 'field_offset') for value, name, _ in FIELDS),
    ('TitleParticleSize', 12, 'record_stride'),
    ('TitleParticleCount', 300, 'record_count'),
    ('TitleParticleLeadingCount', 25, 'record_count'),
    ('TitleParticleFractionBits', 6, 'fraction_bits'),
)
CONSTANTS = {name: value for name, value, _ in CONSTANT_ROWS}
ROW = re.compile(
    r'(?P<prefix>[ \t]*(?P<mnemonic>[A-Za-z][A-Za-z0-9]*(?:\.[A-Za-z])?)[ \t]+)'
    r'(?P<operand>[^;\r\n]*?)(?P<spacing>[ \t]*)'
    r'(?P<comment>;(?P<address>[0-9a-fA-F]{5,6}):[ \t]*'
    r'(?P<encoded>[0-9a-fA-F]+)(?:[ \t]*(?:;[^\r\n]*)?))(?P<newline>\r?\n)?')
ORG = re.compile(r'[ \t]*ORG[ \t]+\$0*600[ \t]*(?:;[^\r\n]*)?', re.I)

# address, mnemonic, bytes, original operands, selected original fragment,
# canonical fragment, semantic use, encoded value, register if displacement.
TARGETS = (
    (0x2F3A, 'MOVE.W', '3e3c012b', '#$012b,D7', '#$012b', '#TitleParticleCount-1', 'loop_count', 299, None),
    (0x3000, 'MOVE.W', '3e3c0018', '#$0018,D7', '#$0018', '#TitleParticleLeadingCount-1', 'loop_count', 24, None),
    (0x300E, 'MOVE.W', '337000000004', '(0,A0,D0.W),(4,A1)', '(4,A1)', '(TitleParticleVelocityX,A1)', 'field_offset', 4, 1),
    (0x3014, 'MOVE.W', '337000020006', '(2,A0,D0.W),(6,A1)', '(6,A1)', '(TitleParticleVelocityY,A1)', 'field_offset', 6, 1),
    (0x301A, 'LEA', '43e9000c', '(12,A1),A1', '(12,A1)', '(TitleParticleSize,A1)', 'record_stride', 12, 1),
    (0x302A, 'MOVE.W', '3e3c0018', '#$0018,D7', '#$0018', '#TitleParticleLeadingCount-1', 'loop_count', 24, None),
    (0x303C, 'TST.W', '4a690004', '(4,A1)', '(4,A1)', '(TitleParticleVelocityX,A1)', 'field_offset', 4, 1),
    (0x3046, 'MOVE.W', '33400004', 'D0,(4,A1)', '(4,A1)', '(TitleParticleVelocityX,A1)', 'field_offset', 4, 1),
    (0x3054, 'TST.W', '4a690006', '(6,A1)', '(6,A1)', '(TitleParticleVelocityY,A1)', 'field_offset', 6, 1),
    (0x305E, 'MOVE.W', '33400006', 'D0,(6,A1)', '(6,A1)', '(TitleParticleVelocityY,A1)', 'field_offset', 6, 1),
    (0x3062, 'LEA', '43e9000c', '(12,A1),A1', '(12,A1)', '(TitleParticleSize,A1)', 'record_stride', 12, 1),
    (0x309E, 'MOVE.W', '3e3c012b', '#$012b,D7', '#$012b', '#TitleParticleCount-1', 'loop_count', 299, None),
    (0x30B6, 'CMPI.W', '0c470113', '#$0113,D7', '#$0113', '#TitleParticleCount-TitleParticleLeadingCount', 'leading_counter_threshold', 275, None),
    (0x30FA, 'LSR.W', 'ec48', '#6,D0', '#6', '#TitleParticleFractionBits', 'q6_shift', 6, None),
    (0x310E, 'LSR.W', 'ec49', '#6,D1', '#6', '#TitleParticleFractionBits', 'q6_shift', 6, None),
    (0x311A, 'MOVE.W', '31440008', 'D4,(8,A0)', '(8,A0)', '(TitleParticlePreviousMask,A0)', 'field_offset', 8, 0),
    (0x311E, 'MOVE.W', '3141000a', 'D1,(10,A0)', '(10,A0)', '(TitleParticlePreviousOffset,A0)', 'field_offset', 10, 0),
    (0x3122, 'LEA', '41e8000c', '(12,A0),A0', '(12,A0)', '(TitleParticleSize,A0)', 'record_stride', 12, 0),
)


def require(condition, message):
    if not condition:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def compact(text):
    return re.sub(r'\s+', '', text).upper()


def check_symbol_case(operand):
    """Registers are case-insensitive; the declared assembler symbols are not."""
    reserved = {name.casefold(): name for name in CONSTANTS}
    for token in re.findall(r'[A-Za-z_]\w*', operand):
        if token.casefold() in reserved:
            require(token == reserved[token.casefold()],
                    f'Particle constant has incorrect symbol case: {token}')


def equate_block(source):
    """Validate our block and reject reserved definitions anywhere outside it."""
    lines = source.splitlines(keepends=True)
    starts = [i for i, line in enumerate(lines) if line.strip() in (BEGIN, LEGACY_BEGIN)]
    ends = [i for i, line in enumerate(lines) if line.strip() in (END, LEGACY_END)]
    orgs = [i for i, line in enumerate(lines) if ORG.fullmatch(line.rstrip('\r\n'))]
    require(len(orgs) == 1, 'Expected exactly one ORG $600 source anchor')
    require((not starts and not ends) or len(starts) == len(ends) == 1,
            'Missing or duplicate particle-equate block markers')
    found, bounds = {}, None
    if starts:
        lo, hi = starts[0], ends[0]
        require((lines[lo].strip(), lines[hi].strip()) in
                ((BEGIN, END), (LEGACY_BEGIN, LEGACY_END)),
                'Mixed particle equate-block marker versions')
        require(lo < hi < orgs[0], 'Particle equates must precede ORG $600')
        bounds = lo, hi
        for line in lines[lo+1:hi]:
            code = line.partition(';')[0].strip()
            if not code:
                continue
            match = re.fullmatch(r'([A-Za-z_]\w*)\s+EQU\s+\$([0-9a-fA-F]+)', code, re.I)
            require(match is not None, 'Unexpected statement in particle-equate block')
            name, value = match[1], int(match[2], 16)
            require(name in CONSTANTS and name not in found and CONSTANTS[name] == value,
                    f'Missing, duplicate or changed particle constant: {name}')
            found[name] = value
        require(found == CONSTANTS, 'Incomplete particle-equate block')
    reserved = {name.casefold() for name in CONSTANTS}
    for index, line in enumerate(lines):
        if bounds and bounds[0] <= index <= bounds[1]:
            continue
        leading = re.match(r'\s*([A-Za-z_]\w*)', line.partition(';')[0])
        require(leading is None or leading[1].casefold() not in reserved,
                'Reserved particle constant is a leading identifier outside its block')
    return found, bounds, orgs[0]


def canonical_block(newline):
    lines = [BEGIN,
             '; Six word fields per record. These constants are offsets/counts, not addresses.',
             '; The initializer writes sequentially with (A0)+; MOVEM.W retains its indirect form.',
             '; Count expressions describe DBF setup and the descending leading-group threshold.']
    for name, value, kind in CONSTANT_ROWS:
        lines.append(format_equate(name, f'${value:04X}', f'; {kind.replace("_", " ")}'))
    return newline.join([*lines, END]) + newline


def canonical_operand(target):
    original, old, new = target[3:6]
    require(original.count(old) == 1, 'Ambiguous pinned particle operand fragment')
    return original.replace(old, new, 1)


def rewrite_operand(operand, target):
    """Change the selected fragment only; already canonical spacing is retained."""
    check_symbol_case(operand)
    canonical = canonical_operand(target)
    if compact(operand) == compact(canonical):
        return operand
    require(compact(operand) == compact(target[3]), 'Unexpected original particle operand')
    old, new = target[4:6]
    if old.startswith('('):
        number, register = old[1:-1].split(',')
        pattern = r'\(\s*' + re.escape(number) + r'\s*,\s*' + register + r'\s*\)'
    else:
        pattern = r'#\s*' + re.escape(old[1:]) + r'\b'
    result, count = re.subn(pattern, lambda _: new, operand, flags=re.I)
    require(count == 1 and compact(result) == compact(canonical),
            'Particle operand fragment missing or repeated')
    return result


def analyze(image, source):
    require(len(image) == IMAGE_SIZE and sha(image) == IMAGE_SHA256, 'Unexpected reference image')
    old = json.loads((PROJECT/'docs/title-particle-contracts.json').read_text())
    require(sha(json.dumps(old, sort_keys=True, separators=(',', ':')).encode()) == R11_CATALOG_SHA256,
            'Retained R11 particle catalog changed')
    require(old['record_layout'] == {
        'address': 0x312C, 'end_exclusive': 0x3F3C, 'count': 300, 'stride_bytes': 12,
        'fields': [{'offset': offset, 'meaning': meaning} for offset, _, meaning in FIELDS]},
        'Retained particle field layout changed')
    require(image[0x312C-ORIGIN:0x3F3C-ORIGIN] == bytes(3600), 'Loaded record workspace changed')
    equates, _, _ = equate_block(source)
    rows, matches = {}, {}
    for line in source.splitlines(keepends=True):
        match = ROW.fullmatch(line)
        if not match:
            continue
        address = int(match['address'], 16)
        if not any(lo <= address < hi for _, lo, hi, _, _ in REGIONS):
            continue
        require(address not in rows, 'Duplicate particle instruction address')
        raw = bytes.fromhex(match['encoded'])
        require(raw == image[address-ORIGIN:address-ORIGIN+len(raw)], 'Particle opcode comment changed')
        rows[address] = {'address': address, 'mnemonic': match['mnemonic'].upper(), 'bytes': raw.hex()}
        matches[address] = match
    census = [[a, r['mnemonic'], r['bytes']] for a, r in sorted(rows.items())]
    require(len(census) == 133 and sha(json.dumps(census, separators=(',', ':')).encode()) == CENSUS_SHA256,
            'Particle instruction census changed or an instruction is missing/malformed')
    blocks = []
    for name, start, end, expected_count, digest in REGIONS:
        require(sha(image[start-ORIGIN:end-ORIGIN]) == digest, 'Particle body bytes changed')
        pc, addresses = start, []
        while pc < end:
            require(pc in rows, f'Missing particle instruction at ${pc:05X}')
            addresses.append(pc)
            pc += len(rows[pc]['bytes']) // 2
        require(pc == end and len(addresses) == expected_count, 'Particle block boundary differs')
        blocks.append({'name': name, 'start': start, 'end_exclusive': end,
                       'instruction_count': len(addresses), 'sha256': digest})
    decode = runpy.run_path(str(PROJECT/'tools/analyze-unresolved-scenery-state.py'))['explicit_operands']
    rewrites, accesses = [], []
    for target in TARGETS:
        address, mnemonic, encoded, original, fragment, expression, use, value, register = target
        row, match = rows[address], matches[address]
        require(row['mnemonic'] == mnemonic and row['bytes'] == encoded, 'Pinned particle instruction changed')
        canonical = canonical_operand(target)
        check_symbol_case(match['operand'])
        current = compact(match['operand'])
        require(current in (compact(original), compact(canonical)),
                f'Unexpected particle operands at ${address:05X}')
        if current == compact(canonical):
            require(equates == CONSTANTS, 'Symbolic particle operand requires the complete constant block')
        constants = re.findall(r'TitleParticle[A-Za-z0-9_]+', expression)
        require(all(name in CONSTANTS for name in constants), 'Unknown pinned particle constant')
        decoded = decode(row)
        if use in ('field_offset', 'record_stride'):
            selected = [ea for ea in decoded if ea['kind'] == 'displacement' and ea['register'] == register]
            require(len(selected) == 1 and selected[0]['displacement'] == value,
                    'Particle field/stride text and encoded displacement differ')
            require(selected[0]['width'] == (2 if use == 'field_offset' else None),
                    'Particle field/stride access width differs')
            accesses.append({'address': address, 'register': f'A{register}', 'offset': value,
                             'width': selected[0]['width'], 'access': selected[0]['access'],
                             'kind': use, 'expression': expression})
        elif use in ('loop_count', 'leading_counter_threshold'):
            require(int(encoded[4:8], 16) == value, 'Particle count immediate differs')
            expected = (CONSTANTS['TitleParticleCount'] - CONSTANTS['TitleParticleLeadingCount']
                        if use == 'leading_counter_threshold' else
                        CONSTANTS[constants[0]] - 1)
            require(expected == value, 'Particle count expression changes the encoded value')
        elif use == 'q6_shift':
            op = int(encoded, 16)
            require((op >> 9) & 7 == value == CONSTANTS['TitleParticleFractionBits'],
                    'Particle shift count differs')
        else:
            raise ValueError('Unreviewed particle operand kind')
        rewrites.append({'address': address, 'mnemonic': mnemonic, 'bytes': encoded,
                         'original_operand': original, 'canonical_operand': canonical,
                         'replacements': [{'original_fragment': fragment, 'canonical_fragment': expression,
                                           'kind': use, 'encoded_value': value, 'constants': constants}]})
    require(len(rewrites) == len({x['address'] for x in rewrites}) == 18,
            'Expected exactly eighteen distinct particle rewrites')

    # Preserve the shorter indirect/postincrement forms; record offsets are
    # derived from the complete ordered producer and MOVEM register masks.
    initializer = []
    for address, (offset, field, _) in zip((0x2F44, 0x2F48, 0x2FAC, 0x2FAE, 0x2FB0, 0x2FB2), FIELDS):
        selected = [ea for ea in decode(rows[address]) if ea['kind'] == 'postincrement' and ea['register'] == 0]
        require(len(selected) == 1 and selected[0]['width'] == 2 and selected[0]['access'] == 'write',
                'Particle initializer postincrement footprint changed')
        initializer.append({'address': address, 'offset_before_store': offset, 'width': 2,
                            'field': field, 'a0_offset_after_store': offset + 2})
    require(rows[0x30A2]['bytes'] == '4c90003f' and rows[0x30F6]['bytes'] == '4890000f',
            'Particle MOVEM register masks changed')
    movem = []
    for address, count, access in ((0x30A2, 6, 'read'), (0x30F6, 4, 'write')):
        decoded = decode(rows[address])
        require(len(decoded) == 1 and decoded[0]['kind'] == 'indirect'
                and decoded[0]['register'] == 0 and decoded[0]['width'] == count * 2
                and decoded[0]['access'] == access, 'Particle MOVEM footprint differs')
        movem.append({'address': address, 'access': access, 'registers': f'D0-D{count-1}',
                      'field_offsets': list(range(0, count*2, 2)), 'width': count*2,
                      'a0_increment': 0})
    record_addresses = [0x312C + 12*i for i in range(300)]
    leading = [i for i in range(300) if (299-i) >= 275]
    require(record_addresses[-1] + 12 == 0x3F3C and leading == list(range(25)),
            'Particle record-count relation differs')
    return {
        'schema_version': 1, 'version': 'R18',
        'provenance': {'origin': ORIGIN, 'image_bytes': IMAGE_SIZE, 'image_sha256': IMAGE_SHA256,
                       'retained_particle_catalog_sha256': R11_CATALOG_SHA256,
                       'instruction_census_sha256': CENSUS_SHA256},
        'summary': {'field_equates': 6, 'stride_equates': 1, 'count_equates': 2,
                    'fraction_bit_equates': 1, 'equates_total': 10,
                    'rewritten_instructions': 18, 'symbolic_operand_references': 18,
                    'explicit_field_references': 8, 'stride_references': 3,
                    'loop_count_references': 4, 'leading_threshold_references': 1,
                    'q6_shift_references': 2, 'pinned_blocks': 3,
                    'pinned_instruction_rows': 133, 'pinned_instruction_bytes': 452,
                    'preserved_postincrement_writes': 6, 'preserved_movem_instructions': 2,
                    'new_absolute_labels': 0, 'new_instruction_bytes': 0},
        'constants': [{'name': name, 'value': value, 'kind': kind} for name, value, kind in CONSTANT_ROWS],
        'fields': [{'offset': offset, 'width': 2, 'constant': name, 'meaning': meaning}
                   for offset, name, meaning in FIELDS],
        'blocks': blocks, 'rewrites': rewrites, 'accesses': accesses,
        'initializer_postincrements': initializer, 'movem_footprints': movem,
        'record_extent': {'start': 0x312C, 'end_exclusive': 0x3F3C, 'count': 300,
                          'stride': 12, 'bytes': 3600, 'loaded_byte': 0},
        'counter_relations': {'full_dbf_initial_word': 299, 'leading_dbf_initial_word': 24,
                              'descending_leading_threshold': 275, 'leading_record_indices': leading,
                              'leading_end_pointer': 0x312C + 25*12},
        'instruction_census': census,
        'limits': [
            'These are reconstruction constants, not recovered author symbols or runtime-address labels.',
            'Only the eighteen pinned operands change. Numeric pattern offsets, timer thresholds and unrelated arithmetic retain their original text.',
            'A0 advances implicitly through six initializer stores; redirection uses A1 as its record pointer, while its A0 addresses a direction table.',
            'MOVEM.W loads all six words with sign extension and commits only the four coordinate/velocity words; its indirect addressing encodings remain unchanged.',
            'The previous offset counts bytes but addresses a 16-bit word using signed word indexing; it is not a pointer or a background copy.',
            'Q6 shifts are logical word shifts after boundary stepping; no unsigned reinterpretation of signed velocity arithmetic is introduced.',
            'The literal timer comparison 300 is not rewritten as a particle count merely because their values coincide.',
            'The R11 rejection, boundary, timer and shared-pixel contracts are retained; no new runtime, timing or visual observation is claimed.',
        ],
    }


def check_listing(text):
    values = {}
    for match in re.finditer(r'^([A-Za-z_]\w*)\s+[AE]:([0-9a-fA-F]+)\s*$', text, re.M):
        if match[1] in CONSTANTS:
            require(match[1] not in values, 'Duplicate particle constant in assembler symbols')
            values[match[1]] = int(match[2], 16)
    require(values == CONSTANTS, 'Assembled particle constant values differ')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--image', type=Path, default=PROJECT/'build/reconstructed.bin')
    parser.add_argument('--source', type=Path, default=PROJECT/'source/ikplus.asm')
    parser.add_argument('--listing', type=Path)
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    try:
        result = analyze(args.image.read_bytes(), args.source.read_bytes().decode('utf-8'))
        target = PROJECT/'docs/particle-fields.json'
        if args.check:
            require(json.loads(target.read_text()) == result, 'Particle-field catalog differs')
        else:
            target.write_text(json.dumps(result, indent=2) + '\n')
        if args.listing:
            check_listing(args.listing.read_text())
    except (ValueError, OSError) as error:
        parser.exit(1, f'FAIL: {error}\n')
    print(json.dumps({'status': 'PASS', **result['summary'], 'assembler_constants_checked': bool(args.listing)}))


if __name__ == '__main__':
    main()
