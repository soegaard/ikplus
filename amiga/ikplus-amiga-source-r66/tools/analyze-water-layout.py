#!/usr/bin/env python3
"""Reproduce the R17 readable water-table layout from the pinned retail bytes.

The retained R12 contract catalog supplies the established consumer evidence.
This pass verifies its instruction spans and all thirteen table regions, then
describes the exact rows used by format-water-data.py. Stored tails remain
distinct from the bounded twenty-one-row consumers. No additional runtime use,
CPU code or semantic label is inferred. --check is read-only; otherwise only
docs/water-layout.json is written.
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
RETAINED_CATALOG_SHA256 = '353b347ce3d555e24c49fda8c8385a7ff00e53d380ace5758f08318036227d7a'
SPANS = (
    ('phase seeds', 0x18A04, 0x18A1E, 'WaterInitialPhases', 'InitializeWaterTables'),
    ('wave and reflection lookup records', 0x18A60, 0x18C42,
     'WaterOscillationTable', 'StepWaterAndScenery'),
    ('parallel shoreline tables', 0x18D56, 0x18DC2,
     'ShorelineDestinationOffsets', 'AnimateShoreline'),
    ('foam destination words', 0x18E04, 0x18F44,
     'FoamPairedPositionOffsets', 'AnimateWaterFoam'),
    ('phase drift bytes', 0x19190, 0x191A0,
     'WaterPhaseDriftSteps', 'AdvanceWaterPhaseDrift'),
)
TABLES = (
    ('initial_phase_storage', 'WaterInitialPhases', 0x18A04, 26, 1),
    ('oscillation', 'WaterOscillationTable', 0x18A60, 32, 1),
    ('low_bit_runs', 'WaterLowBitRunMasks', 0x18A80, 9, 1),
    ('high_bit_runs', 'WaterHighBitRunMasks', 0x18A89, 9, 1),
    ('row_offset_storage', 'WaterLookupRowOffsets', 0x18A92, 24, 1),
    ('row_shape_storage', 'WaterRowShapeVariants', 0x18AAA, 264, 1),
    ('reflection_records', 'ReflectionMaskPatterns', 0x18BB2, 144, 4),
    ('shoreline_destinations', 'ShorelineDestinationOffsets', 0x18D56, 72, 4),
    ('shoreline_mask_indices', 'ShorelinePhaseByteOffsets', 0x18D9E, 36, 2),
    ('foam_paired_offsets', 'FoamPairedPositionOffsets', 0x18E04, 128, 2),
    ('foam_right_offsets', 'FoamRightPositionOffsets', 0x18E84, 64, 2),
    ('foam_left_offsets', 'FoamLeftPositionOffsets', 0x18EC4, 128, 2),
    ('drift_steps', 'WaterPhaseDriftSteps', 0x19190, 16, 1),
)
INSTRUCTION = re.compile(
    r'^\s+(?!(?:DC|DS)\.[BWL](?:\s|$))'
    r'([A-Za-z][A-Za-z0-9]*(?:\.[A-Za-z])?)\s*([^;]*?)'
    r'\s*;([0-9a-fA-F]{5,6}):\s*([0-9a-fA-F]+)\s*$')


def require(condition, message):
    if not condition:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def configured_labels():
    labels, addresses = {}, {}
    paths = [PROJECT / 'disassembly/ikplus.cnf',
             *sorted((PROJECT / 'disassembly/annotations').glob('*.cnf'))]
    for path in paths:
        for line in path.read_text().splitlines():
            match = re.fullmatch(r'(?:LABEL|SYMBOL)\s+(\w+)\s+\$([0-9a-fA-F]+)', line)
            if not match:
                continue
            name, address = match[1], int(match[2], 16)
            require(name not in labels and address not in addresses,
                    'Maintained label collision')
            labels[name], addresses[address] = address, name
    return labels, addresses


def extract(image, source):
    require(len(image) == IMAGE_SIZE and sha(image) == IMAGE_SHA256,
            'Unexpected retail image')
    old = json.loads((PROJECT / 'docs/water-runtime-contracts.json').read_text())
    require(sha(json.dumps(old, sort_keys=True, separators=(',', ':')).encode())
            == RETAINED_CATALOG_SHA256, 'The retained R12 water catalog changed')
    instructions = {}
    for line in source.splitlines():
        match = INSTRUCTION.fullmatch(line)
        if match:
            address = int(match[3], 16)
            require(address not in instructions, 'Duplicate source instruction address')
            instructions[address] = {'address': address, 'mnemonic': match[1].upper(),
                                     'bytes': match[4].lower()}
    evidence = []
    spans = old['core_instruction_spans'] + old['support_instruction_spans']
    for span in spans:
        start, end = span['start'], span['end_exclusive']
        actual = [instructions[a] for a in sorted(instructions) if start <= a < end]
        require(actual == span['instructions'], f'Water instruction span changed at ${start:05X}')
        cursor = start
        for row in actual:
            encoded = bytes.fromhex(row['bytes'])
            require(row['address'] == cursor and
                    image[cursor - ORIGIN:cursor - ORIGIN + len(encoded)] == encoded,
                    'Water instruction bytes or boundary changed')
            cursor += len(encoded)
        require(cursor == end and sha(image[start - ORIGIN:end - ORIGIN]) == span['sha256'],
                'Incomplete or changed water instruction span')
        evidence.extend(actual)
    require(len(evidence) == 265 and len({r['address'] for r in evidence}) == 265,
            'Water instruction evidence count changed')
    for anchor in old['opcode_anchors']:
        address, encoded = anchor['address'], bytes.fromhex(anchor['bytes'])
        require(image[address - ORIGIN:address - ORIGIN + len(encoded)] == encoded,
                'Water opcode anchor differs from reference')

    def raw(address, count):
        require(ORIGIN <= address < address + count <= ORIGIN + len(image),
                'Water data request outside reference image')
        return image[address - ORIGIN:address - ORIGIN + count]

    tables = {}
    for key, label, address, count, width in TABLES:
        original = old['tables'][key]
        data = raw(address, count)
        values = [int.from_bytes(data[i:i + width], 'big') for i in range(0, count, width)]
        require((original['address'], original['end_exclusive'], original['byte_count'],
                 original['element_width_bytes'], original['bytes'], original['values']) ==
                (address, address + count, count, width, data.hex(), values),
                f'Retained water table differs: {key}')
        require(sha(data) == original['sha256'], 'Water table digest changed')
        tables[key] = {'label': label, 'address': address, 'end_exclusive': address + count,
                       'byte_count': count, 'width': width, 'values': values,
                       'bytes': data.hex(), 'sha256': sha(data)}
    require(set(tables) == set(old['tables']), 'Retained table inventory changed')
    rows = []

    def add(address, width, values, note):
        encoded = b''.join(value.to_bytes(width, 'big') for value in values)
        require(encoded == raw(address, len(encoded)), 'Constructed water row differs')
        rows.append({'address': address, 'width': width, 'values': values,
                     'symbols': [None] * len(values), 'bytes': encoded.hex(), 'note': note})

    def grouped(key, first, count, per_row, title):
        table = tables[key]
        width, base, values = table['width'], table['address'], table['values']
        for index in range(first, first + count, per_row):
            finish = min(index + per_row, first + count)
            add(base + width * index, width, values[index:finish],
                f'{title} {index}..{finish - 1}')

    grouped('initial_phase_storage', 0, 21, 7, 'consumed phase seeds')
    grouped('initial_phase_storage', 21, 5, 5, 'stored seed tail; outside this initializer: indices')
    grouped('oscillation', 0, 32, 8, 'oscillation phases')
    grouped('low_bit_runs', 0, 9, 9, 'low-bit masks for set-bit counts')
    grouped('high_bit_runs', 0, 9, 9, 'high-bit masks for set-bit counts')
    grouped('row_offset_storage', 0, 21, 7, 'consumed shape-row byte offsets')
    grouped('row_offset_storage', 21, 3, 3, 'stored row-offset tail; outside this loop: indices')
    for index in range(22):
        note = f'shape row {index}; oscillation choices 0..11'
        if index == 21:
            note += '; stored tail outside the 21-row consumer'
        add(0x18AAA + 12 * index, 1,
            tables['row_shape_storage']['values'][12 * index:12 * (index + 1)], note)
    for variant in range(9):
        values = tables['reflection_records']['values'][4 * variant:4 * (variant + 1)]
        require(values == old['reflection']['variants'][variant]['plane_words'],
                'Reflection record field ordering changed')
        add(0x18BB2 + 16 * variant, 4, values,
            f'reflection variant {variant}: plane 2 left/right, plane 3 left/right')
    sites = []
    for index, (offset, mask_index) in enumerate(zip(
            tables['shoreline_destinations']['values'],
            tables['shoreline_mask_indices']['values'])):
        row, within = divmod(offset, 160)
        plane, column = divmod(within, 40)
        require(plane == 0 and 0 <= mask_index < 42, 'Shoreline table domain changed')
        array = 'primary' if mask_index < 21 else 'secondary'
        mask_row = mask_index % 21
        old_site = old['shoreline']['sites'][index]
        require((row, plane, column, array, mask_row, offset, mask_index) ==
                (old_site['row'], old_site['plane'], old_site['byte_column'],
                 old_site['mask_array'], old_site['mask_row'], old_site['flat_offset'],
                 old_site['combined_byte_index']), 'Shoreline pairing changed')
        sites.append({'site': index, 'destination_address': 0x18D56 + 4 * index,
                      'mask_index_address': 0x18D9E + 2 * index, 'flat_offset': offset,
                      'row': row, 'byte_column': column, 'mask_index': mask_index,
                      'mask_array': array, 'mask_row': mask_row})
    for site in sites:
        add(site['destination_address'], 4, [site['flat_offset']],
            f"shoreline site {site['site']}: plane 0, row {site['row']}, byte column {site['byte_column']}")
    for site in sites:
        add(site['mask_index_address'], 2, [site['mask_index']],
            f"shoreline site {site['site']}: {site['mask_array']} mask row {site['mask_row']}")
    for key, title in [('foam_paired_offsets', 'paired foam offset words'),
                       ('foam_right_offsets', 'right-bank foam offset words'),
                       ('foam_left_offsets', 'left-bank foam offset words')]:
        require(all(value < 0x8000 for value in tables[key]['values']),
                'Foam signed-word domain changed')
        grouped(key, 0, len(tables[key]['values']), 8, title)
    grouped('drift_steps', 0, 16, 16, 'byte drift additions, reduced modulo 32; indices')
    require(all(value < 32 for value in tables['drift_steps']['values']),
            'Drift byte domain changed')

    formatted_spans = []
    for name, start, end, first, following in SPANS:
        these = [r for r in rows if start <= r['address'] < end]
        cursor = start
        for row in these:
            require(row['address'] == cursor, 'Water formatting rows have a gap or overlap')
            cursor += len(row['bytes']) // 2
        require(cursor == end, 'Water formatting span is incomplete')
        formatted_spans.append({'name': name, 'start': start, 'end_exclusive': end,
                                'start_label': first, 'end_label': following,
                                'bytes': end - start, 'sha256': sha(raw(start, end - start))})
    require(len(rows) == 102 and sum(s['bytes'] for s in formatted_spans) == 952,
            'Water formatting totals changed')
    stored_tails = [
        {'table': 'initial_phase_storage', 'address': 0x18A19, 'byte_count': 5,
         'bounded_consumer_elements': 21, 'stored_elements': 26},
        {'table': 'row_offset_storage', 'address': 0x18AA7, 'byte_count': 3,
         'bounded_consumer_elements': 21, 'stored_elements': 24},
        {'table': 'row_shape_storage', 'address': 0x18BA6, 'byte_count': 12,
         'bounded_consumer_elements': 21, 'stored_elements': 22},
    ]
    for tail in stored_tails:
        tail['bytes'] = raw(tail['address'], tail['byte_count']).hex()
    require(tables['initial_phase_storage']['values'][:21] == old['initializer']['phase_seed_bytes'],
            'Initializer seed view changed')
    require(tables['row_offset_storage']['values'][:21] == [12 * row for row in range(21)],
            'Consumed row offsets are not twelve-byte strides')
    require(stored_tails[0]['address'] == old['initializer']['unread_seed_tail_address']
            and stored_tails[2]['address'] == old['phase_lookup']['shape_table_unread_tail_address'],
            'Stored-tail boundary changed')
    return {
        'schema_version': 1, 'version': 'R17', 'origin': ORIGIN,
        'image_sha256': IMAGE_SHA256, 'retained_catalog_sha256': RETAINED_CATALOG_SHA256,
        'scope': 'Readable representation of established water tables; no new code or runtime-use claims.',
        'summary': {'formatted_spans': 5, 'table_regions': 13, 'formatted_bytes': 952,
                    'canonical_data_rows': 102, 'instruction_evidence_rows': len(evidence),
                    'literal_opcode_anchors': len(old['opcode_anchors']), 'shape_rows_stored': 22,
                    'shape_rows_consumed': 21, 'reflection_records': 9, 'shoreline_sites': 18,
                    'foam_offset_words': 160, 'drift_bytes': 16, 'stored_tail_bytes': 20,
                    'new_semantic_labels': 0, 'new_cpu_bytes': 0, 'new_pointer_bytes': 0},
        'spans': formatted_spans, 'tables': tables, 'stored_tails': stored_tails,
        'shoreline_sites': sites, 'instruction_evidence': evidence,
        'opcode_anchors': old['opcode_anchors'], 'rows': rows,
        'limits': [
            'A stored tail is outside the specified bounded consumer; arbitrary other accesses are not excluded.',
            'Reflection fields are plane words and shoreline/foam values are framebuffer-relative offsets, not CPU pointers.',
            'Drift entries are bytes used modulo 32, not a signed-word table.',
            'Formatting preserves table contents, code, scheduling, hardware register writes and all original bytes.',
            'No emulator run, newly observed screen behavior or measured timing is claimed.',
        ],
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--image', type=Path, default=PROJECT / 'build/reconstructed.bin')
    parser.add_argument('--source', type=Path, default=PROJECT / 'source/ikplus.asm')
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    try:
        result = extract(args.image.read_bytes(), args.source.read_text())
        output = PROJECT / 'docs/water-layout.json'
        if args.check:
            require(result == json.loads(output.read_text()), 'Maintained water-layout catalog is stale')
        else:
            output.write_text(json.dumps(result, indent=2) + '\n')
    except (ValueError, KeyError, OSError) as error:
        parser.exit(1, f'FAIL: {error}\n')
    print(json.dumps({'status': 'PASS', **result['summary']}, indent=2))


if __name__ == '__main__':
    main()
