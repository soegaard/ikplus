#!/usr/bin/env python3
"""Extract the original bonus reaction poses, shadows and move streams."""

from common.paths import GAME_ROOT, TOOL_ROOT
import argparse
import hashlib
import json
import struct
from pathlib import Path

from PIL import Image
from common.retail_data import RetailData

GAME = GAME_ROOT
R66 = GAME.parent / "amiga" / "ikplus-amiga-source-r66"
FIGHTERS = GAME / "assets" / "fighters"


def decode_pose(data):
    raster = bytearray(80 * 96)
    cursor = 0
    while True:
        offset, count = struct.unpack_from(">HH", data, cursor)
        cursor += 4
        if count == 0:
            if cursor != len(data):
                raise ValueError("unexpected data after the pose terminator")
            return bytes(raster)
        y, column = divmod(offset, 160)
        x = 8 * (column >> 2)
        if count > 127 or x + 16 > 80 or y + count > 96:
            raise ValueError("fighter packet outside the original 80x96 raster")
        for row in range(count):
            p0, p1, p2 = struct.unpack_from(">HHH", data, cursor)
            cursor += 6
            for i in range(16):
                bit = 1 << (15 - i)
                color = bool(p0 & bit) + 2 * bool(p1 & bit) + 4 * bool(p2 & bit)
                if color:
                    raster[(y + row) * 80 + x + i] = color


def read_pose(data, record):
    packet = data.read(record["packet_address"], record["source_byte_count"])
    if hashlib.sha256(packet).hexdigest() != record["stored_packet_sha256"]:
        raise ValueError(f"packet hash mismatch for pose {record['pose_id']}")
    pixels = decode_pose(packet)
    if hashlib.sha256(pixels).hexdigest() != record["raster_sha256"]:
        raise ValueError(f"raster hash mismatch for pose {record['pose_id']}")
    return pixels + bytes(80 * 4)  # Match the packaged 80x100 sprites.


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--reference", type=Path, default=R66)
    args = parser.parse_args()
    data = RetailData(args.reference / "source" / "ikplus.asm")
    docs = args.reference / "docs"
    atlas = json.loads((docs / "fighter-pose-catalog.json").read_text())
    animation = json.loads((docs / "fighter-animation-tables.json").read_text())
    poses = {row["pose_id"]: row for row in atlas["poses"]}

    with Image.open(FIGHTERS / "fighter_024.png") as existing:
        if existing.mode != "P" or existing.tobytes() != read_pose(data, poses[24]):
            raise ValueError("decoder does not reproduce fighter_024.png")
        palette = existing.getpalette()
        transparency = existing.info["transparency"]

    moves = []
    for move_id in (0x11, 0x12):
        row = animation["moves"][move_id]
        n = row["entry_count"]
        fields = {
            "poses": list(data.read(row["pose_address"], n)),
            "deltas": list(struct.unpack(f"{n}b", data.read(row["x_delta_address"], n))),
            "flags": list(data.read(row["flags_address"], n)),
        }
        if (fields["poses"] != row["pose_ids"] or
                fields["deltas"] != row["signed_x_deltas"] or fields["flags"] != row["flags"]):
            raise ValueError(f"move 0x{move_id:02X} does not match the animation catalog")
        moves.append(dict(id=move_id, **fields))

    records = []
    for pose in sorted({pose for row in moves for pose in row["poses"]}):
        pixels = read_pose(data, poses[pose])
        image = Image.frombytes("P", (80, 100), pixels)
        image.putpalette(palette)
        image.save(FIGHTERS / f"fighter_{pose:03d}.png", transparency=transparency)
        shadow = data.read(0x483A0 + pose * 80, 80)
        span = data.read(animation["pose_edge_spans_address"] + pose, 1)[0]
        records.append({
            "id": pose, "span": span, "raster_sha256": poses[pose]["raster_sha256"],
            "shadow": [shadow[i:i + 10].hex() for i in range(0, 80, 10)],
        })
    (FIGHTERS / "reactions.json").write_text(json.dumps({
        "schema_version": 1, "source": "Amiga R66", "moves": moves, "poses": records
    }, indent=2) + "\n")
    print("Exported the $11/$12 move streams and eight original fighter poses and shadows")


if __name__ == "__main__":
    main()
