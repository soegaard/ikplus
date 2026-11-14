#!/usr/bin/env python3
"""Extract the normal fight's tables and indexed artwork from the Amiga R66 source."""

import argparse
import hashlib
import json
import re
import struct
from pathlib import Path

from tools.retail_data import RetailData

ROOT = Path(__file__).resolve().parent
R66 = ROOT.parent / "amiga" / "ikplus-amiga-source-r66"
REFERENCE = "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d"
ORIGIN = 0x600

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


def decode_body(raw, pose):
    pixels = bytearray(80 * 96)
    at = 0
    for packet in pose["packets"]:
        offset, control = struct.unpack_from(">HH", raw, at)
        require((offset, control) == (packet["stored_offset_word"], packet["count_word"]),
                "pose packet header differs")
        height = control & 127
        y, remainder = divmod(offset, 160)
        x = (remainder >> 2) * 8
        require(x in range(0, 80, 16) and height > 0 and y + height <= 96,
                "invalid pose geometry")
        at += 4
        for row in range(y, y + height):
            for dx, pixel in enumerate(indices(struct.unpack_from(">HHH", raw, at))):
                if pixel:
                    pixels[80 * row + x + dx] = pixel
            at += 6
    require(at + 4 == len(raw) and raw[at + 2:at + 4] == b"\0\0",
            "invalid pose terminator")
    return pixels


def reflected(data, width):
    return b"".join(data[i:i + width][::-1] for i in range(0, len(data), width))


