#!/usr/bin/env python3
"""Normalize five verified address operands and seven buffer-pointer pairs.

SOURCE --original IMAGE [--check]. This deliberately narrow presentation pass
replaces misleading IRA aliases without changing their numeric values. It pins
the complete retail image, five LEA encodings, fourteen pointer longwords and
the relevant source anchors. Unreferenced automatic data anchors at $3D52,
$2C5C8 and $58DFF may be removed, along with IRA's duplicate automatic alias
at the explicitly named $0BE0 instruction. All other text/comments survive.
The complete assembler comparison remains the authority for emitted bytes.
"""
from __future__ import annotations

import argparse
import hashlib
from pathlib import Path
import re

ORIGIN = 0x600
IMAGE_SIZE = 362496
IMAGE_SHA256 = '009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d'
INSTRUCTIONS = {
    0x5EB4: ('41f80be2', 0x0BE2, 'A0', True, 'CallTitlePresentationFromModeDispatch+2.W,A0'),
    0x18CEE: ('45f830d0', 0x30D0, 'A2', True, '$30D0.W,A2'),
    0x18D38: ('45f83d52', 0x3D52, 'A2', True, '$3D52.W,A2'),
    0x19778: ('47f90002c5c8', 0x2C5C8, 'A3', False, 'BackgroundBitmap-2,A3'),
    0x1C1B0: ('45f81234', 0x1234, 'A2', True, '$1234.W,A2'),
}
POINTERS = (
    (0x663C, 0x78000, '$00078000'), (0x6640, 0x70000, '$00070000'),
    (0x6644, 0x1C1DC, 'RestoreListBuffer0'),
    (0x6648, 0x1C5DC, 'RestoreListBuffer1'),
    (0x664C, 0x70000, '$00070000'), (0x6650, 0x78000, '$00078000'),
    (0x6654, 0x66E20, '$00066E20'), (0x6658, 0x68E20, '$00068E20'),
    (0x665C, 0x6AE20, '$0006AE20'), (0x6660, 0x6CE20, '$0006CE20'),
    (0x6664, 0x68E20, '$00068E20'), (0x6668, 0x66E20, '$00066E20'),
    (0x666C, 0x6CE20, '$0006CE20'), (0x6670, 0x6AE20, '$0006AE20'),
)
REMOVABLE = {0x3D52, 0x2C5C8, 0x58DFF}
REQUIRED_LABELS = {
    'CallTitlePresentationFromModeDispatch': 0x0BE0,
    'SaveCopperAudioRegisters': 0x1234,
    'TestTitleParticleXLowerBound': 0x30D0, 'BackgroundBitmap': 0x2C5CA,
    'RestoreListBuffer0': 0x1C1DC, 'RestoreListBuffer1': 0x1C5DC,
    'FightBufferPointerPairs': 0x663C, 'FightRestoreListPair': 0x6644,
    'FightDisplayBufferPair': 0x664C, 'FightFighterMaskReadPair': 0x6654,
    'FightSecondaryMaskReadPair': 0x665C, 'FightFighterMaskWritePair': 0x6664,
    'FightSecondaryMaskWritePair': 0x666C,
}
LABEL = re.compile(r'[ \t]*([A-Za-z_][A-Za-z_0-9]*):[ \t]*(?:;[^\r\n]*)?')
ADDRESS = re.compile(r';([0-9a-fA-F]{5,6})(?::|[ \t]*$)')
ROW = re.compile(
    r'(?P<prefix>[ \t]*(?P<mnemonic>\S+)[ \t]+)'
    r'(?P<operand>[^;\r\n]*?\S)(?P<spacing>[ \t]*)'
    r'(?P<comment>;(?P<address>[0-9a-fA-F]{5,6}):[ \t]*'
    r'(?P<encoded>[0-9a-fA-F]+)[ \t]*)(?P<newline>\r?\n)?')
EXPRESSION = re.compile(
    r'(?P<base>\$[0-9a-fA-F]+|[0-9]+|[A-Za-z_][A-Za-z_0-9]*)'
    r'(?:(?P<sign>[+-])(?P<offset>\$[0-9a-fA-F]+|[0-9]+))?')


def require(condition, message):
    if not condition:
        raise ValueError(message)


def source_labels(text):
    """Read IRA/formatter address markers; final assembly verifies the values."""
    labels, next_address = {}, None
    for line in reversed(text.splitlines()):
        marker = ADDRESS.search(line)
        if marker:
            next_address = int(marker[1], 16)
        match = LABEL.fullmatch(line)
        if match:
            require(match[1] not in labels, f'Duplicate source label {match[1]}')
            require(next_address is not None, f'Unanchored source label {match[1]}')
            labels[match[1]] = next_address
    return labels


def expression_value(text, labels):
    match = EXPRESSION.fullmatch(text.strip())
    require(match is not None, f'Unsupported address expression {text!r}')
    def term(token):
        if token.startswith('$'):
            return int(token[1:], 16)
        if token.isdecimal():
            return int(token)
        require(token in labels, f'Unresolved source anchor {token}')
        return labels[token]
    value = term(match['base'])
    if match['offset']:
        value += term(match['offset']) * (1 if match['sign'] == '+' else -1)
    return value


