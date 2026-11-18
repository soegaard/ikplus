#!/usr/bin/env python3
"""Compare nine periscope/location combinations across Stages 18 and 19.

The earlier colored atlas is bundled only for this offline diagnostic;
main.rkt loads exclusively assets/background_effects.png (Stage 19).
No retail executable is needed to regenerate the comparison sheet.
"""

from common.paths import GAME_ROOT, TOOL_ROOT

from PIL import Image, ImageDraw, ImageFont


HERE = GAME_ROOT
ASSETS = HERE / "assets"
LEGACY = Image.open(ASSETS / "background_effects_stage18.png").convert("RGBA")
CORRECTED = Image.open(ASSETS / "background_effects.png").convert("RGBA")
BACKGROUND = Image.open(ASSETS / "game_background.png").convert("RGBA")

POSITIONS = ((128, 88), (256, 90), (330, 84))  # Original blitter setup X.
LOCATION_IDS = (2, 5, 7)
POSES = (4, 16, 21)
SCALE = 4
CROP_W, CROP_H = 48, 28
PREVIEW_W, PREVIEW_H = CROP_W * SCALE, CROP_H * SCALE
PAIR_GAP, CELL_GAP, LABEL_H = 8, 18, 42
CELL_W = PREVIEW_W * 2 + PAIR_GAP
CELL_H = PREVIEW_H + LABEL_H
MARGIN = 20
TITLE_H = 51
OUTPUT = HERE / "docs/reference/previews/periscope-stage18-vs-stage19.png"


def masked_rect(location, slot, height):
    index = location * 30 + slot
    return (16 * (index % 20), 200 + 9 * (index // 20), 16, height)


def image_for_pose(atlas, location, pose, setup_x, y):
    # Stage 18 already incorporated the common $1BB5C -32-pixel shift.
    visible_x = setup_x - 32
    dest = BACKGROUND.copy()
    for slot, h, y_offset in ((pose, 9, 0), (23 + 4, 4, 7)):
        sx, sy, width, height = masked_rect(location, slot, h)
        sprite = atlas.crop((sx, sy, sx + width, sy + height))
        dest.alpha_composite(sprite, (visible_x, y + y_offset))
    clip = dest.crop((visible_x - 12, y - 6,
                      visible_x - 12 + CROP_W, y - 6 + CROP_H))
    return clip.convert("RGB").resize((PREVIEW_W, PREVIEW_H),
                                      Image.Resampling.NEAREST)


def generate():
    width = 2 * MARGIN + 3 * CELL_W + 2 * CELL_GAP
    height = TITLE_H + MARGIN + 3 * CELL_H + 2 * CELL_GAP + MARGIN
    sheet = Image.new("RGB", (width, height), "#20212A")
    draw = ImageDraw.Draw(sheet)
    font = ImageFont.truetype("DejaVuSansMono.ttf", 17)
    tiny = ImageFont.truetype("DejaVuSansMono.ttf", 13)
    draw.text((MARGIN, 14),
              "PERISCOPE: Stage 18 -> Stage 19  |  blue body -> original indices",
              fill="#EEEEEE", font=font)
    for row, (location, (setup_x, y)) in enumerate(zip(LOCATION_IDS, POSITIONS)):
        for column, pose in enumerate(POSES):
            x = MARGIN + column * (CELL_W + CELL_GAP)
            yy = TITLE_H + row * (CELL_H + CELL_GAP)
            draw.text((x, yy),
                      f"Location {location} (x={setup_x - 32}), pose {pose}",
                      fill="#F6E8C2", font=tiny)
            draw.text((x, yy + 19), "Stage 18", fill="#F78A95", font=tiny)
            draw.text((x + PREVIEW_W + PAIR_GAP, yy + 19),
                      "Stage 19", fill="#93F1BE", font=tiny)
            sheet.paste(image_for_pose(LEGACY, location, pose, setup_x, y),
                        (x, yy + LABEL_H))
            sheet.paste(image_for_pose(CORRECTED, location, pose, setup_x, y),
                        (x + PREVIEW_W + PAIR_GAP, yy + LABEL_H))
    sheet.save(OUTPUT)
    print(f"Saved {OUTPUT}")


if __name__ == "__main__":
    generate()
