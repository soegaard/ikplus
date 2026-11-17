"""Convert the captured Xmas Lemmings '91 Rudolph score to a four-channel MOD."""

import argparse
import gzip
from hashlib import sha256
import json
from pathlib import Path
import struct


DATA = Path(__file__).resolve().parents[1] / "data"
PAL_CPU = 7_093_790
DMA = 0xDFF096
AUD = 0xDFF0A0
PATTERN_ROWS = 64
CHANNELS = 4
SAMPLE_SLOTS = 31


def read_samples(instruments):
    samples = {}
    for entry in instruments:
        name = entry["filename"]
        slot = entry["slot"]
        if Path(name).name != name or slot not in range(1, SAMPLE_SLOTS + 1) or slot in samples:
            raise ValueError(f"Invalid sample {name!r} in slot {slot}")
        iff = (DATA / "samples" / name).read_bytes()
        if (iff[:4] != b"FORM" or iff[8:12] != b"8SVX"
                or len(iff) != entry["size"]
                or sha256(iff).hexdigest() != entry["sha256"]
                or struct.unpack_from(">I", iff, 4)[0] + 8 != len(iff)):
            raise ValueError(f"Sample {name!r} differs from the capture")
        chunks = {}
        offset = 12
        while offset < len(iff):
            tag, size = struct.unpack_from(">4sI", iff, offset)
            first = offset + 8
            end = first + size
            if end > len(iff):
                raise ValueError(f"Truncated {tag!r} chunk in {name}")
            chunks[tag] = (first, iff[first:end])
            offset = end + (size & 1)
        _, vhdr = chunks[b"VHDR"]
        once, repeat, _, _, octaves, compression, _ = struct.unpack(">IIIHBBI", vhdr)
        first, body = chunks[b"BODY"]
        if (repeat or octaves != 1 or compression or once % 2
                or not 0 < once <= min(len(body), 0x1FFFE)):
            raise ValueError(f"Expected a one-shot, signed 8-bit sample in {name}")
        samples[slot] = (name, entry["address"] + first, body[:once])
    return samples


def rows_from_trace(trace, samples):
    by_address = {address: (slot, len(body) // 2)
                  for slot, (_, address, body) in samples.items()}
    events = trace["event_trace"]
    first = next(tick for tick, address, value, *_ in events
                 if address == DMA and value & 0x8000 and value & 0xF)
    length = trace["loop_interrupts"]
    registers = [{} for _ in range(CHANNELS)]
    rows = [{}, {}]
    period_writes = set()
    volumes = set()
    for tick, address, value, size, *_ in events:
        if tick < first:
            continue
        if tick >= first + 2 * length:
            break
        if address == DMA:
            if size != 2 or value & ~0x8007:
                raise ValueError("The score must use voices 0–2")
            for voice in range(3):
                if not value & (1 << voice):
                    continue
                if value & 0x8000:
                    reg = registers[voice]
                    slot, words = by_address[reg[0]]
                    period = reg[6]
                    if reg[4] != words or not 0 < period <= 0xFFF:
                        raise ValueError(f"Unexpected sample length or period at tick {tick}")
                    period_writes.remove((tick, voice))
                    cell = (slot, period, 0, 0)
                else:
                    cell = (0, 0, 0xC, 0)
                repeat, row = divmod(tick - first, length)
                index = (row, voice)
                if index in rows[repeat]:
                    raise ValueError(f"Multiple actions in the same MOD cell at tick {tick}")
                rows[repeat][index] = cell
        elif AUD <= address < AUD + 16 * CHANNELS:
            voice, register = divmod(address - AUD, 16)
            if (register, size) not in {(0, 4), (4, 2), (6, 2), (8, 2)}:
                raise ValueError(f"Unexpected Paula register at {address:#x}")
            registers[voice][register] = value
            if register == 6:
                period_writes.add((tick, voice))
            if register == 8:
                volumes.add(value)
        else:
            raise ValueError(f"Unexpected write at {address:#x}")
    if period_writes or len(volumes) != 1:
        raise ValueError("The converter expects pitch changes on note starts and a constant volume")
    attacks = sum(sample != 0 for sample, _, _, _ in rows[0].values())
    if attacks != trace["attack_events_per_loop"] or rows[0] != rows[1]:
        raise ValueError("Captured loops differ")
    volume = volumes.pop()
    if not 0 <= volume <= 64:
        raise ValueError("MOD volume out of range")
    return rows[0], length, attacks, volume


def build_mod(trace, samples):
    rows, length, attacks, volume = rows_from_trace(trace, samples)
    patterns = (length + PATTERN_ROWS - 1) // PATTERN_ROWS
    tempo = round(2.5 * PAL_CPU / (10 * (trace["timer_latch"] + 1)))
    if not 1 <= patterns <= 128 or not 32 <= tempo <= 255:
        raise ValueError("Loop does not fit in a ProTracker MOD")
    # An interrupt becomes one row. The score leaves voice 3 free for tempo
    # and the order jump, and the first note has a free effect column.
    sample, period, effect, param = rows[(0, 0)]
    if effect or param:
        raise ValueError("The first note's effect column is already used")
    rows[(0, 0)] = (sample, period, 0xF, 1)
    rows[(0, 3)] = (0, 0, 0xF, tempo)
    rows[(length - 1, 3)] = (0, 0, 0xB, 0)

    headers = bytearray(b"Rudolph - Xmas 91".ljust(20, b"\0"))
    pcm = bytearray()
    for slot in range(1, SAMPLE_SLOTS + 1):
        name, _, body = samples.get(slot, ("", None, b""))
        headers.extend(struct.pack(">22sHBBHH", name.encode("ascii"), len(body) // 2,
                                   0, volume if body else 0, 0, 1))
        pcm.extend(body)
    headers.extend(bytes((patterns, 0x7F)))
    headers.extend(bytes(range(patterns)).ljust(128, b"\0"))
    headers.extend(b"M.K.")
    grid = bytearray(patterns * PATTERN_ROWS * CHANNELS * 4)
    for (row, voice), (sample, period, effect, param) in rows.items():
        offset = (row * CHANNELS + voice) * 4
        grid[offset:offset + 4] = bytes(((sample & 0xF0) | (period >> 8), period & 0xFF,
                                        ((sample & 0xF) << 4) | effect, param))
    return headers + grid + pcm, attacks, 2.5 * length / tempo


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    with gzip.open(DATA / "paula-trace.json.gz", "rt", encoding="utf-8") as source:
        trace = json.load(source)
    if trace["schema"] != 1 or trace["verified_repeats"] < 1:
        raise ValueError("Expected a verified repeating Paula trace")
    module, attacks, seconds = build_mod(trace, read_samples(trace["instruments"]))
    args.output.write_bytes(module)
    print(f"{args.output} — {len(module)} bytes, {attacks} sample starts, {seconds:.3f} seconds")


if __name__ == "__main__":
    main()
