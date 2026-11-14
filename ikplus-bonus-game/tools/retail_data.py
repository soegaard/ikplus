"""Read addressed numeric data from the R66 listing without assembling code."""

import re


DATA = re.compile(
    r"^\s*(DC|DS)\.([BWL])\s+([^;]+?)\s*;\s*([0-9a-f]+)\b", re.I
)
WIDTH = {"B": 1, "W": 2, "L": 4}
OPERAND = re.compile(r'("(?:[^"]|"")*"|[^,]+)(?:,|$)')


def number(token, symbols=None):
    token = token.strip()
    if token.startswith("$"):
        return int(token[1:], 16)
    if re.fullmatch(r"-?[0-9]+", token):
        return int(token, 10)
    if symbols is not None and token in symbols:
        return symbols[token]
    raise ValueError(f"unknown data operand: {token}")


def constant(token, width, symbols=None):
    token = token.strip()
    if width == 1 and token.startswith('"') and token.endswith('"'):
        return token[1:-1].replace('""', '"').encode("ascii")
    value = number(token, symbols)
    return value.to_bytes(width, "big", signed=value < 0)


class RetailData:
    def __init__(self, source, symbols=None):
        self.symbols = symbols
        self.rows = sorted(
            (int(m[4], 16), m[1].upper(), WIDTH[m[2].upper()], m[3])
            for line in source.read_text().splitlines()
            if (m := DATA.match(line))
        )

    def read(self, start, length):
        end = start + length
        data = bytearray()
        for i, (address, directive, width, operands) in enumerate(self.rows):
            if address >= end:
                break
            if i + 1 < len(self.rows) and self.rows[i + 1][0] <= start:
                continue
            items = OPERAND.findall(operands)
            size = (number(items[0], self.symbols) * width if directive == "DS" else
                    sum(len(item.strip()[1:-1].replace('""', '"'))
                        if width == 1 and item.strip().startswith('"') else width
                        for item in items))
            row_end = address + size
            if row_end <= start:
                continue
            offset = max(0, start - address)
            if address + offset != start + len(data):
                raise ValueError(f"gap or overlap in listing at 0x{start + len(data):X}")
            if directive == "DS":
                row = bytes(size)
            else:
                row = b"".join(constant(item, width, self.symbols) for item in items)
            data.extend(row[offset : min(len(row), end - address)])
        if len(data) != length:
            raise ValueError(f"incomplete listing data in 0x{start:X}..0x{end:X}")
        return bytes(data)
