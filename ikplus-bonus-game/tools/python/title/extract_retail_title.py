#!/usr/bin/env python3
"""Extract the R66 title's planar art, original tables, and fighter opacity."""

from common.paths import GAME_ROOT, TOOL_ROOT
import argparse
import hashlib
import json
import re
import struct
from pathlib import Path

from common.retail_data import DATA, RetailData, constant

ROOT = GAME_ROOT
R66 = ROOT.parent / "amiga" / "ikplus-amiga-source-r66"
OUTPUT = ROOT / "assets" / "title"
ORIGIN = 0x600
IMAGE_HASH = "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d"
LABEL = re.compile(r"^([A-Za-z_]\w*):\s*$")
ADDRESS = re.compile(r";([a-fA-F0-9]{5,6})(?=[:\s]|$)")
OPCODE = re.compile(r";([a-fA-F0-9]{5,6}): ([a-f0-9]+)\s*$", re.I)
COPPER = {"bplpt": 0xE0, "bplcon0": 0x100, "diwstrt": 0x8E,
          "diwstop": 0x90, "color": 0x180}


def sha(data):
    return hashlib.sha256(data).hexdigest()


def require(condition, message):
    if not condition:
        raise ValueError(message)


def listing_reader(path):
    """Use original opcode bytes only in the table alias windows."""
    lines = path.read_text().splitlines()
    labels, pending, opcodes, copper = {}, [], {}, {}
    for line in lines:
        if label := LABEL.match(line):
            pending.append(label[1])
        if address := ADDRESS.search(line):
            addr = int(address[1], 16)
            for name in pending:
                labels[name] = addr
            pending.clear()
        if encoded := OPCODE.search(line):
            addr = int(encoded[1], 16)
            if 0x73DE <= addr < 0x7428 or 0xA110 <= addr < 0xA11C:
                for offset, byte in enumerate(bytes.fromhex(encoded[2])):
                    require(addr + offset not in opcodes, "overlapping opcode bytes")
                    opcodes[addr + offset] = byte
        if (row := DATA.match(line)) and 0x2D3C <= int(row[4], 16) < 0x2E90:
            data = bytearray()
            for term in row[3].split(","):
                operands = term.strip().split("+")
                if len(operands) == 2 and operands[0] in COPPER:
                    value = COPPER[operands[0]] + int(operands[1][1:], 16)
                    data.extend(struct.pack(">H", value))
                else:
                    data.extend(constant(operands[0], 2, COPPER))
            for offset, byte in enumerate(data):
                address = int(row[4], 16) + offset
                require(address not in copper, "overlapping Copper bytes")
                copper[address] = byte
    reader = RetailData(path, labels)

    def read(start, size):
        end = start + size
        if 0x2D3C <= start < end <= 0x2E90:
            return bytes(copper[address] for address in range(start, end))
        for tail_start, tail_end in ((0x73DE, 0x7427), (0xA110, 0xA11C)):
            if tail_start < end <= tail_end and start < tail_end:
                prefix = reader.read(start, tail_start - start) if start < tail_start else b""
                return prefix + bytes(opcodes[address] for address in range(max(start, tail_start), end))
        return reader.read(start, size)

    return read


def prepare_bitmap(packed):
    return b"".join(packed[i:i + 2]
                    for row in range(200)
                    for plane in range(4)
                    for group in range(20)
                    for i in (row * 160 + 2 * (group * 4 + plane),))


def verify_pose(raw, pose):
    """Match both converted lists and both indexed rasters before saving the mask."""
    normal, mirror = bytearray(raw), bytearray()
    pixels = bytearray(80 * 96)
    coverage = bytearray()
    cursor = 0
    reverse_bits = lambda value: int(f"{value:016b}"[::-1], 2)
    while True:
        offset, height = struct.unpack_from(">HH", raw, cursor)
        y, remainder = divmod(offset, 160)
        byte_x = remainder >> 2
        prepared = y * 160 + byte_x
        struct.pack_into(">H", normal, cursor, prepared)
        cursor += 4
        if not height:
            mirror.extend(b"\0" * 4)
            require(cursor == len(raw), "trailing data after pose terminator")
            break
        require(byte_x in (0, 2, 4, 6, 8) and height <= 127 and y + height <= 96,
                "invalid pose strip geometry")
        mirror.extend(struct.pack(">HH", y * 160 + 8 - byte_x, height))
        coverage.extend(struct.pack(">HH", prepared, height))
        for row in range(y, y + height):
            p0, p1, p2 = struct.unpack_from(">HHH", raw, cursor)
            cursor += 6
            mirror.extend(struct.pack(">HHH", *(reverse_bits(p) for p in (p0, p1, p2))))
            coverage.extend(struct.pack(">H", p0 | p1 | p2))
            for x in range(16):
                bit = 1 << (15 - x)
                index = (bool(p0 & bit) + 2 * bool(p1 & bit) + 4 * bool(p2 & bit))
                if index:
                    pixels[80 * row + byte_x * 8 + x] = index
    reflected = b"".join(pixels[i:i + 80][::-1] for i in range(0, len(pixels), 80))
    for kind, data in (("prepared_packet", normal), ("mirrored_packet", mirror),
                       ("raster", pixels), ("mirrored_raster", reflected)):
        require(sha(data) == pose[kind + "_sha256"],
                f"pose {pose['pose_id']} {kind} hash differs from R66")
    return coverage


