"""Render the SoundPlayer's Paula register trace to stereo PCM."""

from array import array
import argparse
from dataclasses import dataclass
import gzip
from hashlib import sha256
from pathlib import Path
import json
import sys
import wave


# PAL 68000 at twice the Paula clock. CIA timers count one E-clock per
# ten processor clocks. Each Paula sample is held for one programmed period.
PAL_CPU = 7_093_790
RATE = 48_000
DMA_ADDRESS = 0xdff096
AUDIO_BASE = 0xdff0a0


@dataclass
class Channel:
    memory: bytes
    location: int = 0
    words: int = 1
    period: int = 428
    volume: int = 0
    position: int = 0
    end: int = 0
    held_sample: int = 0
    remaining: int = 0
    enabled: bool = False

    def fetch(self):
        if self.position == self.end:
            self.position = self.location & 0xfffffe
            self.end = self.position + 2 * (self.words or 65536)
            if not 0 <= self.position < self.end <= len(self.memory):
                raise ValueError(f"Sample outside the ADF memory image at {self.position:#x}")
        value = self.memory[self.position]
        self.position += 1
        self.held_sample = value if value < 128 else value - 256
        self.remaining = self.period * 2 * RATE

    def dma(self, enabled):
        if self.enabled == enabled:
            return
        self.enabled = enabled
        if enabled:
            self.position = self.end = 0
            self.fetch()

    def write(self, register, value, size):
        if register == 0 and size == 4:
            self.location = value
        elif register == 0 and size == 2:
            self.location = (self.location & 0xffff) | (value << 16)
        elif register == 2 and size == 2:
            self.location = (self.location & 0xffff0000) | value
        elif register == 4:
            self.words = value
        elif register == 6:
            self.period = value or 65536
        elif register == 8:
            self.volume = 64 if value & 64 else value & 63
        else:
            raise ValueError(f"Unhandled Paula register {register:x}, size {size}")

    def integrate(self, interval):
        if not self.enabled:
            return 0
        area = 0
        while interval:
            held = min(interval, self.remaining)
            area += held * self.held_sample * self.volume
            self.remaining -= held
            if not self.remaining:
                self.fetch()
            interval -= held
        return area


def get_score_span(trace, tick_size):
    first_dma = next(e for e in trace["event_trace"]
                     if e[1] == DMA_ADDRESS and e[2] & 0x8000 and e[2] & 7)
    row_zero = trace["row_zero_ticks"]
    assert len(row_zero) == trace["verified_repeats"] + 1
    loop_ticks = row_zero[1] - row_zero[0]
    assert loop_ticks == trace["loop_interrupts"]
    for repeat in range(1, len(row_zero)):
        assert row_zero[repeat] - row_zero[repeat-1] == loop_ticks
        repeat_dma = next(e for e in trace["event_trace"]
                          if e[0] == first_dma[0] + repeat*loop_ticks and e[1:4] == first_dma[1:4])
        assert abs(repeat_dma[5] - first_dma[5]) < 4
    return first_dma[0] * tick_size + first_dma[5], loop_ticks * tick_size


def render(trace, memory, loops):
    channels = [Channel(memory) for _ in range(4)]
    tick_size = (trace["timer_latch"] + 1) * 10
    start_cycles, duration_cycles = get_score_span(trace, tick_size)
    scheduled = [((tick*tick_size+cycle)*RATE,address,value,size)
                 for tick,address,value,size,pc,cycle in trace["event_trace"]]
    assert all(a[0] <= b[0] for a,b in zip(scheduled,scheduled[1:]))

    def apply(address, value, size):
        if address == DMA_ADDRESS:
            for i in range(4):
                if value & (1 << i):
                    channels[i].dma(bool(value & 0x8000))
        elif AUDIO_BASE <= address < AUDIO_BASE + 0x40:
            channel, register = divmod(address - AUDIO_BASE, 16)
            channels[channel].write(register, value, size)
        elif address == 0xdff09e:
            raise ValueError("Audio modulation requires a Paula modulation model")

    def sum_audio(interval):
        return (channels[0].integrate(interval) + channels[3].integrate(interval),
                channels[1].integrate(interval) + channels[2].integrate(interval))

    # Retain the startup writes so the first sample has the original
    # address, pitch and volume. Begin the delivered clip at the first note.
    event_index = 0
    time = 0
    preroll = start_cycles * RATE
    while scheduled[event_index][0] < preroll:
        when,address,value,size = scheduled[event_index]
        sum_audio(when-time)
        apply(address,value,size)
        time = when
        event_index += 1
    sum_audio(preroll-time)
    time = preroll
    count = round(duration_cycles * loops * RATE / PAL_CPU)
    output = array("h")
    for _ in range(count):
        end = time + PAL_CPU
        left = right = 0
        while scheduled[event_index][0] < end:
            when,address,value,size = scheduled[event_index]
            l, r = sum_audio(when - time)
            left += l
            right += r
            apply(address,value,size)
            time = when
            event_index += 1
        l, r = sum_audio(end - time)
        output.append(round((left+l)/PAL_CPU))
        output.append(round((right+r)/PAL_CPU))
        time = end
    # Retain stereo balance at a comfortable audition level.
    peak = max(map(abs,output))
    assert peak > 1000
    master = 26000 / peak
    normalized = array("h", (round(sample * master) for sample in output))
    if sys.byteorder != "little":
        normalized.byteswap()
    return normalized, count, peak


def sample_memory(trace, directory):
    # Register writes refer to addresses in the original player's memory.
    # The sample bank and a two-byte zero sample are sufficient for the mix.
    memory = bytearray(0x90000)
    for row in trace["instruments"]:
        filename = row["filename"]
        if Path(filename).name != filename:
            raise ValueError(f"Invalid sample name {filename!r}")
        data = (directory / filename).read_bytes()
        low = row["address"]
        high = low + len(data)
        if len(data) != row["size"] or sha256(data).hexdigest() != row["sha256"]:
            raise ValueError(f"Sample {filename} differs from the original capture")
        if not 0 <= low < high <= len(memory):
            raise ValueError(f"Sample {filename} lies outside the address space")
        memory[low:high] = data
    return memory


def main():
    data = Path(__file__).resolve().parent / "data"
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--loops", type=int, choices=(1, 2), default=1)
    parser.add_argument("--output", type=Path, required=True,
                        help="Destination WAV file")
    args = parser.parse_args()
    with gzip.open(data / "paula-trace.json.gz", "rt", encoding="utf-8") as stream:
        trace = json.load(stream)
    if trace["schema"] != 1 or trace["verified_repeats"] < args.loops:
        raise ValueError("Unsupported Paula trace")
    memory = sample_memory(trace, data / "samples")
    audio, frames, peak = render(trace, memory, args.loops)
    with wave.open(str(args.output), "wb") as out:
        out.setnchannels(2)
        out.setsampwidth(2)
        out.setframerate(RATE)
        out.writeframes(audio.tobytes())
    print(f"Rendered {args.loops} pass(es), {frames/RATE:.3f} seconds "
          f"at 48 kHz, {frames} frames, pre-normalization peak {peak}")


if __name__ == "__main__":
    main()
