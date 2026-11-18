#!/usr/bin/env python3
"""Static review sheets of authentic ambient sprites and the Pac-Man cameo.

The boxes/callouts are diagnostic only; they are not drawn in the game.
The background comes from the original recovered color-corrected image.
"""

from common.paths import GAME_ROOT, TOOL_ROOT
import json

from PIL import Image, ImageDraw, ImageFont


HERE = GAME_ROOT
ATLAS = Image.open(HERE / "assets/retail_ambient_atlas.png").convert("RGBA")
BASE = Image.open(HERE / "assets/game_background.png").convert("RGBA")
WATER = Image.open(HERE / "assets/retail_water_atlas.png").convert("RGBA")
PALETTE = Image.open(HERE / "assets/retail_foam_palette.png").convert("RGB")
TABLES = json.loads((HERE / "assets/retail_water_tables.json").read_text())
OUT = HERE / "docs/reference/previews/ambient-preview-2x.png"
PACMAN_OUT = HERE / "docs/reference/previews/pacman-preview-2x.png"

import scenery.extract_retail_ambient as module


def paint_water(image, ticks):
    phases = TABLES["initial_phases"][:]
    frames = [0] * 21
    count, era = 0, 0
    for tick in range(1, ticks + 1):
        if tick & 1:
            continue
        count = (count + 1) & 255
        for row in range(21):
            phases[row] = (phases[row] + 31) & 31
            frames[row] = TABLES["row_variants"][row][TABLES["phase_level"][phases[row]]]
        if count == 0:
            era = (era + 1) & 255
            for row in range(21):
                index = ((row & 3) + (era >> 4)) & 15
                phases[row] = (phases[row] + TABLES["reseed_deltas"][index]) & 31
    for point, offset in enumerate(TABLES["shore_offsets"]):
        source = TABLES["shore_mask_sources"][point] % 21
        tile = WATER.crop((8 * frames[source], 21 + point,
                           8 * frames[source] + 8, 22 + point))
        image.alpha_composite(tile, ((offset % 160) * 8, offset // 160))
    for row, variant in enumerate(frames):
        image.alpha_composite(WATER.crop((64 * variant, row,
                                          64 * (variant + 1), row + 1)),
                              (128, 78 + row))


def sprite(image, rect, x, y):
    sx, sy, width, height = rect
    image.alpha_composite(ATLAS.crop((sx, sy, sx + width, sy + height)), (x, y))


def panel(label, rect, x, y, zoom=12, silk=None):
    source = BASE.copy()
    paint_water(source, 176)
    if silk is not None:
        thread_x, anchor_y, end_y, color_bit = silk
        for row in range(anchor_y, end_y):
            source.putpixel((thread_x, row), (*PALETTE.getpixel((color_bit, row)), 255))
    sprite(source, rect, x, y)
    two = source.resize((640, 400), Image.Resampling.NEAREST)
    draw = ImageDraw.Draw(two)
    # Yellow outline marks the true sprite origin/bounds; it does not
    # substitute or shift the sprite's authentic coordinates.
    sx, sy, sw, sh = rect
    draw.rectangle((2 * x - 1, 2 * y - 1,
                    2 * (x + sw) + 1, 2 * (y + sh) + 1), outline="yellow", width=1)
    tile = ATLAS.crop((sx, sy, sx + sw, sy + sh))
    inspect = Image.new("RGBA", tile.size, "#606060")
    inspect.alpha_composite(tile)
    large = inspect.resize((sw * zoom, sh * zoom), Image.Resampling.NEAREST)
    two.alpha_composite(large, (640 - sw * zoom - 12, 400 - sh * zoom - 12))
    output = Image.new("RGB", (640, 440), "#161b27")
    output.paste(two.convert("RGB"), (0, 40))
    ImageDraw.Draw(output).text((12, 13), label, font=ImageFont.load_default(), fill="white")
    return output


def main():
    fish_loc, fish_direction, fish_cycle, fish_pose = 8, 0, 1, 2
    fish_x = 2 * module.fish_half_x(fish_loc, fish_direction, fish_cycle, fish_pose) - 32
    fish = panel("FISH / site 8 / left / repeat 1 / pose 2 / right pillar mask",
                 module.fish_rect(fish_loc, fish_direction, fish_cycle, fish_pose),
                 fish_x, module.FISH_Y[fish_loc])

    spider_loc, spider_frame = 1, 18
    spider_x = 2 * module.SPIDER_X[spider_loc] - 16
    spider_y = module.SPIDER_Y[spider_loc] + module.SPIDER_Y_OFFSETS[spider_frame]
    spider = panel("SPIDER / site 1 / frame 18 (silk + lowering)",
                   module.spider_rect(spider_loc, spider_frame),
                   spider_x, spider_y,
                   silk=(spider_x + 3, module.SPIDER_Y[spider_loc], spider_y,
                         module.SPIDER_COLOR_BIT[spider_loc]))

    crawler_loc, crawler_cycle, crawler_pose = 3, 5, 6
    crawler = panel("TINY CRAWLER / site 3 / cycle 5 / pose 6",
                    module.crawler_rect(crawler_loc, crawler_cycle, crawler_pose),
                    2 * (module.CRAWLER_X[crawler_loc] + 3 * crawler_cycle) - 32,
                    module.CRAWLER_Y[crawler_loc])

    bird_loc, bird_variant, bird_half_x = 1, 3, 95
    bird = panel("BIRD / site 1 / variant 3 / half-X 95 / mask + Copper",
                 module.bird_rect(bird_loc, bird_variant, bird_half_x),
                 2 * bird_half_x - 32, module.BIRD_Y[bird_loc])

    sheet = Image.new("RGB", (2 * 640, 2 * 440), "#161b27")
    for i, item in enumerate((fish, spider, crawler, bird)):
        sheet.paste(item, ((i % 2) * 640, (i // 2) * 440))
    sheet.save(OUT, optimize=True)
    print(f"Saved {OUT} ({sheet.width}x{sheet.height})")

    # Four distinct trajectories from type 6's authentic pointer/motion tables.
    # These are frames after the logical 50-Hz step (mouth phase = step mod 10).
    pacman_sheet = Image.new("RGB", (1280, 880), "#161b27")
    for phase, step in enumerate((33, 34, 17, 30)):
        x = module.pacman_position(phase, step) - 32
        y = module.PACMAN_Y[phase]
        rect = module.pacman_rect(phase, step, step % 10)
        direction = "LEFT" if module.PACMAN_DX[phase] < 0 else "RIGHT"
        example = panel(
            f"PAC-MAN / path {phase} / {direction} / tick {2 * step} / draw X {x}",
            rect, x, y)
        pacman_sheet.paste(example, ((phase % 2) * 640, (phase // 2) * 440))
    pacman_sheet.save(PACMAN_OUT, optimize=True)
    print(f"Saved {PACMAN_OUT} ({pacman_sheet.width}x{pacman_sheet.height})")


if __name__ == "__main__":
    main()
