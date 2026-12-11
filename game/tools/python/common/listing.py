"""Read verified R66 table/opcode windows and decode Amiga planar artwork.

Only the documented overlapping table windows admit instruction bytes.
The source reader rejects gaps and overlapping bytes instead of filling them.
"""
import hashlib
import re
from common.retail_data import RetailData

REFERENCE = "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d"

# The original indexes some of these windows with a full byte, even when the
# nominal table is shorter. Only those reachable address windows admit opcodes.
ALIAS_CODE = ((0x73DE, 0x7427), (0x7666, 0x768D),
              (0x98F8, 0x99A2), (0xA110, 0xA11C))
OPCODE = re.compile(r";([a-f\d]{5,6}): ([a-f\d]+)\s*$", re.I)
ADDRESS = re.compile(r";([a-f\d]{5,6})(?=[:\s]|$)", re.I)
LABEL = re.compile(r"^([A-Za-z_]\w*):\s*$")
COPPER_OPERAND = re.compile(r"\b(color|bplpt)\+\$([0-9a-f]+)\b", re.I)
COPPER_REGISTERS = {"color": 0x180, "bplpt": 0xE0, "bplcon0": 0x100,
                    "diwstrt": 0x8E, "diwstop": 0x90, "intreq": 0x9C,
                    "INTF_SETCLR+INTF_COPER": 0x8010}


def sha(data):
    return hashlib.sha256(data).hexdigest()


def require(condition, message):
    if not condition:
        raise ValueError(message)


def listing_reader(path):
    source = path.read_text()
    labels, pending, opcodes = {}, [], {}
    for line in source.splitlines():
        if label := LABEL.match(line):
            pending.append(label[1])
        if address := ADDRESS.search(line):
            for name in pending:
                labels[name] = int(address[1], 16)
            pending.clear()
        if encoded := OPCODE.search(line):
            address = int(encoded[1], 16)
            if any(lo <= address < hi for lo, hi in ALIAS_CODE):
                for index, byte in enumerate(bytes.fromhex(encoded[2]), address):
                    require(index not in opcodes, "overlapping retail opcodes")
                    opcodes[index] = byte
    # The scene list uses documented hardware register names in its words.
    labels.update(COPPER_REGISTERS)
    reader = RetailData(path, labels)
    reader.rows = [
        (addr, directive, width,
         COPPER_OPERAND.sub(lambda m: "$%x" % (COPPER_REGISTERS[m[1].lower()] + int(m[2], 16)), operands)
         if 0xBF0 <= addr < 0xE74 else operands)
        for addr, directive, width, operands in reader.rows
    ]

    def read(start, size):
        end = start + size
        pieces = []
        for lo, hi in ALIAS_CODE:
            if start >= hi or lo >= end:
                continue
            if start < lo:
                pieces.append(reader.read(start, lo - start))
                start = lo
            stop = min(hi, end)
            pieces.append(bytes(opcodes[address] for address in range(start, stop)))
            start = stop
        if start < end:
            pieces.append(reader.read(start, end - start))
        return b"".join(pieces)

    return read


def prepared_bitmap(packed):
    """Convert the packed 16-pixel groups to four scanline planes."""
    return b"".join(packed[i:i + 2]
                    for row in range(200)
                    for plane in range(4)
                    for group in range(20)
                    for i in (row * 160 + 2 * (group * 4 + plane),))


def indices(words):
    return bytes(sum(((word >> bit) & 1) << plane
                     for plane, word in enumerate(words))
                 for bit in range(15, -1, -1))
