#!/usr/bin/env python3
"""Build a checked, sparse Amiga music image from the R66 listing or image."""

from common.paths import GAME_ROOT, TOOL_ROOT
import argparse
import hashlib
import json
import re
from pathlib import Path

from common.retail_data import RetailData

ROOT = GAME_ROOT
R66 = ROOT.parent / "amiga" / "ikplus-amiga-source-r66"
ORIGIN = 0x600
IMAGE_HASH = "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d"
LABEL = re.compile(r"^([A-Za-z_][A-Za-z_0-9]*):\s*$")
ADDRESS = re.compile(r";([0-9a-fA-F]{5,6})(?=[:\s]|$)")


def sha(data):
    return hashlib.sha256(data).hexdigest()


def source_symbols(source):
    labels = {}
    pending = []
    for line in source.read_text().splitlines():
        label = LABEL.match(line)
        if label:
            pending.append(label.group(1))
        address = ADDRESS.search(line)
        if address:
            value = int(address.group(1), 16)
            for name in pending:
                labels[name] = value
            pending.clear()
    return labels


def segments(read, catalog):
    ranges = [
        (0x12C6, 4, "effect-stop"),
        (0xD4C2, 8, "zero-envelope"),
        (0xD5D4, 0xF964 - 0xD5D4, "score-and-descriptors"),
        (0xFA06, 0xFAF4 - 0xFA06, "envelopes"),
    ]
    for sample in catalog["sample_addresses"]:
        start = sample["runtime_address"]
        count = sample["largest_requested_byte_count"]
        ranges.append((start & ~1, count + (start & 1), sample["label"]))
    blob = bytearray()
    manifest = []
    address_bytes = {}
    previous_end = -1
    for address, count, role in sorted(ranges):
        if address < previous_end:
            # An odd sample's aligned guard byte can be the last byte of
            # the preceding sample. Keep that byte once at its address.
            overlap = min(count, previous_end - address)
            if read(address, overlap) != bytes(address_bytes[a]
                                               for a in range(address, address + overlap)):
                raise ValueError(f"overlapping music data at ${address:05X}")
            address += overlap
            count -= overlap
        if not count:
            continue
        data = read(address, count)
        if len(data) != count:
            raise ValueError(f"truncated music segment at ${address:05X}")
        manifest.append({"address": address, "length": count,
                         "offset": len(blob), "sha256": sha(data), "role": role})
        blob.extend(data)
        address_bytes.update((address + i, b) for i, b in enumerate(data))
        previous_end = address + count
    for sample in catalog["sample_addresses"]:
        start = sample["runtime_address"]
        count = sample["largest_requested_byte_count"]
        raw = bytes(address_bytes[a] for a in range(start, start + count))
        if sha(raw) != sample["largest_requested_range_sha256"]:
            raise ValueError(f"sample hash differs at ${start:05X}")
    for state in catalog["channel_states"]:
        if read(state["runtime_address"], 62).hex() != state["bytes_hex"]:
            raise ValueError("initial music state differs from R66")
    for records in ("pattern_lists", "instrument_descriptors", "envelopes"):
        for record in catalog[records]:
            if sha(read(record["runtime_address"], record["byte_count"])) != record["sha256"]:
                raise ValueError(f"{records} differs at ${record['runtime_address']:05X}")
    return bytes(blob), manifest


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    input_group = parser.add_mutually_exclusive_group()
    input_group.add_argument("--source", type=Path, default=R66 / "source" / "ikplus.asm")
    input_group.add_argument("--image", type=Path)
    parser.add_argument("--catalog", type=Path, default=R66 / "docs" / "music-data.json")
    parser.add_argument("--output", type=Path, default=ROOT / "assets" / "music")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    catalog = json.loads(args.catalog.read_text())
    if args.image:
        image = args.image.read_bytes()
        if len(image) != 362496 or sha(image) != IMAGE_HASH:
            parser.error("wrong reference image")
        read = lambda a, n: image[a - ORIGIN:a - ORIGIN + n]
    else:
        labels = source_symbols(args.source)
        for record in catalog["symbols"]:
            name = record["label"]
            if labels.get(name) != record["runtime_address"]:
                raise ValueError(f"symbol differs from catalog: {name}")
        read = RetailData(args.source, labels).read
    blob, rows = segments(read, catalog)
    descriptors = []
    for row in catalog["instrument_descriptors"]:
        sample_ranges = [row["direct"]] if row["mode"] == 0 else [row["attack"], row["loop"]]
        descriptors.append({"address": row["runtime_address"], "mode": row["mode"],
                            "ranges": [{"address": item["address"],
                                        "requested_bytes": item["requested_bytes"]}
                                       for item in sample_ranges]})
    manifest = {"schema_version": 1, "reference_image_sha256": IMAGE_HASH,
                "source_sha256": sha(args.image.read_bytes() if args.image else args.source.read_bytes()),
                "catalog_sha256": sha(args.catalog.read_bytes()),
                "encoding": "signed 8-bit music samples; big-endian score words",
                "pal_clock_hz": 3546895, "image_origin": ORIGIN,
                "blob_sha256": sha(blob), "segments": rows,
                "pattern_lists": [{"address": row["runtime_address"],
                                   "pointer_count": row["pattern_pointer_count"]}
                                  for row in catalog["pattern_lists"]],
                "descriptors": descriptors}
    encoded = json.dumps(manifest, indent=2) + "\n"
    manifest_path = args.output / "manifest.json"
    blob_path = args.output / "music.bin"
    if args.check:
        if not manifest_path.exists() or not blob_path.exists() or \
           manifest_path.read_text() != encoded or blob_path.read_bytes() != blob:
            raise ValueError("music assets differ from verified source")
    else:
        args.output.mkdir(parents=True, exist_ok=True)
        manifest_path.write_text(encoded)
        blob_path.write_bytes(blob)
    print(f"Verified {len(rows)} music segments, {len(blob)} bytes")


if __name__ == "__main__":
    main()
