#!/usr/bin/env python3
"""Reproduce the stored HUD/scene font atlas and readable HUD data catalog.

Uses the exact loaded image and retained R7/R10 evidence. --check reads only;
otherwise writes docs/font-layout.json and docs/font-atlas.svg. The SVG is a
diagnostic one-bit view, not a claim about a live Copper palette or text layout.
"""
from __future__ import annotations

import argparse
import hashlib
import html
import json
from pathlib import Path
import re
import xml.etree.ElementTree as ET

PROJECT = Path(__file__).resolve().parents[1]
ORIGIN = 0x600
IMAGE_SHA256 = '009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d'
CATALOGS = {
    'text-painter-contracts.json': 'bf534bb2a574c67ece24841016206d2009bdcae8bb0092f6ec8a059b90aa24cb',
    'text-scripts.json': '1576bca0da753036cb5fe403efc0033113291c2c0e2f3d69152347869858e831',
}
BLOCK_STARTS = {0x7C32, 0x7C64, 0x7C86, 0x8C2A, 0x8C3A, 0x8C64,
                0x8C7C, 0x8A2E, 0x8AA2, 0x8B44}
INSTRUCTION = re.compile(r'^\s+(?!(?:DC|DS)\.[BWL](?:\s|$))'
                         r'([A-Za-z][A-Za-z0-9]*(?:\.[A-Za-z])?)\s*[^;]*?'
                         r';([0-9a-fA-F]{5,6}):\s*([0-9a-fA-F]+)\s*$')
SPAN = {'start': 0x8E1E, 'end_exclusive': 0x909E,
        'start_label': 'PlanarTextColorMasks', 'end_label': 'Font8x5Rows'}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def canonical_sha(value):
    return sha(json.dumps(value, sort_keys=True, separators=(',', ':')).encode())


def configured_labels():
    names = {}
    files = [PROJECT / 'disassembly/ikplus.cnf',
             *sorted((PROJECT / 'disassembly/annotations').glob('*.cnf'))]
    for path in files:
        for line in path.read_text().splitlines():
            parts = line.split()
            if parts and parts[0] in ('LABEL', 'SYMBOL'):
                require(parts[1] not in names, 'Repeated configured font-related name')
                names[parts[1]] = int(parts[2].lstrip('$'), 16)
    return names


def source_rows(source):
    result = {}
    for line in source.splitlines():
        match = INSTRUCTION.fullmatch(line)
        if match:
            mnemonic, address, encoded = match.groups()
            address = int(address, 16)
            require(address not in result, f'Repeated source instruction at ${address:X}')
            require(len(encoded) % 4 == 0, 'Odd encoded instruction width')
            result[address] = (mnemonic, bytes.fromhex(encoded))
    return result