def normalize_source(text, image):
    require(len(image) == IMAGE_SIZE and hashlib.sha256(image).hexdigest() == IMAGE_SHA256,
            'Input is not the pinned 362,496-byte retail image')
    labels = source_labels(text)
    for name, address in REQUIRED_LABELS.items():
        require(labels.get(name) == address, f'Missing/moved source anchor {name}')
    removable = {name: address for name, address in labels.items() if address in REMOVABLE}
    require(all(re.fullmatch(r'LAB_[A-Za-z_0-9]+', name) for name in removable),
            'A removable address has an unexpected nonautomatic label')
    require(len(set(removable.values())) == len(removable), 'Duplicate removable anchor')
    # IRA retains an extra LAB_* when an interior reference names the +2
    # extension word even after its instruction receives a semantic label.
    interior_aliases = {name: address for name, address in labels.items()
                        if address == 0x0BE0 and name != 'CallTitlePresentationFromModeDispatch'}
    require(len(interior_aliases) <= 1 and all(re.fullmatch(r'LAB_[A-Za-z_0-9]+', name)
                                             for name in interior_aliases),
            'Unexpected alias at the title-call instruction')
    removable.update(interior_aliases)
    pointers = {address: (value, operand) for address, value, operand in POINTERS}
    required = set(INSTRUCTIONS) | set(pointers)
    seen, result = set(), []
    for line in text.splitlines(keepends=True):
        marker = ADDRESS.search(line.rstrip('\r\n'))
        address = int(marker[1], 16) if marker else None
        # Annotation-only address markers are preserved, not treated as rows.
        if address not in required or not line.partition(';')[0].strip():
            result.append(line)
            continue
        match = ROW.fullmatch(line)
        require(match is not None, f'Malformed normalized row at ${address:05X}')
        require(address not in seen, f'Duplicate normalized row at ${address:05X}')
        seen.add(address)
        encoded = bytes.fromhex(match['encoded'])
        require(encoded == image[address-ORIGIN:address-ORIGIN+len(encoded)],
                f'Raw-byte comment mismatch at ${address:05X}')
        if address in INSTRUCTIONS:
            expected, value, register, short, operand = INSTRUCTIONS[address]
            require(match['mnemonic'].upper() == 'LEA' and encoded.hex() == expected,
                    f'Unexpected LEA encoding at ${address:05X}')
            pieces = [piece.strip() for piece in match['operand'].split(',')]
            require(len(pieces) == 2 and pieces[1].upper() == register,
                    f'Unexpected LEA destination at ${address:05X}')
            original = pieces[0]
            if short:
                require(original.upper().endswith('.W'), 'Absolute-short LEA lost its .W')
                original = original[:-2]
            require(expression_value(original, labels) == value,
                    f'LEA operand has changed value at ${address:05X}')
        else:
            value, operand = pointers[address]
            require(match['mnemonic'].upper() == 'DC.L' and len(encoded) == 4,
                    f'Expected one pointer longword at ${address:05X}')
            require(int.from_bytes(encoded, 'big') == value and
                    expression_value(match['operand'], labels) == value,
                    f'Pointer operand has changed value at ${address:05X}')
        result.append(line[:match.start('operand')] + operand + line[match.end('operand'):])
    require(seen == required, f'Missing normalized rows: {sorted(required-seen)}')
    normalized = ''.join(result)
    # Only the three artificial data anchors and the duplicate instruction
    # alias may disappear after all references change. Keep the semantic name.
    for name in removable:
        definition = re.compile(r'[ \t]*' + re.escape(name) + r':[ \t]*(?:;[^\r\n]*)?')
        kept, removed = [], 0
        for line in normalized.splitlines(keepends=True):
            if definition.fullmatch(line.rstrip('\r\n')):
                removed += 1
                # Preserve even a possible comment attached to this definition.
                if ';' in line:
                    kept.append(line[:len(line)-len(line.lstrip())] + ';' + line.partition(';')[2])
            else:
                require(re.search(r'\b' + re.escape(name) + r'\b', line.partition(';')[0]) is None,
                        f'Automatic anchor {name} still has a noncomment use')
                kept.append(line)
        require(removed == 1, f'Missing/repeated definition of {name}')
        normalized = ''.join(kept)
    return normalized


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('--original', required=True, type=Path)
    parser.add_argument('--check', action='store_true', help='verify canonical form without writing')
    args = parser.parse_args()
    text = args.source.read_bytes().decode('utf-8')
    try:
        normalized = normalize_source(text, args.original.read_bytes())
        if args.check:
            require(normalized == text, 'Source address expressions are not in canonical form')
        elif normalized != text:
            args.source.write_bytes(normalized.encode('utf-8'))
    except (ValueError, OSError) as error:
        parser.exit(1, f'FAIL: {error}\n')
    print('PASS: five LEA operands and fourteen buffer pointers retain their exact values')


if __name__ == '__main__':
    main()
