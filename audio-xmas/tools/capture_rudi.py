"""Recreate the music assets and register trace from the supplied Xmas '91 ADF."""

import argparse
import gzip
from hashlib import sha256
import json
from pathlib import Path

from cpu import Cpu
from extract_adf import bytekiller, files_from_adf
from unpack_demo import unpack


SOUND_PLAYER = 0x74aca
SCORE_ADDRESS = 0x53ad0
LEVEL_DATA = 0x82034
INSTRUMENT_NAMES = 0x83d6c
TRACK_CATALOG = 0x83e2c
SAMPLE_POINTERS = 0x760f2
SONG_STATE = 0x7573c + 0x214 + 60  # The game's song index is 1.
SILENCE = 0x8bcf0


def invoke(cpu, entry, **registers):
    result = cpu.call(entry, n=500_000, log=True, trace=True, **registers)
    if result != 1:
        raise ValueError(f"SoundPlayer call {entry:#x} stopped at {cpu.get('pc'):#x}")
    return cpu.events()


def load_song(cpu, files):
    leveldata = bytekiller(files["leveldata"][1])
    cpu.load(LEVEL_DATA, leveldata)
    name = cpu.read(TRACK_CATALOG, 12).split(b"\0", 1)[0].decode("ascii")
    if name != "rudi":
        raise ValueError(f"Expected the 1991 demo's rudi score, got {name!r}")
    packed = files[name][1]
    score = bytekiller(packed)
    cpu.load(SCORE_ADDRESS, score)
    sample_addr = (SCORE_ADDRESS + len(score) + 1) & ~1
    previous_sample = 0
    instruments = []
    samples = {}
    positions = cpu.read(TRACK_CATALOG+12, 16)
    for slot, index in enumerate(positions, 1):
        if index:
            entry = cpu.read(INSTRUMENT_NAMES+(index-1)*12, 12)
            if entry[-1]:
                raise ValueError("Expected an uncompressed instrument file")
            sample_name = entry.split(b"\0", 1)[0].decode("ascii")
            filename, data = files[sample_name.casefold()]
            if data[:4] != b"FORM" or data[8:12] != b"8SVX":
                raise ValueError(f"Expected an IFF 8SVX sample in {filename!r}")
            cpu.load(sample_addr, data)
            previous_sample = sample_addr
            instruments.append({
                "slot": slot, "filename": filename, "address": sample_addr,
                "size": len(data), "sha256": sha256(data).hexdigest(),
            })
            samples[filename] = data
            sample_addr = (sample_addr + len(data) + 1) & ~1
        cpu.put(SAMPLE_POINTERS+(slot-1)*4, previous_sample)
    cpu.put(SAMPLE_POINTERS+len(positions)*4, 0)

    invoke(cpu, SOUND_PLAYER, d0=0, a0=SILENCE)
    invoke(cpu, SOUND_PLAYER+8, d0=1, a0=SAMPLE_POINTERS)
    invoke(cpu, SOUND_PLAYER+12, d0=1, a2=SCORE_ADDRESS)
    invoke(cpu, SOUND_PLAYER+24, d0=1)
    timer = cpu.read(0xbfe401, 1)[0] + 256*cpu.read(0xbfe501, 1)[0]
    return {"rudi": score, "rudi.byte-killer": packed, "leveldata": leveldata}, samples, instruments, timer


def record(cpu, instruments, latch):
    events, starts, attacks, restarts = [], [], [], []
    registers = {}
    prior = None
    count = 7000
    for tick in range(count):
        for address, value, size, pc, cycle in invoke(cpu, SOUND_PLAYER+64):
            if 0xdff0a0 <= address < 0xdff0e0:
                channel, reg = divmod(address-0xdff0a0, 16)
                registers[channel, reg] = value
            elif address == 0xdff096 and value & 0x8000:
                for channel in range(3):
                    if value & (1 << channel):
                        attacks.append((tick, channel, *(registers[channel,r] for r in (0,4,6,8))))
            events.append((tick, address, value, size, pc, cycle))
        position = tuple(cpu.long(SONG_STATE+14*voice)-SCORE_ADDRESS for voice in range(3))
        if position != prior:
            if position == (3, 3, 3):
                starts.append(tick)
            if position == (-9, -9, -9) and prior is not None:
                restarts.append(tick)
        prior = position

    if len(starts) != 3 or len(restarts) != 2:
        raise ValueError(f"Expected two complete loops from SoundPlayer, got {starts} and {restarts}")
    period = starts[1]-starts[0]
    first, second = [[(tick-start, *rest) for tick,*rest in attacks if start <= tick < start+period]
                     for start in starts[:2]]
    if first != second or period != starts[2]-starts[1] or period != restarts[1]-restarts[0]:
        raise ValueError("The second pass differed from the first")
    return dict(schema=1, score="rudi", score_address=SCORE_ADDRESS, instruments=instruments,
                event_trace=events, timer_latch=latch, loop_interrupts=period,
                row_zero_ticks=starts, restart_ticks=restarts, verified_repeats=2,
                interrupts=count, attack_events_per_loop=len(first))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("adf", type=Path)
    parser.add_argument("--core", type=Path, required=True)
    parser.add_argument("--output-dir", type=Path, required=True)
    args = parser.parse_args()
    files = files_from_adf(args.adf)
    cpu = Cpu(args.core.resolve())
    unpack(cpu, files["demo"][1], files["libs/explode.library"][1])
    score, samples, instruments, timer = load_song(cpu, files)
    trace = record(cpu, instruments, timer)

    output = args.output_dir
    output.mkdir(parents=True, exist_ok=False)
    (output / "samples").mkdir()
    for name, data in score.items():
        (output / name).write_bytes(data)
    for name, data in samples.items():
        (output / "samples" / name).write_bytes(data)
    trace["source_adf_sha256"] = sha256(args.adf.read_bytes()).hexdigest()
    packed = gzip.compress(json.dumps(trace, separators=(",", ":")).encode(), mtime=0)
    (output / "paula-trace.json.gz").write_bytes(packed)
    print(f'Recorded {trace["verified_repeats"]} matching passes, '
          f'{trace["loop_interrupts"]} CIA interrupts and '
          f'{trace["attack_events_per_loop"]} sample starts per pass.')


if __name__ == "__main__":
    main()