def extract(image, source):
    require(len(image) == 362496 and sha(image) == IMAGE_SHA256, 'Reference image mismatch')
    retained = {}
    for name, digest in CATALOGS.items():
        value = json.loads((PROJECT / 'docs' / name).read_text())
        require(canonical_sha(value) == digest, f'Retained catalog changed: {name}')
        retained[name] = value
    painter = retained['text-painter-contracts.json']
    scripts = retained['text-scripts.json']
    instructions = source_rows(source)
    evidence = []
    for block in painter['opcode_evidence']:
        start, end = block['address'], block['end_exclusive']
        if start not in BLOCK_STARTS:
            continue
        raw = bytes.fromhex(block['expected_hex'])
        require(image[start-ORIGIN:end-ORIGIN] == raw, 'Font consumer bytes changed')
        position = start
        members = []
        while position < end:
            require(position in instructions, f'Missing font consumer at ${position:X}')
            mnemonic, encoded = instructions[position]
            require(encoded == image[position-ORIGIN:position-ORIGIN+len(encoded)],
                    'Font consumer opcode comment differs from image')
            members.append({'address': position, 'mnemonic': mnemonic,
                            'bytes': encoded.hex()})
            position += len(encoded)
        require(position == end, 'Font evidence ends inside an instruction')
        evidence.append({'start': start, 'end_exclusive': end,
                         'bytes': raw.hex(), 'instructions': members,
                         'role': block['role']})
    require(len(evidence) == len(BLOCK_STARTS), 'Incomplete font consumer evidence')
    labels = configured_labels()
    for name, address in [('PlanarTextColorMasks', 0x8E1E), ('Font8x8Rows', 0x8E9E),
                          ('Font8x5Rows', 0x909E), ('HitReactionEffectXOffsets', 0x918E)]:
        require(labels.get(name) == address, f'Font boundary changed: {name}')
    masks = []
    output_rows = []
    for index in range(16):
        address = 0x8E1E + 8*index
        raw = image[address-ORIGIN:address-ORIGIN+8]
        words = [int.from_bytes(raw[n:n+2], 'big') for n in range(0, 8, 2)]
        expected = [0xFFFF if index & (1 << plane) else 0 for plane in range(4)]
        require(words == expected == painter['data']['color_masks']['entries'][index]['words'],
                'Plane-mask record mismatch')
        masks.append({'index': index, 'address': address, 'words': words})
        output_rows.append({'address': address, 'width': 2, 'bytes': raw.hex(),
                            'values': words, 'symbols': [None]*4,
                            'note': f'palette index ${index:X}; plane masks 0,1,2,3'})
    fonts = []
    for kind, start, count, height in [('hud', 0x8E9E, 64, 8), ('scene', 0x909E, 48, 5)]:
        glyphs = []
        for index in range(count):
            address = start + height*index
            rows = list(image[address-ORIGIN:address-ORIGIN+height])
            glyph = {'index': index, 'address': address, 'rows': rows,
                     'all_zero': not any(rows), 'set_pixels': sum(v.bit_count() for v in rows)}
            if kind == 'hud':
                old = painter['data']['hud_font']['glyphs'][index]
                require(old['row_address'] == address and old['rows'] == rows,
                        'HUD glyph disagrees with R10 catalog')
                output_rows.append({'address': address, 'width': 1, 'bytes': bytes(rows).hex(),
                                    'values': rows, 'symbols': [None]*height,
                                    'note': f'HUD glyph ${index:02X}; top-to-bottom rows 0..7'
                                            + ('; all zero' if glyph['all_zero'] else '')})
            else:
                old = scripts['font'][index]
                require(old['runtime_address'] == address and old['rows'] == rows
                        and old['code'] == index + 0x30, 'Scene glyph disagrees with R7 catalog')
                glyph.update(encoded_code=index+0x30, catalog_text=old['text'],
                             accepted_by_scene_stream=old['accepted_by_scene_stream'])
                require(glyph['accepted_by_scene_stream'] == (index < 47), 'Scene literal gate changed')
            glyphs.append(glyph)
        end = start+count*height
        fonts.append({'kind': kind, 'start': start, 'end_exclusive': end,
                      'glyph_count': count, 'rows_per_glyph': height, 'width': 8,
                      'sha256': sha(image[start-ORIGIN:end-ORIGIN]), 'glyphs': glyphs})
    require(len(output_rows) == 80, 'Font output-row count mismatch')
    require(b''.join(bytes.fromhex(row['bytes']) for row in output_rows)
            == image[0x8E1E-ORIGIN:0x909E-ORIGIN], 'Formatted font coverage mismatch')
    return {
        'schema_version': 1, 'version': 'R17',
        'provenance': {'origin': ORIGIN, 'image_bytes': len(image), 'image_sha256': IMAGE_SHA256,
                       'retained_catalog_sha256': CATALOGS},
        'summary': {'formatted_bytes': 640, 'formatted_records': 80, 'color_mask_records': 16,
                    'hud_glyphs': 64, 'scene_glyphs': 48, 'atlas_glyphs': 112,
                    'atlas_pixel_positions': 64*8*8+48*8*5,
                    'atlas_set_pixels': sum(g['set_pixels'] for f in fonts for g in f['glyphs']),
                    'all_zero_hud_glyphs': sum(g['all_zero'] for g in fonts[0]['glyphs']),
                    'all_zero_scene_glyphs': sum(g['all_zero'] for g in fonts[1]['glyphs']),
                    'scene_stream_accepted_codes': 47, 'consumer_blocks': len(evidence),
                    'consumer_instructions': sum(len(b['instructions']) for b in evidence),
                    'new_labels': 0, 'new_cpu_bytes': 0},
        'span': {**SPAN, 'sha256': sha(image[0x8E1E-ORIGIN:0x909E-ORIGIN])},
        'color_masks': masks, 'fonts': fonts, 'rows': output_rows,
        'instruction_evidence': evidence,
        'limits': [
            'Atlas colors are diagnostic and do not represent a live Copper palette.',
            'HUD records retain numeric IDs; zero patterns do not establish intended symbol names.',
            'All 48 scene records are displayed; encoded $5F exists but is outside the ordinary scene-script literal gate.',
            'The direct scene painter has a wider raw input domain; the atlas is the stored font allocation, not that entire address domain.',
            'HUD writes replace entire cells, while scene writes affect source one bits; the atlas displays source bits only.',
            'Existing R7/R10 consumer contracts are reused; no new playable behavior is inferred.',
        ],
    }


