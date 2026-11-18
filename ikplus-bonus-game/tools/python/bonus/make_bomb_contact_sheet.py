#!/usr/bin/env python3
"""Render packaged R66 bomb art and the two kick poses as an offline SVG sheet."""

from common.paths import GAME_ROOT, TOOL_ROOT
import argparse
import hashlib
import html
import json
from pathlib import Path

ROOT = GAME_ROOT


def bank(name):
    directory = ROOT / "assets" / name
    manifest = json.loads((directory / "manifest.json").read_text())
    blob = (directory / "data.bin").read_bytes()
    if hashlib.sha256(blob).hexdigest() != manifest["blob_sha256"]:
        raise ValueError(f"{name} bank hash mismatch")
    return manifest, {
        row["name"]: blob[row["offset"]:row["offset"] + row["length"]]
        for row in manifest["segments"]
    }


def palette_at(palette, y):
    result = []
    for index in range(16):
        start = 2 * (y * 16 + index)
        value = int.from_bytes(palette[start:start + 2], "big")
        result.append(f"#{((value >> 8) & 15) * 17:02x}"
                      f"{((value >> 4) & 15) * 17:02x}"
                      f"{(value & 15) * 17:02x}")
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path,
                        default=ROOT / "assets/bomb/contact-sheet.svg")
    args = parser.parse_args()
    bomb_manifest, bomb = bank("bomb")
    fight_manifest, fight = bank("fight")
    if bomb_manifest["reference_image_sha256"] != fight_manifest["reference_image_sha256"]:
        raise ValueError("bomb and fighter assets have different source images")
    upper = palette_at(fight["palette"], 100)
    lower = palette_at(fight["palette"], 160)
    white_map = (0, 2, 4, 6, 8, 10, 12, 14)
    parts = [
        '<svg xmlns="http://www.w3.org/2000/svg" width="900" height="1120" '
        'viewBox="0 0 900 1120">',
        '<rect width="900" height="1120" fill="#17202b"/>',
        '<style>text {fill:#f4f4f4;font:14px monospace} '
        '.title{font-weight:bold;font-size:20px}.small{font-size:11px;fill:#bbc5ce}</style>',
        '<text x="24" y="34" class="title">IK+ R66 bomb bonus art</text>',
        '<text x="24" y="54" class="small">Packaged source pixels; 4x sprites, 2x fighter poses</text>',
    ]

    def label(x, y, value, css=""):
        parts.append(f'<text x="{x}" y="{y}"{f" class={css!r}" if css else ""}>'
                     f'{html.escape(value)}</text>')

    def sprite(data, width, height, x, y, scale, colors):
        if len(data) != width * height:
            raise ValueError("bad sprite dimensions")
        parts.append(f'<rect x="{x - 2}" y="{y - 2}" width="{width * scale + 4}" '
                     f'height="{height * scale + 4}" fill="#34404c"/>')
        for row in range(height):
            col = 0
            while col < width:
                value = data[row * width + col]
                if value == 0:
                    col += 1
                    continue
                end = col + 1
                while end < width and data[row * width + end] == value:
                    end += 1
                parts.append(f'<rect x="{x + col * scale}" y="{y + row * scale}" '
                             f'width="{(end - col) * scale}" height="{scale}" '
                             f'fill="{colors[value]}"/>')
                col = end

    label(24, 85, "Parent and sparse kick strip")
    sprite(bomb["body"], 16, 10, 28, 100, 4, ["#000000", "#080808"])
    sprite(bomb["kick-strip"], 16, 1, 110, 120, 4, ["#000000", "#fa5959"])
    label(24, 173, "Fuses 00-38 (indices 36-38 are source aliases)")
    for phase in range(39):
        x = 28 + (phase % 8) * 108
        y = 190 + (phase // 8) * 85
        sprite(bomb[f"fuse-{phase}"], 16, 13, x, y, 4, upper)
        label(x, y + 68, f"{phase:02d}", "small")
    label(24, 632, "Fragments: four kinds x eight spin phases")
    for kind in range(4):
        for phase in range(8):
            x = 28 + phase * 108
            y = 648 + kind * 55
            sprite(bomb[f"fragment-{kind}-{phase}"], 16, 9, x, y, 3,
                   ["#000000", "#080808"])
            label(x + 54, y + 18, f"{kind}:{phase}", "small")
    label(24, 887, "Fighter kick contact poses $15 and $20 (white body palette)")
    bodies = fight["bodies"]
    for pose, x in ((0x15, 420), (0x20, 620)):
        pose_row = fight_manifest["poses"][pose]
        if pose_row["state"] != "drawn":
            raise ValueError(f"pose ${pose:02x} is not drawn")
        data = bodies[pose * 80 * 96:(pose + 1) * 80 * 96]
        sprite(data, 80, 96, x, 898, 2, [lower[i] for i in white_map])
        label(x, 1111, f"${pose:02X}", "small")
    parts.append("</svg>")
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text("\n".join(parts) + "\n")
    print(args.output)


if __name__ == "__main__":
    main()
