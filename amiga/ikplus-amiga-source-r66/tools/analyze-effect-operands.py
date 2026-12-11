#!/usr/bin/env python3
"""Verify readable command bits and two existing addresses in the effect code.

The catalog is invariant under the supported operand rewrite. --check only
compares docs/effect-operands.json; optional --listing and --include-dir validate
the same names against assembled values and the external Amiga headers.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re

PROJECT = Path(__file__).resolve().parents[1]
ORIGIN = 0x600
IMAGE_BYTES = 362496
IMAGE_SHA256 = '009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d'
CATALOG_HASHES = {
    'effect-samples.json': '7f53e23f9b4c325ffa275407614d158f1fc92e7e4bb6b20feabe4223131569f5',
    'effect-runtime-contracts.json': 'ca8fa35a584604a69e2f2b6aac18d30b18debd6d3203ba20e01586a581ca3886',
}
INCLUDE_HASHES = {
    'hardware/dmabits.i': '0225ad6de9831f7e1375cb3303b2ed1f5890f23e01b851ef219504a5b5df4a4a',
    'hardware/intbits.i': 'aac0f65d82f2b29f1c081e0956b93d3eb5b78fa909a5b94b59fe5d6b8c4cf900',
}
INCLUDE_CONSTANTS = (
    ('INTF_COPER', 0x0010, 'hardware/intbits.i'),
    ('INTF_AUD0', 0x0080, 'hardware/intbits.i'),
    ('INTF_AUD1', 0x0100, 'hardware/intbits.i'),
    ('INTF_AUD2', 0x0200, 'hardware/intbits.i'),
    ('INTF_AUD3', 0x0400, 'hardware/intbits.i'),
    ('INTF_SETCLR', 0x8000, 'hardware/intbits.i'),
    ('DMAF_AUD3', 0x0008, 'hardware/dmabits.i'),
    ('DMAF_AUDIO', 0x000F, 'hardware/dmabits.i'),
    ('DMAF_MASTER', 0x0200, 'hardware/dmabits.i'),
    ('DMAF_SETCLR', 0x8000, 'hardware/dmabits.i'),
)
ADDRESS_SYMBOLS = (('Audio3StopSample', 0x12C6), ('EffectSampleData', 0x343CA))
VALUES = {name: value for name, value, _ in INCLUDE_CONSTANTS}
VALUES.update(ADDRESS_SYMBOLS)
REGIONS = (
    (0x1228, 0x12C6, 'Copper staging', 'aad581b0d4b7ac4499a557c3532d899b9f6da04239d336eb0e0433e5d0be3c95'),
    (0x12CC, 0x133C, 'audio completion', '1326911f75f0b9acb006bc8ed54d44fb24bae43608ad6e6620a269509e144732'),
    (0x1368, 0x13BE, 'global audio stop', 'b685b57e6e4f050866c9cd8940127f7ae67102237ce986e354b97a1a6807cbea'),
    (0x13CC, 0x13F6, 'effect reset', '041b46bd28d68c9edce32a57b435e0fc3bde03c3befa1a56a74bc49ff0c17a5e'),
    (0x15E6, 0x162C, 'request promotion', '7c7130549732213dddf9e5cc609d3a5a6fb2130194ec8edce48de265124c15fe'),
    (0x162C, 0x16F2, 'sample programming', 'e74d9fb7eda73555fb4567b4951de0469a1d3ace467515de73d2a59783d36719'),
)
CENSUS_SHA256 = '91ff75940f48a32f4a97291b3b6b3faebf1dd66756209315d505d4bead887278'
# address, mnemonic, bytes, original operands, canonical operands, role
TARGETS = (
    (0x1228, 'MOVE.W', '33fc001000dff09c', '#$0010,INTREQ', '#INTF_COPER,INTREQ', 'acknowledge the Copper request bit'),
    (0x1262, 'MOVE.W', '33fc040000dff09a', '#$0400,INTENA', '#INTF_AUD3,INTENA', 'clear audio-3 interrupt enable during first Copper phase'),
    (0x126A, 'MOVE.W', '33fc000800dff096', '#$0008,DMACON', '#DMAF_AUD3,DMACON', 'clear audio-3 DMA during first Copper phase'),
    (0x12D0, 'ANDI.W', '0279040000dff01e', '#$0400,INTREQR', '#INTF_AUD3,INTREQR', 'retain the original read-modify-write mask at INTREQR'),
    (0x12DC, 'MOVE.W', '33fc040000dff09c', '#$0400,INTREQ', '#INTF_AUD3,INTREQ', 'acknowledge a qualifying audio-3 request'),
    (0x1300, 'MOVE.W', '33fc000800dff096', '#$0008,DMACON', '#DMAF_AUD3,DMACON', 'clear audio-3 DMA on completion'),
    (0x1308, 'MOVE.W', '33fc040000dff09a', '#$0400,INTENA', '#INTF_AUD3,INTENA', 'clear audio-3 interrupt enable on completion'),
    (0x1318, 'MOVE.L', '23fc000012c600dff0d0', '#$000012c6,AUD3LCH', '#Audio3StopSample,AUD3LCH', 'write the existing placeholder data address as a longword'),
    (0x132E, 'MOVE.W', '33fc040000dff09c', '#$0400,INTREQ', '#INTF_AUD3,INTREQ', 'perform the common final audio-3 acknowledge'),
    (0x13A8, 'MOVE.W', '33fc078000dff09a', '#$0780,INTENA', '#INTF_AUD0+INTF_AUD1+INTF_AUD2+INTF_AUD3,INTENA', 'clear all four audio interrupt enables'),
    (0x13B0, 'MOVE.W', '33fc000f00dff096', '#$000f,DMACON', '#DMAF_AUDIO,DMACON', 'clear all four audio DMA enables'),
    (0x13DC, 'MOVE.W', '33fc000800dff096', '#$0008,DMACON', '#DMAF_AUD3,DMACON', 'clear audio-3 DMA in hardware reset'),
    (0x13E4, 'MOVE.W', '33fc040000dff09a', '#$0400,INTENA', '#INTF_AUD3,INTENA', 'clear audio-3 interrupt enable in hardware reset'),
    (0x1600, 'MOVE.W', '33fc040000dff09a', '#$0400,INTENA', '#INTF_AUD3,INTENA', 'clear audio-3 interrupt enable before DMA at promotion'),
    (0x1608, 'MOVE.W', '33fc000800dff096', '#$0008,DMACON', '#DMAF_AUD3,DMACON', 'clear audio-3 DMA after interrupt enable at promotion'),
    (0x1656, 'ADDI.L', '0683000343ca', '#$000343ca,D3', '#EffectSampleData,D3', 'add the existing sample-bank base to a relative start'),
    (0x16E0, 'MOVE.W', '33fc840000dff09a', '#$8400,INTENA', '#INTF_SETCLR+INTF_AUD3,INTENA', 'set audio-3 interrupt enable without setting master INTEN'),
    (0x16E8, 'MOVE.W', '33fc820800dff096', '#$8208,DMACON', '#DMAF_SETCLR+DMAF_MASTER+DMAF_AUD3,DMACON', 'set master DMA and audio-3 DMA'),
)
ROW = re.compile(
    r'(?P<prefix>[ \t]*(?P<mnemonic>[A-Za-z][A-Za-z0-9]*(?:\.[A-Za-z])?)[ \t]+)'
    r'(?P<operand>[^;\r\n]*?)(?P<spacing>[ \t]*)'
    r'(?P<comment>;(?P<address>[0-9a-fA-F]{5,6}):[ \t]*'
    r'(?P<encoded>[0-9a-fA-F]+)(?:[ \t]*(?:;[^\r\n]*)?))(?P<newline>\r?\n)?')
ADDRESS = re.compile(r';([0-9a-fA-F]{5,6})(?::|[ \t]*$)')
REGISTERS = {'INTREQ': 0xDFF09C, 'INTREQR': 0xDFF01E,
             'INTENA': 0xDFF09A, 'DMACON': 0xDFF096, 'AUD3LCH': 0xDFF0D0}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def compact(text):
    return re.sub(r'\s+', '', text)


def source_symbols(source):
    lines = source.splitlines()
    for filename in INCLUDE_HASHES:
        pattern = re.compile(r'\s*INCLUDE\s+"' + re.escape(filename) + r'"\s*(?:;.*)?', re.I)
        require(sum(pattern.fullmatch(line) is not None for line in lines) == 1,
                'Missing or repeated external include: ' + filename)
    reserved = {name.casefold() for name, _, _ in INCLUDE_CONSTANTS}
    for line in lines:
        leading = re.match(r'\s*([A-Za-z_]\w*)', line.partition(';')[0])
        require(leading is None or leading[1].casefold() not in reserved,
                'External effect constant redefined in the source')
    for name, address in ADDRESS_SYMBOLS:
        candidates = [i for i, line in enumerate(lines)
                      if re.match(r'\s*' + re.escape(name) + r'\b', line.partition(';')[0], re.I)]
        require(len(candidates) == 1 and lines[candidates[0]].strip() == name + ':',
                'Missing, repeated or redefined existing address symbol: ' + name)
        following = next((int(match[1], 16) for line in lines[candidates[0]+1:]
                          if (match := ADDRESS.search(line))), None)
        require(following == address, 'Existing data label moved: ' + name)


def command_evidence(mnemonic, encoded, canonical):
    """Decode these four immediate forms directly from their original words."""
    raw = bytes.fromhex(encoded)
    opcode = int.from_bytes(raw[:2], 'big')
    expression, destination = canonical[1:].split(',')
    terms = expression.split('+')
    require(all(name in VALUES for name in terms), 'Unknown symbolic immediate')
    value = sum(VALUES[name] for name in terms)
    if len(terms) > 1:
        used = 0
        for name in terms:
            require(used & VALUES[name] == 0, 'Combined command fields overlap')
            used |= VALUES[name]
        require(used == value, 'Addition and bitwise command composition differ')
    if opcode in (0x33FC, 0x0279):
        require(len(raw) == 8 and mnemonic == ('MOVE.W' if opcode == 0x33FC else 'ANDI.W'),
                'Unexpected word-immediate opcode')
        width, immediate = 2, int.from_bytes(raw[2:4], 'big')
        target = int.from_bytes(raw[4:8], 'big')
        require(REGISTERS[destination] == target, 'Custom-register destination changed')
    elif opcode == 0x23FC:
        require(len(raw) == 10 and mnemonic == 'MOVE.L', 'Unexpected long-immediate MOVE')
        width, immediate = 4, int.from_bytes(raw[2:6], 'big')
        target = int.from_bytes(raw[6:10], 'big')
        require(REGISTERS[destination] == target, 'Sample pointer destination changed')
    else:
        require(opcode == 0x0683 and len(raw) == 6 and mnemonic == 'ADDI.L' and destination == 'D3',
                'Unexpected immediate address-add encoding')
        width, immediate, target = 4, int.from_bytes(raw[2:6], 'big'), None
    require(value == immediate, 'Named expression does not reproduce encoded immediate')
    return dict(immediate_width_bytes=width, immediate_value=immediate,
                destination=destination, destination_address=target,
                expression=expression, symbol_terms=terms)


def analyze(image, source):
    require(len(image) == IMAGE_BYTES and sha(image) == IMAGE_SHA256, 'Unexpected reference image')
    for filename, expected in CATALOG_HASHES.items():
        prior = json.loads((PROJECT/'docs'/filename).read_text())
        require(sha(json.dumps(prior, sort_keys=True, separators=(',', ':')).encode()) == expected,
                'Retained effect catalog changed: ' + filename)
    source_symbols(source)
    rows, matches = {}, {}
    for line in source.splitlines(keepends=True):
        match = ROW.fullmatch(line)
        if not match:
            continue
        address = int(match['address'], 16)
        if not any(start <= address < end for start, end, _, _ in REGIONS):
            continue
        require(address not in rows, 'Duplicate instruction in effect evidence')
        raw = bytes.fromhex(match['encoded'])
        require(raw == image[address-ORIGIN:address-ORIGIN+len(raw)], 'Effect opcode comment changed')
        rows[address] = dict(address=address, mnemonic=match['mnemonic'].upper(), bytes=raw.hex())
        matches[address] = match
    census = [[address, row['mnemonic'], row['bytes']] for address, row in sorted(rows.items())]
    require(len(census) == 126 and sha(json.dumps(census, separators=(',', ':')).encode()) == CENSUS_SHA256,
            'Effect instruction census changed or a row is missing/malformed')
    for start, end, _, expected in REGIONS:
        require(sha(image[start-ORIGIN:end-ORIGIN]) == expected, 'Pinned effect block changed')
        pc = start
        while pc < end:
            require(pc in rows, 'Missing instruction in effect block')
            pc += len(rows[pc]['bytes']) // 2
        require(pc == end, 'Effect instruction crosses block boundary')
    rewrites = []
    for address, mnemonic, encoded, original, canonical, role in TARGETS:
        row, match = rows[address], matches[address]
        require(row['mnemonic'] == mnemonic and row['bytes'] == encoded, 'Pinned effect instruction changed')
        operand = compact(match['operand'])
        parts, original_parts = operand.split(','), original.split(',')
        original_form = (len(parts) == 2 and parts[0].upper() == original_parts[0].upper()
                         and parts[1] == original_parts[1])
        require(original_form or operand == canonical,
                f'Unsupported effect operand at ${address:05X}')
        decoded = command_evidence(mnemonic, encoded, canonical)
        rewrites.append(dict(address=address, mnemonic=mnemonic, bytes=encoded,
                             original_operands=original, canonical_operands=canonical,
                             roles=[role], **decoded))
    return dict(schema_version=1, version='R18',
                provenance=dict(origin=ORIGIN, image_bytes=IMAGE_BYTES, image_sha256=IMAGE_SHA256,
                                retained_catalog_sha256=CATALOG_HASHES,
                                instruction_census_sha256=CENSUS_SHA256,
                                external_include_sha256=INCLUDE_HASHES),
                summary=dict(rewritten_instructions=len(rewrites), command_mask_operands=16,
                             existing_address_operands=2, include_constants=10,
                             new_equates=0, pinned_blocks=len(REGIONS),
                             pinned_instruction_rows=len(rows), pinned_instruction_bytes=666,
                             read_modify_write_masks=1, new_runtime_labels=0, new_cpu_bytes=0),
                constants=[],
                include_constants=[dict(name=name, value=value, include_file=filename)
                                   for name, value, filename in INCLUDE_CONSTANTS],
                existing_address_symbols=[dict(name=name, value=value) for name, value in ADDRESS_SYMBOLS],
                instruction_rewrites=rewrites,
                blocks=[dict(start=start, end_exclusive=end, purpose=name, sha256=digest)
                        for start, end, name, digest in REGIONS],
                instruction_census=[rows[address] for address in sorted(rows)],
                limits=[
                    'Only the eighteen enumerated operand spellings change; instruction widths, ordering and values are preserved.',
                    'External include names are references, not new source equates or runtime addresses.',
                    'Addition combines distinct named bits; each resulting immediate equals its original encoded value.',
                    'The ANDI.W at INTREQR remains a read-modify-write instruction; no physical effect is inferred.',
                    'Set/clear commands are not complete register readback values; $8400 omits master INTEN.',
                    'Sample addresses are existing data labels; no new sample identity, reachability or listening result is claimed.',
                ])


def check_listing(path):
    symbols = {m[1]: int(m[2], 16) for m in re.finditer(
        r'^([A-Za-z_]\w*)\s+[AE]:([0-9A-Fa-f]+)\s*$', path.read_text(), re.M)}
    require(all(symbols.get(name) == value for name, value in VALUES.items()),
            'Selected external/data symbol differs in assembler listing')


def check_includes(directory):
    """Read only the two pinned headers and their simple literal definitions."""
    for filename, expected in INCLUDE_HASHES.items():
        raw = (directory/filename).read_bytes()
        require(sha(raw) == expected, 'External include revision differs: ' + filename)
        definitions = {}
        for line in raw.decode().splitlines():
            match = re.fullmatch(r'\s*([A-Za-z_]\w*)\s*=\s*(\$[0-9A-Fa-f]+|[0-9]+(?:<<[0-9]+)?)\s*', line)
            if not match:
                continue
            text = match[2]
            if text.startswith('$'):
                value = int(text[1:], 16)
            elif '<<' in text:
                left, right = map(int, text.split('<<'))
                value = left << right
            else:
                value = int(text)
            require(match[1] not in definitions, 'Repeated external definition')
            definitions[match[1]] = value
        for name, value, owner in INCLUDE_CONSTANTS:
            if owner == filename:
                require(definitions.get(name) == value, 'External constant differs: ' + name)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--image', type=Path, default=PROJECT/'build/reconstructed.bin')
    parser.add_argument('--source', type=Path, default=PROJECT/'source/ikplus.asm')
    parser.add_argument('--listing', type=Path)
    parser.add_argument('--include-dir', type=Path)
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    try:
        result = analyze(args.image.read_bytes(), args.source.read_bytes().decode())
        if args.listing:
            check_listing(args.listing)
        if args.include_dir:
            check_includes(args.include_dir)
        target = PROJECT/'docs/effect-operands.json'
        if args.check:
            require(json.loads(target.read_text()) == result, 'Effect operand catalog differs')
        else:
            target.write_text(json.dumps(result, indent=2) + '\n')
    except (ValueError, OSError) as error:
        parser.exit(1, f'FAIL: {error}\n')
    print(json.dumps(dict(status='PASS', **result['summary']), indent=2))


if __name__ == '__main__':
    main()
