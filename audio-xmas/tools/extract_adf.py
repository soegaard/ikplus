"""Read the Amiga OFS disk and unpack its ByteKiller music files."""

from functools import reduce
from operator import xor
from pathlib import Path
from struct import unpack


def files_from_adf(path):
    disk = Path(path).read_bytes()
    if len(disk) != 901120 or disk[:4] != b"DOS\0":
        raise ValueError("Expected a standard 880 KiB Amiga OFS floppy image")
    file_data = {}
    visited = set()

    def block(number):
        if not 2 <= number < len(disk) // 512:
            raise ValueError(f"Invalid disk block {number}")
        raw = disk[number*512:(number+1)*512]
        words = unpack(">128I", raw)
        if sum(words) & 0xffffffff:
            raise ValueError(f"Checksum error in disk block {number}")
        return raw, words

    def contents(parent, first, length):
        data = bytearray()
        sequence = 1
        while first:
            raw, w = block(first)
            if w[:3] != (8, parent, sequence) or not 0 < w[3] <= 488:
                raise ValueError(f"Invalid OFS data block {first}")
            data.extend(raw[24:24+w[3]])
            if len(data) > length:
                raise ValueError(f"Invalid file length in block {parent}")
            sequence += 1
            first = w[4]
        if len(data) != length:
            raise ValueError(f"Incomplete file in block {parent}")
        return bytes(data)

    def directory(address, prefix):
        _, w = block(address)
        if w[0] != 2:
            raise ValueError(f"Invalid directory block {address}")
        for start in w[6:78]:
            while start:
                if start in visited:
                    raise ValueError(f"Repeated file header {start}")
                visited.add(start)
                raw, h = block(start)
                length = raw[432]
                name = raw[433:433+length].decode("latin-1")
                if h[0] != 2 or h[125] != address or not 0 < length <= 30 or "/" in name:
                    raise ValueError(f"Invalid file header {start}")
                filename = prefix + name
                if h[-1] == 2:
                    directory(start, filename + "/")
                elif h[-1] == 0xfffffffd:
                    file_data[filename.casefold()] = (filename, contents(start, h[4], h[81]))
                else:
                    raise ValueError(f"Unexpected Amiga file type in block {start}")
                start = h[124]

    directory(int.from_bytes(disk[8:12], "big"), "")
    return file_data


def bytekiller(data):
    if len(data) < 12 or len(data) % 4:
        raise ValueError("Expected a ByteKiller data stream")
    words = unpack(f">{len(data)//4}I", data)
    if words[-2] != reduce(xor, words[:-2], 0):
        raise ValueError("ByteKiller checksum differs")
    if not 0 < words[-1] <= 1024*1024:
        raise ValueError("Unreasonable decoded length")
    result = bytearray(words[-1])
    index = len(words) - 3
    buffer = words[index]
    if not buffer:
        raise ValueError("ByteKiller stream has no anchor bit")
    available = buffer.bit_length() - 1
    buffer &= (1 << available) - 1

    def read(bits):
        nonlocal index, buffer, available
        value = 0
        for _ in range(bits):
            if not available:
                index -= 1
                if index < 0:
                    raise ValueError("ByteKiller input exhausted")
                buffer = words[index]
                available = 32
            value = (value << 1) | (buffer & 1)
            buffer >>= 1
            available -= 1
        return value

    position = len(result)
    while position:
        long = read(1)
        command = read(2 if long else 1)
        literal = (long, command) in {(0, 0), (1, 3)}
        if literal:
            count = read(8 if long else 3) + (9 if long else 1)
        else:
            if not long:
                count, width = 2, 8
            elif command < 2:
                count, width = 3 + command, 9 + command
            else:
                count, width = read(8) + 1, 12
            offset = read(width)
            if not 0 < offset <= len(result)-position:
                raise ValueError("Invalid ByteKiller back-reference")
        if count > position:
            raise ValueError("ByteKiller output overrun")
        for _ in range(count):
            position -= 1
            result[position] = read(8) if literal else result[position+offset]
    if index != 0 or buffer:
        raise ValueError("ByteKiller stream did not end at the expected boundary")
    return bytes(result)
