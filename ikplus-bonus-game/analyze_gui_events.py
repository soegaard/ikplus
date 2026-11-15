#!/usr/bin/env python3
"""Summarize IK+ Stage 12's opt-in Racket GUI event CSV traces.

Usage: python3 analyze_gui_events.py windowed.csv fullscreen.csv
Only standard-library modules are required.
"""

import argparse
import csv
import math
from pathlib import Path


def percentile(data, fraction):
    if not data:
        return None
    ordered = sorted(data)
    return ordered[max(0, math.ceil(fraction * len(ordered)) - 1)]


def ms(value):
    return "n/a" if value is None else f"{value:.2f} ms"


def load_trace(path):
    with path.open(newline="") as stream:
        reader = csv.DictReader(stream)
        expected = {"start_ms", "end_ms", "duration_ms", "source", "name"}
        if not expected <= set(reader.fieldnames or ()):
            raise ValueError(f"{path}: missing fields {expected - set(reader.fieldnames or ())}")
        events = []
        for row in reader:
            events.append({
                "start": float(row["start_ms"]),
                "end": float(row["end_ms"]),
                "duration": float(row["duration_ms"]),
                "source": row["source"],
                "name": row["name"],
                "player_codes": [row.get(f"input_p{i}_code") for i in range(1, 4)],
                "input_age": row.get("input_age_ms"),
            })
    return sorted(events, key=lambda e: (e["start"], e["end"]))


def consecutive_intervals(events, attribute):
    return [max(0.0, right[attribute] - left[attribute])
            for left, right in zip(events, events[1:])]


def request_to_render_gaps(events, renders):
    """Approximate latency from earliest unserviced request to callback entry.

    Racket/Skia can coalesce redraw requests; this is not an OS presentation
    latency measurement.
    """
    requests = [e for e in events
                if e["source"] == "ikplus" and e["name"] == "request-render"]
    gaps = []
    cursor = 0
    pending = []
    for render in renders:
        while cursor < len(requests) and requests[cursor]["start"] <= render["start"]:
            pending.append(requests[cursor]["start"])
            cursor += 1
        if pending:
            gaps.append(max(0.0, render["start"] - pending[0]))
            pending = []
    return gaps


def show_stat(label, data):
    print(f"  {label}: n={len(data)}, p95={ms(percentile(data, .95))}, "
          f"max={ms(max(data) if data else None)}")


def report(path):
    events = load_trace(path)
    restart_markers = [e["start"] for e in events
                       if e["source"] == "ikplus" and e["name"] == "game-restart"]
    if restart_markers:
        # Only count events after the last R, excluding initialization and GC.
        cutoff = restart_markers[-1]
        events = [e for e in events if e["start"] >= cutoff]
    gui = [e for e in events if e["source"] == "racket-gui"]
    app = [e for e in events if e["source"] == "ikplus"]
    renders = [e for e in app if e["name"] in ("render-gpu", "render-raster")]
    timers = [e for e in app if e["name"] == "timer-notify"]
    diagnostics = [e for e in app if e["name"] == "diagnostics-refresh"]

    print(f"\n{path}:")
    print(f"  Records: {len(events)} ({len(gui)} Racket GUI events; {len(app)} IK+ spans)")
    print(f"  After last R: {'yes' if restart_markers else 'no (includes startup)'}")
    if events:
        print(f"  Captured interval: {(max(e['end'] for e in events) - events[0]['start']) / 1000:.1f} s")
    show_stat("Render callback intervals", consecutive_intervals(renders, "start"))
    show_stat("Render callback work", [e["duration"] for e in renders])
    show_stat("Timer callback intervals", consecutive_intervals(timers, "start"))
    show_stat("Timer callback work", [e["duration"] for e in timers])
    show_stat("Request-to-render estimate", request_to_render_gaps(app, renders))
    show_stat("Diagnostics callback work", [e["duration"] for e in diagnostics])
    show_stat("Racket GUI handler work", [e["duration"] for e in gui])
    input_ticks = [e for e in app if e["name"] == "input-tick"]
    if input_ticks:
        ages = [float(e["input_age"]) for e in input_ticks if e["input_age"]]
        show_stat("Sample age at model tick", ages)
        for slot in range(3):
            codes = [int(e["player_codes"][slot]) for e in input_ticks if e["player_codes"][slot]]
            if codes:
                print(f"  P{slot+1} input: {len(codes)} ticks, {sum(c != 15 for c in codes)} non-neutral")

    if gui:
        print("  Longest Racket GUI event handlers:")
        for e in sorted(gui, key=lambda x: x["duration"], reverse=True)[:8]:
            print(f"    {e['duration']:7.2f} ms  {e['name']}")
    else:
        print("  NOTE: No native Racket GUI events received; application spans remain usable.")
    if len(events) >= 16384:
        print("  NOTE: Bounded ring reached capacity; only its most recent events were saved.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("traces", metavar="CSV", type=Path, nargs="+")
    args = parser.parse_args()
    for path in args.traces:
        report(path)


if __name__ == "__main__":
    main()
