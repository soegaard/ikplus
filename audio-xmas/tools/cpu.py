"""Small in-memory 68000 harness for inspecting the ADF's original code."""

from ctypes import (
    CDLL, POINTER, Structure, addressof, c_char_p, c_int, c_uint32, c_uint8,
    create_string_buffer, memmove, string_at,
)
from dataclasses import dataclass
from struct import pack, unpack_from


REGISTERS = {f"d{i}": i for i in range(8)} | {f"a{i}": i+8 for i in range(8)}
REGISTERS |= {"pc": 16, "sr": 17, "sp": 15}
STOP = 0x800
CORE = None


class Event(Structure):
    _fields_ = [(name, c_uint32) for name in ("address", "value", "size", "pc", "cycle")]


def load_core(path):
    global CORE
    CORE = CDLL(str(path))
    CORE.get_ram.restype = POINTER(c_uint8)
    CORE.get_events.restype = POINTER(Event)
    CORE.m68k_disassemble.argtypes = [c_char_p, c_uint32, c_uint32]
    CORE.get_current_register.argtypes = [c_int]
    CORE.get_current_register.restype = c_uint32
    CORE.m68k_set_reg.argtypes = [c_int, c_uint32]
    CORE.run_cpu.argtypes = [c_int, c_uint32, c_uint32, c_int, c_int, c_int]
    CORE.get_trace_entry.argtypes = [c_uint32]
    CORE.get_trace_entry.restype = c_uint32


class Cpu:
    def __init__(self, library):
        load_core(library)
        CORE.reset_cpu()
        self.address = addressof(CORE.get_ram().contents)
        self.load(STOP, b"\x4e\x71")

    def load(self, address, data):
        assert 0 <= address and address+len(data) <= 0x1000000
        memmove(self.address+address, bytes(data), len(data))

    def read(self, address, size):
        assert 0 <= address and address+size <= 0x1000000
        return string_at(self.address + address, size)

    def long(self, address):
        return int.from_bytes(self.read(address, 4), "big")

    def word(self, address):
        return int.from_bytes(self.read(address, 2), "big")

    def put(self, address, n, size=4):
        self.load(address, (n % (1 << (size*8))).to_bytes(size, "big"))

    def get(self, reg):
        return CORE.get_current_register(REGISTERS[reg])

    def set(self, **registers):
        for reg, value in registers.items():
            CORE.m68k_set_reg(REGISTERS[reg], value)

    def run(self, n, stop=STOP, alternate=0xffffffff, trace=False, log=False, raster=False):
        return CORE.run_cpu(n, stop, alternate, trace, log, raster)

    def call(self, entry, n=1_000_000, trace=False, log=False, raster=False, **registers):
        stack = registers.pop("sp", 0xfe0000) - 4
        self.put(stack, STOP)
        self.set(pc=entry, sp=stack, **registers)
        return self.run(n, trace=trace, log=log, raster=raster)

    def events(self):
        table = CORE.get_events()
        return [
            (e.address, e.value, e.size, e.pc, e.cycle)
            for e in (table[i] for i in range(CORE.get_event_count()))
        ]

    def traced(self, last=36):
        count = CORE.get_trace_count()
        return [CORE.get_trace_entry(i) for i in range(max(0,count-last),count)]

    def disasm(self, address, end):
        buf = create_string_buffer(256)
        while address < end:
            size = CORE.m68k_disassemble(buf, address, 1) & 0xffff
            assert 0 < size <= 20
            yield (address, self.read(address,size).hex(),buf.value.decode("ascii"))
            address += size


@dataclass
class Hunk:
    base: int
    tag: int
    size: int
    data: bytes


def load_seg(cpu, data, first_base):
    offset = 0

    def read_long():
        nonlocal offset
        n = unpack_from(">I", data, offset)[0]
        offset += 4
        return n

    assert read_long() == 0x3f3
    while names := read_long():
        offset += 4*names
    total, first, last = [read_long() for _ in range(3)]
    assert 0 <= first <= last < total
    sizes = []
    for _ in range(first,last+1):
        sz = read_long()
        assert sz >> 30 != 3
        sizes.append(4*(sz & 0x3fffffff))
    bases = [first_base]
    for size in sizes[:-1]:
        bases.append((bases[-1] + size + 0xfff) & ~0xfff)
    hunks = []
    for i, (base, size) in enumerate(zip(bases, sizes)):
        typ = read_long() & 0x3fffffff
        words = read_long() & 0x3fffffff
        assert typ in (0x3e9,0x3ea,0x3eb) and words*4 <= size
        payload = data[offset:offset + words*4] if typ != 0x3eb else b""
        offset += len(payload)
        assert size <= 0xa0000
        cpu.put(base-8, size + 8)
        cpu.put(base-4, (bases[i+1]-4) >> 2 if i+1 < len(bases) else 0)
        cpu.load(base, payload)
        hunks.append(Hunk(base,typ,size,payload))
        while (kind := read_long()) != 0x3f2:
            if kind == 0x3ec:  # HUNK_RELOC32
                while count := read_long():
                    destination = bases[read_long()-first]
                    for _ in range(count):
                        slot = base + read_long()
                        assert base <= slot < base+size-3
                        cpu.put(slot, cpu.long(slot) + destination)
            elif kind in (0x3f1,0x3f0):  # Debug or symbolic labels
                count = read_long()
                if kind == 0x3f1:
                    offset += count * 4
                else:
                    while count:
                        offset += count * 4 + 4
                        count = read_long()
            else:
                raise ValueError(f"Unexpected hunk {kind:x} at {offset-4:x}")
    assert offset == len(data), (offset,len(data))
    return hunks