def extract(read, docs, listing_hash):
    contract_names = (
        "title-panel-contracts", "title-palette-contracts", "title-particle-contracts",
        "title-puzzle-contracts", "title-replica-contracts", "fighter-pose-catalog",
        "fighter-control-contracts", "ai-table-contracts", "ai-runtime-contracts",
    )
    raw_contracts = {name: (docs / (name + ".json")).read_bytes() for name in contract_names}
    contracts = {name: json.loads(raw) for name, raw in raw_contracts.items()}
    blob, segments = bytearray(), []

    def save(name, address, data, kind="original"):
        segments.append({"name": name, "address": address, "kind": kind, "offset": len(blob),
                         "length": len(data), "sha256": sha(data)})
        blob.extend(data)

    def checked(address, size, expected, name):
        data = read(address, size)
        require(len(data) == size, f"truncated {name}")
        require(sha(data) == expected, f"{name} hash differs from R66")
        return data

    prepared = []
    for bank in contracts["title-panel-contracts"]["prepared_banks"]:
        raw = checked(bank["start"], 32000, bank["stored_sha256"], bank["name"])
        data = prepare_bitmap(raw)
        require(sha(data) == bank["prepared_sha256"], f"incorrect prepared {bank['name']}")
        prepared.append(data)
    sheet = prepared[0] + prepared[1][:160]
    save("TitleArt", 0x248CA, sheet, "prepared-with-background-row")
    for tile in contracts["title-puzzle-contracts"]["prepared_source"]["tiles"]:
        row, col = divmod(tile["index"], 10)
        start = (120 + row * 13) * 160 + 20 + col * 2
        data = b"".join(sheet[i:i + 2]
                        for y in range(13)
                        for plane in range(4)
                        for i in (start + 160 * y + 40 * plane,))
        require(sha(data) == tile["sha256"], f"incorrect card tile {tile['index']}")

    names = {row["name"] for row in segments}
    for key in ("title-palette-contracts", "title-particle-contracts",
                "title-puzzle-contracts", "title-replica-contracts"):
        for row in contracts[key]["tables"]:
            addr = row.get("start", row.get("address"))
            name = row["name"]
            data = checked(addr, row["end_exclusive"] - addr, row["sha256"], name)
            if name not in names:
                save(name, addr, data)
                names.add(name)

    copper = read(0x2D3C, 0x2E90 - 0x2D3C)
    require(len(copper) == 340 and copper[36:44] == bytes.fromhex("008e34810090fcc1"),
            "unexpected title display window")
    for i in range(9):
        offset = 44 + i * 36
        require(copper[offset:offset+4] == bytes((0x35 + i, 1, 255, 0)),
                "unexpected title raster wait")
        if i < 8:
            for color in range(8):
                at = offset + 4 + color * 4
                require(copper[at:at+2] == struct.pack(">H", 0x180 + color * 2),
                        "unexpected title Copper destination")
    require(copper[-4:] == b"\xff\xff\xff\xfe", "unexpected Copper terminator")
    save("TitleWipeCopper", 0x2D3C, copper)
    save("TitleParticleLatePalettes", 0x2C54, read(0x2C54, 32))
    save("TitleParticleColorRamp", 0x2C74, read(0x2C74, 68))
    save("FighterStart", 0x63AE, read(0x63AE, 6))
    save("FighterOpponents", 0x6E5E, read(0x6E5E, 6))
    save("FighterEdgeSpans", 0x98A2, read(0x98A2, 80))
    save("FighterMoveStreams", 0x9E0A, read(0x9E0A, 0xA11C - 0x9E0A))
    save("FighterAI", 0x72A2, read(0x72A2, 0x7427 - 0x72A2))

    for key in ("fighter-control-contracts", "ai-table-contracts", "ai-runtime-contracts"):
        for name, row in contracts[key]["tables"].items():
            require(read(row["address"], len(row["bytes"])) == bytes(row["bytes"]),
                    f"{name} differs from R66")
    for row in contracts["ai-table-contracts"]["move_28_overlap_rows"]:
        require(read(row["address"], 8) == bytes(row["bytes"]), "altered AI response alias")

    catalog = contracts["fighter-pose-catalog"]
    pointers = read(0x48220, 96 * 4)
    mask_packets = bytearray()
    poses = []
    for pose in catalog["poses"]:
        offset = struct.unpack_from(">I", pointers, pose["pose_id"] * 4)[0]
        require(offset == pose["relative_offset"], "pose pointer differs from R66")
        start = len(mask_packets)
        if offset:
            address = 0x48220 + offset
            raw = checked(address, pose["source_byte_count"], pose["stored_packet_sha256"],
                          f"fighter pose {pose['pose_id']}")
            mask_packets.extend(verify_pose(raw, pose))
        poses.append({"id": pose["pose_id"], "state": pose["state"],
                      "address": 0x48220 + offset if offset else None,
                      "offset": start, "length": len(mask_packets) - start})
    save("FighterMaskPackets", 0x48220, mask_packets, "decoded-opacity")
    replicas = []
    for i in range(22):
        phase = read(0x276E + i, 1)[0]
        reflected = bool(read(0x2785 + i, 1)[0] & 128)
        height = read(0x279B + i, 1)[0]
        addr = struct.unpack(">I", read(0x27B2 + i * 4, 4))[0]
        y, line_offset = divmod(addr - 0x70000, 160)
        plane, x_byte = divmod(line_offset, 40)
        replica = {"phase_byte": phase, "mirror": reflected, "height": height,
                   "screen_x": x_byte * 8, "screen_y": y, "plane": plane}
        reference = contracts["title-replica-contracts"]["replicas"][i]
        require(all(reference[k] == v for k, v in replica.items()), "replica bounds differ")
        replicas.append(replica)
    manifest = {
        "schema": "ikplus.retail-title.v1", "layout": "320x200-row-interleaved-planar4",
        "reference_image_sha256": IMAGE_HASH, "listing_sha256": listing_hash,
        "contract_sha256": {name: sha(raw) for name, raw in raw_contracts.items()},
        "blob_sha256": sha(blob), "segments": segments, "poses": poses, "replicas": replicas,
    }
    return {"data.bin": bytes(blob),
            "manifest.json": (json.dumps(manifest, indent=2, sort_keys=True) + "\n").encode()}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--source", type=Path, default=R66 / "source" / "ikplus.asm")
    group.add_argument("--image", type=Path)
    parser.add_argument("--contracts", type=Path, default=R66 / "docs")
    parser.add_argument("--output", type=Path, default=OUTPUT)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    try:
        if args.image:
            raw = args.image.read_bytes()
            require(len(raw) == 362496 and sha(raw) == IMAGE_HASH, "wrong unpacked reference image")

            def read(addr, size):
                require(ORIGIN <= addr <= addr + size <= ORIGIN + len(raw), "invalid image range")
                return raw[addr - ORIGIN:addr - ORIGIN + size]

            files = extract(read, args.contracts, None)
        else:
            files = extract(listing_reader(args.source), args.contracts, sha(args.source.read_bytes()))
        if args.check:
            for name, expected in files.items():
                old = (args.output / name).read_bytes()
                if args.image and name == "manifest.json":
                    checked_manifest = json.loads(old)
                    checked_manifest["listing_sha256"] = None
                    require(checked_manifest == json.loads(expected), f"{name} does not match extraction")
                else:
                    require(old == expected, f"{name} does not match extraction")
        else:
            args.output.mkdir(parents=True, exist_ok=True)
            for name, data in files.items():
                (args.output / name).write_bytes(data)
        print(f"R66 title bank: {len(files['data.bin']):,} data bytes, 96 fighter slots, 22 replicas")
    except (OSError, ValueError, KeyError, struct.error) as error:
        parser.exit(1, f"Title extraction: {error}\n")


if __name__ == "__main__":
    main()