def extract(read, docs, listing_hash):
    blob, segments, contracts = bytearray(), [], {}

    def contract(name):
        if name not in contracts:
            raw = (docs / (name + ".json")).read_bytes()
            contracts[name] = (sha(raw), json.loads(raw))
        return contracts[name][1]

    def add(name, address, data, kind="original"):
        segments.append(dict(name=name, address=address, offset=len(blob),
                             length=len(data), sha256=sha(data), kind=kind))
        blob.extend(data)

    def checked(address, length, digest):
        data = read(address, length)
        require(len(data) == length and sha(data) == digest,
                f"R66 hash mismatch at ${address:X}")
        return data

    def table(name, address, length):
        add(name, address, read(address, length))

    # Verify the published contract tables separately from the full read
    # windows below. Some of the named tables overlap each other.
    for name in ("fighter-control-contracts", "ai-runtime-contracts",
                 "ai-table-contracts", "fighter-contact-contracts",
                 "round-result-tables", "round-outcome-contracts", "effect-samples"):
        rows = contract(name)["tables"]
        for row in rows.values() if isinstance(rows, dict) else rows:
            address = row.get("address", row.get("runtime_address"))
            data = bytes(row["bytes"])
            require(read(address, len(data)) == data,
                    f"{name}: table differs at ${address:X}")

    ai_contract = contract("ai-table-contracts")
    for row in ai_contract["move_28_overlap_rows"]:
        require(read(row["address"], 8) == bytes(row["bytes"]), "AI alias differs")
    for name, start, end in (
        ("starts", 0x63AE, 0x63B7), ("speed", 0x65A0, 0x65A6),
        ("controls", 0x6E5E, 0x6F04), ("ai-targets", 0x6FDE, 0x6FF0),
        ("ai", 0x72A2, 0x7427), ("contact", 0x74B0, 0x768D),
        ("pairs", 0x78BA, 0x78D2), ("span", 0x98A2, 0x99A2),
        ("moves", 0x9E0A, 0xA11C), ("result", 0x5CCA, 0x5D12),
        ("pose-sound", 0x145C, 0x14E4), ("pips", 0x7CC6, 0x7CCC),
        ("hud-columns", 0x7D38, 0x7D44), ("belts", 0xA9E4, 0xAB32),
        ("message-names", 0x8324, 0x833C), ("decorations", 0x8218, 0x825A),
        ("mark-position", 0x918E, 0x91A6), ("time-warning", 0x6BB8, 0x6BBA)):
        table(name, start, end - start)

    fonts = contract("text-painter-contracts")["data"]
    for name in ("hud_font", "scene_font", "line_offsets"):
        row = fonts[name]
        add(name, row["start"], checked(row["start"], row["end_exclusive"] - row["start"],
                                        row["sha256"]))

    scripts = contract("text-scripts")
    script_bytes = {row["runtime_address"]: bytes(row["bytes"]) for row in scripts["streams"]}
    scene = next(row for row in scripts["pointer_tables"] if row["key"] == "scene_en")
    for row in scene["entries"][:40]:
        i, address = row["id"], row["target_address"]
        require(read(row["slot_address"], 4) == struct.pack(">I", address),
                "message pointer differs")
        for key, base in (("width_cells_without_panel_border", 0x88FD),
                          ("color_index", 0x89CE), ("speaker_animation_flag", 0x89FE)):
            require(read(base + i, 1)[0] == row[key], "message metadata differs")
        data = script_bytes[address]
        require(read(address, len(data)) == data and data[-1] == 0x9B, "bad scene script")
        add(f"message-{i}", address,
            bytes((row["width_cells_without_panel_border"], row["color_index"],
                   row["speaker_animation_flag"])) + data, "message-record")
    aux = next(row for row in scripts["pointer_tables"] if row["key"] == "aux_en")
    for i in (0, 1, 2, 3):
        row = aux["entries"][i]
        address = row["target_address"]
        data = script_bytes[address]
        require(row["id"] == i and read(row["slot_address"], 4) == struct.pack(">I", address)
                and read(address, len(data)) == data, "auxiliary script differs")
        add(f"aux-{i}", address, bytes((read(0x2484 + i, 1)[0],)) + data, "auxiliary-record")

    catalog = contract("fighter-pose-catalog")
    require(catalog["source_sha256"] == REFERENCE and len(catalog["poses"]) == 96,
            "wrong pose reference")
    shadow = contract("floor-shadow-contracts")["shadow_banks"]
    shadow_data = checked(shadow["normal"]["start"], 96 * 80, shadow["normal"]["sha256"])
    add("shadows", shadow["normal"]["start"], shadow_data)
    reversed_bits = [int(f"{i:08b}"[::-1], 2) for i in range(256)]
    mirrored_shadow = bytes(reversed_bits[b] for b in reflected(shadow_data, 10))
    require(sha(mirrored_shadow) == shadow["prepared_mirrored"]["sha256"],
            "wrong mirrored shadow bank")

    poses, body = [], bytearray()
    for pose in catalog["poses"]:
        offset = struct.unpack(">I", read(pose["table_entry_address"], 4))[0]
        require(offset == pose["relative_offset"], "wrong pose pointer")
        address = pose["packet_address"]
        raster = bytes(80 * 96)
        if offset:
            require(address == 0x48220 + offset, "wrong pose address")
            raw = checked(address, pose["source_byte_count"], pose["stored_packet_sha256"])
            raster = decode_body(raw, pose)
        require(sha(raster) == pose["raster_sha256"] and
                sha(reflected(raster, 80)) == pose["mirrored_raster_sha256"],
                f"pose {pose['pose_id']} raster differs")
        poses.append(dict(id=pose["pose_id"], state=pose["state"], address=address,
                          offset=len(body), length=len(raster), bounds=pose["pixel_bounds"],
                          sha256=sha(raster), packet_sha256=pose["stored_packet_sha256"],
                          packets=[[p["header_address"], p["stored_offset_word"],
                                    p["prepared_offset_word"], p["count_word"]]
                                   for p in pose["packets"]]))
        body.extend(raster)
    add("bodies", 0x48220, body, "indexed-80x96")

    artwork = contract("artwork-preparation")["bank_conversion"]["banks"]
    art = {}
    for bank in artwork[:2]:
        address = bank["address"]
        art[bank["name"]] = prepared_bitmap(checked(address, 32000, bank["stored_sha256"]))
        require(sha(art[bank["name"]]) == bank["prepared_sha256"], "wrong prepared artwork")

    def strip(address, height):
        sheet = art["FishLeftSpriteStrip"]
        offset = address - 0x1CA5C
        return b"".join(indices(tuple(struct.unpack_from(">H", sheet, offset + 160 * y + 40 * p)[0]
                                      for p in range(4))) for y in range(height))

    sprites = []

    def sprite(name, left, height, right=None):
        strips = [strip(left, height)]
        if right is not None:
            strips.append(strip(right, height))
        width = len(strips) * 16
        data = b"".join(part[y * 16:y * 16 + 16] for y in range(height) for part in strips)
        add(name, left, data, "indexed-sprite")
        sprites.append(dict(name=name, width=width, height=height, right_address=right))

    speed_badges = struct.unpack(">5I", read(0x6C0E, 20))
    for i, address in enumerate(speed_badges):
        sprite(f"speed-{i}", address, 5, address + 2)
    sprite("fixed-badge", 0x2317C, 5, 0x2317E)
    for i, address in enumerate((0x2296E, 0x22970, 0x22972)):
        sprite(f"player-{i}", address, 15)
    for side in range(6):
        left = struct.unpack(">I", read(0x91A6 + 4 * side, 4))[0]
        right = struct.unpack(">I", read(0x91BE + 4 * side, 4))[0]
        for phase in range(5):
            sprite(f"mark-{side}-{phase}", left + 4 * phase, 12, right + 4 * phase)
    for slot in range(3):
        for award in range(6):
            address = 0x234AC + 1600 * slot + 4 * award
            sprite(f"award-{slot}-{award}", address, 9, address + 2)
    for i in range(3):
        address = 0x23860 + 4 * i
        sprite(f"burst-{i}", address, 24, address + 2)
    for i in range(4):
        sprite(f"decoration-{i}", 0x22DC0 + 2 * i, 5)
    sprite("message-pointer", 0x22E7E, 7)

    background = art["BackgroundBitmap"]
    def floor_indices():
        for y in range(192, 200):
            for col in range(0, 40, 2):
                yield from indices(tuple(struct.unpack_from(">H", background, y * 160 + 40 * p + col)[0]
                                         for p in range(4)))

    add("floor", 0x2C5CA, bytes(floor_indices()), "indexed-floor-before-plane-clear")
    copper_record = contract("display-copper")["lists"][0]
    copper = read(0xBF0, copper_record["byte_count"])
    require(copper == bytes.fromhex(copper_record["bytes_hex"]), "scene Copper list differs")
    require(copper[36:40] == bytes.fromhex("008e3481"), "wrong scene display origin")
    beam = 0
    writes = []
    for op, word in struct.iter_unpack(">HH", copper):
        if (op, word) == (0xFFFF, 0xFFFE):
            break
        if op & 1:
            beam = op >> 8
        elif 0x180 <= op <= 0x19E:
            writes.append((beam, (op - 0x180) // 2, word))
    events = iter(writes)
    event = next(events, None)
    colors = [0] * 16
    words = []
    for y in range(200):
        while event and event[0] <= y + 0x34:
            colors[event[1]] = event[2]
            event = next(events, None)
        words.extend(colors)
    add("palette", 0xBF0, struct.pack(">3200H", *words), "rgb12-by-row")

    filter_contract = contract("floor-shadow-contracts")["filter"]
    widths = [[]] + [row["ordered_pixel_widths"] for row in filter_contract["left_prefix_widths"]]
    for y in range(193, 200):
        right = [320 - 8 * min(row["word_byte_offsets"]) for row in filter_contract["chains"]
                 if row["side"] == "right" and row["row"] == y]
        require(right == widths[y - 192], f"asymmetric shadow filter at row {y}")
    manifest = dict(schema="ikplus.retail-fight.v1", reference_image_sha256=REFERENCE,
                    listing_sha256=listing_hash, blob_sha256=sha(blob),
                    contract_sha256={name: digest for name, (digest, _) in contracts.items()},
                    segments=segments, poses=poses, sprites=sprites, shadow_filter_widths=widths)
    return {"data.bin": bytes(blob),
            "manifest.json": (json.dumps(manifest, indent=2, sort_keys=True) + "\n").encode()}


def write_contact_sheet(files, path):
    """Optional offline proof of the three plane mappings and both facings."""
    from PIL import Image, ImageDraw

    manifest = json.loads(files["manifest.json"])
    segments = {r["name"]: files["data.bin"][r["offset"]:r["offset"] + r["length"]]
                for r in manifest["segments"]}
    width = 80 * 6
    row_height = 90
    sheet = Image.new("RGB", (2 * width, 48 * row_height), "#101822")
    labels = ImageDraw.Draw(sheet)
    base = struct.unpack_from(">16H", segments["palette"], 160 * 32)
    colors = list(base)
    colors[12], colors[13] = 0xEEE, 0xE6E
    palette_maps = ((0, 2, 4, 6, 8, 10, 12, 14), (0, 2, 5, 7, 8, 10, 13, 15),
                    (0, 2, 1, 3, 8, 10, 9, 11))
    for p in manifest["poses"]:
        i = p["id"]
        x0 = (i % 2) * width
        y0 = (i // 2) * row_height
        labels.text((x0 + 4, y0 + 2), f"{i:02X}  {p['state']}", fill="white")
        body_start = p["offset"] + 80 * 22
        body = segments["bodies"][body_start:p["offset"] + p["length"]]
        for slot, mapping in enumerate(palette_maps):
            for mirror in range(2):
                data = reflected(body, 80) if mirror else body
                pixels = []
                for value in data:
                    word = colors[mapping[value]]
                    pixels.append(tuple(17 * ((word >> shift) & 15) for shift in (8, 4, 0)) +
                                  (255 if value else 0,))
                image = Image.new("RGBA", (80, 74))
                image.putdata(pixels)
                sheet.paste(image, (x0 + (2 * slot + mirror) * 80, y0 + 15), image)
    sheet.save(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    inputs = parser.add_mutually_exclusive_group()
    inputs.add_argument("--source", type=Path, default=R66 / "source/ikplus.asm")
    inputs.add_argument("--image", type=Path)
    parser.add_argument("--contracts", type=Path, default=R66 / "docs")
    parser.add_argument("--output", type=Path, default=ROOT / "assets/fight")
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--contact-sheet", type=Path, help="save an offline pose contact sheet (Pillow)")
    args = parser.parse_args()
    try:
        if args.image:
            data = args.image.read_bytes()
            require(len(data) == 362496 and sha(data) == REFERENCE, "wrong unpacked image")

            def read(address, length):
                start = address - ORIGIN
                require(0 <= start <= start + length <= len(data), "invalid image range")
                return data[start:start + length]

            listing_hash = None
        else:
            read = listing_reader(args.source)
            listing_hash = sha(args.source.read_bytes())
        files = extract(read, args.contracts, listing_hash)
        if args.check:
            for name, data in files.items():
                old = (args.output / name).read_bytes()
                if args.image and name == "manifest.json":
                    manifest = json.loads(old)
                    manifest["listing_sha256"] = None
                    require(manifest == json.loads(data), f"{name} differs from image")
                else:
                    require(old == data, f"{name} differs from R66")
        else:
            args.output.mkdir(parents=True, exist_ok=True)
            for name, data in files.items():
                (args.output / name).write_bytes(data)
        if args.contact_sheet:
            write_contact_sheet(files, args.contact_sheet)
        print(f"R66 fight bank: {len(files['data.bin']):,} bytes, 96 body and shadow slots")
    except (OSError, ValueError, KeyError, struct.error, ImportError) as error:
        parser.exit(1, f"Fight extraction: {error}\n")


if __name__ == "__main__":
    main()