def render_svg(catalog):
    width, height = 1236, 1880
    scale, pitch_x = 6, 148
    parts = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" '
             f'viewBox="0 0 {width} {height}" role="img" aria-labelledby="title desc">',
             '<title id="title">IK+ stored font atlas</title>',
             '<desc id="desc">All 64 eight-row HUD glyphs and 48 five-row scene glyphs. '
             'The pixels are decoded from the exact original row bytes. Colors are diagnostic.</desc>',
             '<rect width="1236" height="1880" fill="#f1f4f8"/>',
             '<rect width="1236" height="116" fill="#14283f"/>',
             '<g font-family="Arial, Helvetica, sans-serif">',
             '<text x="32" y="46" font-size="30" font-weight="700" fill="#ffffff">IK+ · stored font atlas</text>',
             '<text x="32" y="80" font-size="17" fill="#d2deea">112 original glyph records · one bit per pixel · bit 7 is the left edge</text>']
    for font in catalog['fonts']:
        hud = font['kind'] == 'hud'
        section_y, first_y, pitch_y = (154, 196, 112) if hud else (1126, 1168, 104)
        heading = 'HUD font · 64 records of 8 rows' if hud else 'Scene font · 48 records of 5 rows'
        parts.append(f'<text x="32" y="{section_y}" font-size="23" font-weight="700" fill="#14283f">{heading}</text>')
        description = ('$8E9E–$909D · numeric IDs $00–$3F' if hud
                       else '$909E–$918D · encoded values $30–$5F')
        parts.append(f'<text x="32" y="{section_y+24}" font-size="14" fill="#4a5c70">{description}</text>')
        for glyph in font['glyphs']:
            index = glyph['index']
            x, y = 32+(index % 8)*pitch_x, first_y+(index//8)*pitch_y
            tile_height = 100 if hud else 92
            special = not hud and not glyph['accepted_by_scene_stream']
            border = '#bc7114' if special else '#d8e0e8'
            parts += [f'<g id="{font["kind"]}-{index:02x}" transform="translate({x},{y})">',
                      f'<rect width="136" height="{tile_height}" rx="7" fill="#ffffff" stroke="{border}"/>']
            header = f'ID ${index:02X}' if hud else f'${glyph["encoded_code"]:02X} · index {index:02X}'
            parts.append(f'<text x="10" y="19" font-family="monospace" font-size="13" fill="#233b53">{header}</text>')
            grid_y = 29 if hud else 31
            parts.append(f'<g class="pixel-grid" transform="translate(44,{grid_y})" shape-rendering="crispEdges">')
            parts.append(f'<rect width="48" height="{font["rows_per_glyph"]*scale}" fill="#e8eef4"/>')
            for row, bits in enumerate(glyph['rows']):
                for column in range(8):
                    if bits & (0x80 >> column):
                        parts.append(f'<rect class="pixel" x="{column*scale}" y="{row*scale}" '
                                     f'width="6" height="6" fill="#18364e"/>')
            parts.append('</g>')
            address_text = f'${glyph["address"]:05X}'
            suffix = ' · zero' if glyph['all_zero'] else (' *' if special else '')
            parts.append(f'<text x="68" y="{tile_height-9}" text-anchor="middle" font-family="monospace" '
                         f'font-size="11" fill="#4a5c70">{html.escape(address_text+suffix)}</text>')
            parts.append('</g>')
    parts += [
        '<text x="32" y="1820" font-size="14" fill="#4a5c70">* Encoded $5F has a stored record; the ordinary scene-script literal range stops before it.</text>',
        '<text x="32" y="1844" font-size="14" fill="#4a5c70">Colors and spacing are diagnostic. Blank HUD cells clear pixels; blank scene glyphs leave the picture intact.</text>',
        '</g></svg>\n',
    ]
    result = '\n'.join(parts)
    validate_svg(result, catalog)
    return result


def validate_svg(svg, catalog):
    """Read the actual SVG pixel rectangles back into row bytes independently."""
    tree = ET.fromstring(svg)
    namespace = '{http://www.w3.org/2000/svg}'
    named_groups = [g for g in tree.iter(namespace+'g') if 'id' in g.attrib]
    groups = {g.attrib['id']: g for g in named_groups}
    expected = {f'{f["kind"]}-{g["index"]:02x}' for f in catalog['fonts'] for g in f['glyphs']}
    require(len(named_groups) == len(groups) == len(expected) and set(groups) == expected,
            'Atlas glyph group inventory mismatch')
    pixels = 0
    for font in catalog['fonts']:
        for glyph in font['glyphs']:
            group = groups[f'{font["kind"]}-{glyph["index"]:02x}']
            decoded = [0]*font['rows_per_glyph']
            seen = set()
            for rectangle in group.iter(namespace+'rect'):
                if rectangle.attrib.get('class') != 'pixel':
                    continue
                x, y = int(rectangle.attrib['x']), int(rectangle.attrib['y'])
                require(rectangle.attrib['width'] == rectangle.attrib['height'] == '6'
                        and x % 6 == y % 6 == 0, 'Atlas pixel dimensions changed')
                column, row = x//6, y//6
                require(0 <= column < 8 and 0 <= row < len(decoded)
                        and (row, column) not in seen, 'Duplicate or misplaced atlas pixel')
                seen.add((row, column))
                decoded[row] |= 1 << (7-column)
                pixels += 1
            require(decoded == glyph['rows'], 'Atlas pixel rows differ from original font')
    require(pixels == catalog['summary']['atlas_set_pixels'], 'Atlas set-pixel count mismatch')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--image', type=Path, default=PROJECT/'build/reconstructed.bin')
    parser.add_argument('--source', type=Path, default=PROJECT/'source/ikplus.asm')
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    try:
        catalog = extract(args.image.read_bytes(), args.source.read_text())
        svg = render_svg(catalog)
        catalog_path, svg_path = PROJECT/'docs/font-layout.json', PROJECT/'docs/font-atlas.svg'
        if args.check:
            require(json.loads(catalog_path.read_text()) == catalog, 'Font catalog is stale')
            require(svg_path.read_text() == svg, 'Font atlas is stale')
        else:
            catalog_path.write_text(json.dumps(catalog, indent=2)+'\n')
            svg_path.write_text(svg)
    except (ValueError, OSError, KeyError) as error:
        parser.exit(1, f'FAIL: {error}\n')
    print(json.dumps({'status': 'PASS', **catalog['summary']}, sort_keys=True))


if __name__ == '__main__':
    main()
