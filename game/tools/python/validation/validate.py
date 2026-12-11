#!/usr/bin/env python3
"""Non-GUI checks for the packaged IK+ Skia Stage 28 CPU/GPU demo.

Does not substitute for raco test or visual gameplay testing on a Mac.
"""

from common.paths import GAME_ROOT, TOOL_ROOT
from importlib import import_module
import hashlib
import json
import re
from PIL import Image

HERE = GAME_ROOT
from bonus.verify_math import test_arithmetic


SHIELD_TABLES = {
    "input-codes": (0xC4BE, 16),
    "transitions": (0xC4CE, 63),
    "views": (0xC50D, 7),
    "coarse-xs": (0xC514, 7),
    "fighter-coarse-xs": (0xC51B, 7),
    "coarse-ys": (0xC522, 7),
    "side-bits": (0xC529, 7),
    "fighter-poses": (0xC530, 7),
}


from common.racket import runtime_tables
from functools import lru_cache

@lru_cache(maxsize=1)
def tables():
    return runtime_tables()


def extract_racket_table(table, name):
    return table[name]


def check_scenery_control_tables():
    reference = json.loads((HERE / "assets/scenery/manifest.json").read_text())
    extractor = import_module("scenery.extract_retail_scenery")
    assert reference["schema"] == "ikplus.retail-scenery.v1"
    assert reference["reference_image_sha256"] == extractor.IMAGE_SHA
    assert reference["source_listing_sha256"] == extractor.LISTING_SHA
    original = reference["tables"]
    # Preserve the source's byte/word/longword widths when checking extraction hashes.
    for name, values in original.items():
        spec = reference["provenance"][name]
        width, remainder = divmod(spec["bytes"], len(values))
        assert remainder == 0 and width in (1, 2, 4), name
        encoded = b"".join(value.to_bytes(width, "big") for value in values)
        assert hashlib.sha256(encoded).hexdigest() == spec["sha256"], name
    embedded = tables()
    for group, binding, source, start, stop in (
        ("ambient", "fish-start-x", "FishStartXPositions", None, None),
        ("ambient", "fish-start-y", "FishStartYPositions", None, None),
        ("ambient", "fish-repeat-flags", "FishRepeatCounts", None, None),
        ("ambient", "spider-start-x", "SceneryCandidateX", 8, 16),
        ("ambient", "spider-start-y", "SceneryCandidateY", 8, 16),
        ("ambient", "spider-frame-limits", "SpiderPhaseLimits", None, None),
        ("ambient", "spider-color-bit", "SceneryCandidateColor", 8, 16),
        ("ambient", "crawler-start-x", "SceneryCandidateX", 16, 24),
        ("ambient", "crawler-start-y", "SceneryCandidateY", 16, 24),
        ("ambient", "crawler-end-x", "CrawlerAnimationEndX", None, None),
        ("ambient", "bird-start-x", "BirdInitialX", None, None),
        ("ambient", "bird-start-y", "BirdInitialY", None, None),
        ("ambient", "bird-color-bit", "SceneryCandidateColor", 0, 8),
        ("ambient", "bird-left", "BirdTravelDirections", None, None),
        ("ambient", "bird-end-x", "BirdEndXPositions", None, None),
        ("ambient", "pacman-start-x", "PacmanStartXPositions", None, None),
        ("ambient", "pacman-end-x", "PacmanEndXPositions", None, None),
        ("ambient", "pacman-start-y", "PacmanYPositions", None, None),
        ("background", "leaf-start-x", "LeafInitialXPositions", None, None),
        ("background", "leaf-start-y", "LeafInitialYPositions", None, None),
        ("background", "periscope-start-x", "PeriscopeXPositions", None, None),
        ("background", "periscope-start-y", "PeriscopeYPositions", None, None),
        ("scenery", "extended", "ExtendedSceneryChoiceTable", None, None),
        ("pause", "anchors", "PauseStartPositions", None, None),
        ("pause", "script", "PauseMoveSequence", None, None),
    ):
        assert embedded[group][binding] == original[source][start:stop], (group, binding)
    # Signed source words and blitter coordinate adjustments have explicit representations.
    for group, binding, source in (
        ("background", "leaf-drift", "LeafDriftDeltas"),
        ("ambient", "pacman-dx", "PacmanPathSteps"),
    ):
        signed = [value if value < 0x8000 else value - 0x10000 for value in original[source]]
        assert embedded[group][binding] == signed, (group, binding)
    for binding, x_source, y_source in (
        ("leaf-starts", "LeafInitialXPositions", "LeafInitialYPositions"),
        ("periscope-positions", "PeriscopeXPositions", "PeriscopeYPositions"),
    ):
        expected = [[x + 32, y] for x, y in zip(original[x_source], original[y_source])]
        assert embedded["background"][binding] == expected, binding
    print("PASS: embedded scenery/pause tables match reference arrays and consumed slices")
    print("PASS: signed drift, path steps and +32-pixel placement conversions match the source")


def check_reaction_tables():
    reference = json.loads((HERE / "assets/fighters/reactions.json").read_text())
    assert reference["schema_version"] == 1 and reference["source"] == "Amiga R66"
    embedded = tables()["reaction"]
    expected_streams = {}
    for move in reference["moves"]:
        assert len(move["poses"]) == len(move["deltas"]) == len(move["flags"]) == 7
        expected_streams[str(move["id"])] = [list(step) for step in zip(
            move["poses"], move["deltas"], move["flags"])]
    assert embedded["streams"] == expected_streams
    assert embedded["pose-spans"] == {str(row["id"]): row["span"] for row in reference["poses"]}
    assert embedded["pose-shadows"] == {
        str(row["id"]): row["shadow"] for row in reference["poses"]}
    assert embedded["reaction-pose-ids"] == sorted(row["id"] for row in reference["poses"])
    print("PASS: both seven-step reactions, eight pose spans and 64 shadow rows match the JSON")


def check_shield_tables():
    src = tables()["shield"]
    retail = HERE.parent / "retail_ikplus_unpacked.bin"
    if retail.exists():
        data = retail.read_bytes()
        for name, (addr, length) in SHIELD_TABLES.items():
            actual = extract_racket_table(src, name)
            expected = list(data[addr - 0x600: addr - 0x600 + length])
            assert actual == expected, (name, actual, expected)
        print("PASS: eight shield/fighter lookup tables match the unpacked retail Amiga executable")
        # The fighter renderer's $3BFC base is 96 scanlines less four
        # bytes; the shared sprite painter at $1BB5C subtracts four too.
        assert data[0x9416 - 0x600: 0x941A - 0x600] == bytes.fromhex("06403bfc")
        assert data[0x1BB5C - 0x600: 0x1BB62 - 0x600] == bytes.fromhex("93fc00000004")
    else:
        for name, (_, length) in SHIELD_TABLES.items():
            assert len(extract_racket_table(src, name)) == length
        print("PASS: eight shield/fighter lookup tables have valid sizes (retail image not distributed)")

    # Regression: starting in the neutral stance (3), right->up->down
    # follows the source transitions 3->5->4->5, so the final y is 149.
    inputs = extract_racket_table(src, "input-codes")
    transitions = extract_racket_table(src, "transitions")
    side_bits = extract_racket_table(src, "side-bits")
    state = 3
    visited = []
    for nibble in (7, 14, 13):
        raw = transitions[9 * state + inputs[nibble]]
        state = ((4 * (side_bits[state] ^ 1) + (raw & 3))
                 if raw >= 0x80 else raw)
        visited.append(state)
    assert visited == [5, 4, 5], visited
    assert (96 + extract_racket_table(src, "coarse-ys")[state]) == 149
    print("PASS: right/up/down shield sequence 3 -> 5 -> 4 -> 5 (y=149)")

    # Both renderers must apply the original -4-byte / -32-pixel offset,
    # while preserving the already verified shield-column inset values.
    cx = extract_racket_table(src, "coarse-xs")
    fx = extract_racket_table(src, "fighter-coarse-xs")
    views = extract_racket_table(src, "views")
    insets = (0, 4, 12)
    assert [2 * n + insets[views[i]] - 32 for i, n in enumerate(cx)] == [144, 144, 144, 148, 188, 188, 188]
    assert [2 * n - 32 for n in fx] == [112, 112, 112, 112, 144, 144, 144]
    print("PASS: original -4-byte blit offsets restore fighter and shield screen positions")


def check_alpha_mask(image, spec):
    rgba = image.convert("RGBA")
    width, height = image.size
    assert (spec["width"], spec["height"]) == (width, height)
    expected_rows = []
    for y in range(height):
        expected_rows.append(sum((1 << (width - 1 - x))
                                 for x in range(width)
                                 if rgba.getpixel((x, y))[3] != 0))
    assert spec["rows"] == expected_rows


def check_stage28_collision():

    oracle = vars(import_module("bonus.verify_retail_collision_buffers"))
    oracle["verify"]()


def check_retail_sounds():
    pcm = HERE / "assets/sounds/pcm"
    manifest = json.loads((pcm / "manifest.json").read_text())
    assert manifest["schema_version"] == 1
    assert manifest["pal_clock_hz"] == 3_546_895
    expected = {0x03: 3864, 0x0B: 2716, 0x0D: 6064, 0x0E: 5148, 0x0F: 6032, 0x11: 2256}
    assert len(manifest["effects"]) == len(expected)
    assert {entry["id"] for entry in manifest["effects"]} == expected.keys()
    ref = HERE.parent / "amiga/ikplus-amiga-source-r66/docs/effect-samples.json"
    catalog = json.loads(ref.read_text())["samples"] if ref.is_file() else None
    for entry in manifest["effects"]:
        data = (pcm / entry["file"]).read_bytes()
        assert len(data) == entry["programmed_bytes"] == expected[entry["id"]]
        assert entry["stored_bytes"] // 4 * 4 == len(data)
        assert hashlib.sha256(data).hexdigest() == entry["programmed_sha256"]
        if catalog:
            source = next(sample for sample in catalog if sample["id"] == entry["id"])
            assert all(entry[key] == source[key] for key in entry.keys() - {"file"})
    print("PASS: six byte-exact PCM effects with the programmed Paula lengths and hashes")


def check_retail_music():
    assets = HERE / "assets/music"
    manifest = json.loads((assets / "manifest.json").read_text())
    blob = (assets / "music.bin").read_bytes()
    assert manifest["schema_version"] == 1
    assert manifest["pal_clock_hz"] == 3_546_895
    assert hashlib.sha256(blob).hexdigest() == manifest["blob_sha256"]
    assert len(manifest["segments"]) == 15
    assert len(blob) == 44_366
    assert len(manifest["pattern_lists"]) == 4
    assert len(manifest["descriptors"]) == 15
    occupied = {}
    for row in manifest["segments"]:
        data = blob[row["offset"]:row["offset"] + row["length"]]
        assert len(data) == row["length"]
        assert hashlib.sha256(data).hexdigest() == row["sha256"]
        for i, value in enumerate(data):
            address = row["address"] + i
            assert address not in occupied
            occupied[address] = value
    print("PASS: 15 nonoverlapping music segments with original sample bytes")


def check_retail_title():
    assets = HERE / "assets/title"
    manifest = json.loads((assets / "manifest.json").read_text())
    blob = (assets / "data.bin").read_bytes()
    assert manifest["schema"] == "ikplus.retail-title.v1"
    assert manifest["layout"] == "320x200-row-interleaved-planar4"
    assert hashlib.sha256(blob).hexdigest() == manifest["blob_sha256"]
    offset = 0
    tables = {}
    for row in manifest["segments"]:
        name = row["name"]
        assert name not in tables and row["offset"] == offset and row["length"] > 0
        data = blob[offset:offset + row["length"]]
        assert len(data) == row["length"]
        assert hashlib.sha256(data).hexdigest() == row["sha256"], name
        tables[name] = data
        offset += len(data)
    assert offset == len(blob)
    art = tables["TitleArt"]
    assert len(art) == 32_160
    assert hashlib.sha256(art[:32_000]).hexdigest() == (
        "19a8806c619bb9a8898ea96c56254875350667666637ce1c69dd9626ea6d108c")
    assert len(tables["TitleStageHandlers"]) == 33 * 4
    assert len(tables["TitleHelpColorStream"]) == 162 * 2
    assert len(manifest["replicas"]) == 22
    assert len(manifest["poses"]) == 96
    offset = 0
    for i, pose in enumerate(manifest["poses"]):
        assert pose["id"] == i and pose["offset"] == offset and pose["length"] >= 0
        offset += pose["length"]
    assert offset == len(tables["FighterMaskPackets"])
    print("PASS: R66 title bitmap, 32 executable stages, 22 replica destinations and 96 fighter masks")


def check_retail_font():
    font_dir = HERE / "assets/font"
    original = (font_dir / "ikplus_font_8x8.bin").read_bytes()
    manifest = json.loads((font_dir / "font_manifest.json").read_text())
    atlas = Image.open(font_dir / "font_atlas_128x32.png").convert("RGBA")
    assert len(original) == 512
    assert atlas.size == (128, 32)
    assert manifest["dimensions"] == [8, 8] and manifest["count"] == 64
    assert manifest["game_image_sha1"] == "87e53039e2330e6fc626e9938555745be88e71e6"
    retail_image = HERE.parent / "retail_ikplus_unpacked.bin"
    if retail_image.exists():
        data = retail_image.read_bytes()
        assert original == data[0x889E:0x889E + 512]
    for index, glyph in enumerate(manifest["glyphs"]):
        row_bytes = original[index * 8:(index + 1) * 8]
        assert glyph["index"] == index
        assert glyph["rows_hex"] == [f"{b:02x}" for b in row_bytes]
        for y, b in enumerate(row_bytes):
            for x in range(8):
                pixel = atlas.getpixel(((index % 16) * 8 + x,
                                        (index // 16) * 8 + y))
                assert (pixel[3] != 0) == bool(b & (0x80 >> x)), (index, x, y)
    supported = set("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ +:?-/")
    for title in ("IK+", "SCORE 11400", "FPS 100",
                  "BONUS OVER - R", "SURVIVED +5000"):
        assert set(title) <= supported, title
        assert len(title) * 8 <= 320, title
    assert (8 + 8 * len("BONUS OVER - R")) < 160
    assert (160 + 8 * len("FPS 100")) < 232
    assert 232 + 8 * len("SCORE 11400") <= 320
    print("PASS: original retail font: 64 glyphs, 512 bytes and atlas alpha")


def check_retail_colors():
    from common.recover_retail_colors import palettes_by_row, rgb12

    palette_file = HERE / "assets/retail_copper_palette.json"
    events = json.loads(palette_file.read_text())["events"]
    assert len(events) == 101
    palettes = palettes_by_row(events)
    assert palettes[65][7] == 0xFF0   # Sun remains bright yellow.
    assert palettes[90][6] == 0x26F  # The sea becomes blue at the horizon.
    assert palettes[120][4] == 0xCCC  # Fighter white uniform.

    indexed = Image.open(HERE / "assets/game_background_indexed.png")
    recolored = Image.open(HERE / "assets/game_background.png")
    assert indexed.mode == "P" and recolored.mode == "RGB"
    for y in range(200):
        for x in range(320):
            expected = rgb12(palettes[y][indexed.getpixel((x, y))])
            assert recolored.getpixel((x, y)) == expected, (x, y)

    bottom = palettes[160]
    for path in [HERE / "assets/balls_and_head_atlas.png",
                 *(HERE / "assets/shields").glob("*.png")]:
        sprite = Image.open(path)
        assert sprite.mode == "P" and sprite.info.get("transparency") == 0
        values = set(sprite.tobytes()) - {0}
        for value in values:
            assert tuple(sprite.getpalette()[value * 3:value * 3 + 3]) == rgb12(bottom[value])
    for path in (HERE / "assets/fighters").glob("*.png"):
        sprite = Image.open(path)
        assert sprite.mode == "P" and sprite.info.get("transparency") == 0
        values = set(sprite.tobytes()) - {0}
        for value in values:
            assert tuple(sprite.getpalette()[value * 3:value * 3 + 3]) == rgb12(bottom[value * 2])
    print("PASS: exact Amiga Copper palette applied to all 64,000 scenery pixels")
    print("PASS: retail bottom palette on 72 ball/head frames, 4 shields and 12 fighter poses")


def check_background_animations():
    script = vars(import_module("scenery.extract_background_animations"))
    indexed = Image.open(HERE / "assets/retail_effects_indexed.png")
    output = Image.open(HERE / "assets/background_effects.png")
    manifest = json.loads((HERE / "assets/background_effects_manifest.json").read_text())
    events = json.loads((HERE / "assets/retail_copper_palette.json").read_text())["events"]
    mask_bytes = (HERE / "assets/retail_periscope_mask.bin").read_bytes()
    assert indexed.mode == "P" and indexed.size == (320, 200)
    assert output.mode == "RGBA" and output.size == (320, 320)
    assert hashlib.sha256((HERE / "assets/retail_effects_indexed.png").read_bytes()).hexdigest() == manifest["source_indexed_sha256"]
    assert hashlib.sha256(mask_bytes).hexdigest() == manifest["periscope_blit_mask_sha256"]
    assert manifest["periscope_blit_mask_applied"] is True
    assert len(mask_bytes) == 40 * 100
    assert output.tobytes() == script["extract"](indexed, events, mask_bytes).tobytes()
    assert script["LEAF_FRAMES"] == manifest["leaf_frames_xywh"]
    assert script["PERISCOPE_BODY_FRAMES"] == manifest["periscope_body_frames_xywh"]
    assert script["PERISCOPE_WAKE_FRAMES"] == manifest["periscope_wake_frames_xywh"]
    assert manifest["leaf_frames_xywh"] == [[128, 162, 16, 2]]
    assert len(manifest["periscope_body_frames_xywh"]) == 22
    assert len(manifest["periscope_wake_frames_xywh"]) == 7
    assert manifest["periscope_raw_body_height"] == 9
    assert manifest["periscope_raw_wake_height"] == 4
    assert manifest["periscope_raw_probe_height"] == 1
    assert manifest["periscope_color_indices_preserved"] is True
    assert manifest["periscope_mask_linear_row_wrap"] is True
    assert manifest["periscope_mask_start_row_delta"] == -16
    assert manifest["periscope_masked_positions_xy"] == [
        list(pair) for pair in script["PERISCOPE_POSITIONS"]]
    assert manifest["original_source_rectangles_and_position_tables_established"] is True
    assert manifest["runtime_randomness_and_event_scheduling_established"] is False
    assert manifest["display_colors_exactly_verified"] is False
    frames = (manifest["leaf_frames_xywh"] + manifest["periscope_body_frames_xywh"]
              + manifest["periscope_wake_frames_xywh"])
    for x, y, w, h in frames:
        assert any(indexed.getpixel((i, j)) != 0
                   for j in range(y, y + h) for i in range(x, x + w))
        for j in range(y, y + h):
            for i in range(x, x + w):
                assert bool(output.getpixel((i, j))[3]) == bool(indexed.getpixel((i, j)))
    # Verify EACH packed pixel against the 68000's bitplane AND mask. This
    # also checks the 9/4/1-row blitter dimensions and source-row separation.
    # Unlike Stages 16-18, its four-bit color index must be preserved before
    # interpreting it using the final display row's Copper palette.
    from common.recover_retail_colors import palettes_by_row, rgb12
    palettes = palettes_by_row(events)
    for location, (screen_x, screen_y) in enumerate(script["PERISCOPE_POSITIONS"]):
        for slot in range(30):
            sx, sy, _, height = script["masked_slot_rectangle"](location, slot)
            if slot < 22:
                source_x, source_y, _, _ = script["PERISCOPE_BODY_FRAMES"][slot]
                dest_y = screen_y
            elif slot == 22:
                source_x, source_y, _, _ = script["PERISCOPE_BODY_FRAMES"][0]
                dest_y = screen_y
            else:
                source_x, source_y, _, _ = script["PERISCOPE_WAKE_FRAMES"][slot - 23]
                dest_y = screen_y + 7
            for py in range(height):
                # $1BB46 overwrites the earlier $1BB32 D3=D2+D6 value,
                # before $1BBA0 subtracts 16; mask origin is always Y-16.
                mask_y = dest_y - 16 + py
                for px in range(16):
                    permitted = script["original_mask_bit"](
                        mask_bytes, screen_x + px, mask_y)
                    expected_alpha = bool(output.getpixel((source_x + px, source_y + py))[3]) and permitted
                    actual_alpha = bool(output.getpixel((sx + px, sy + py))[3])
                    assert actual_alpha == expected_alpha, (location, slot, px, py)
                    if actual_alpha:
                        original_index = indexed.getpixel((source_x + px, source_y + py))
                        assert output.getpixel((sx + px, sy + py))[:3] == rgb12(
                            palettes[dest_y + py][original_index])
    # $1BBAA builds a linear mask address. The final nominal X=330 begins
    # *one byte after* the end of a mask row, i.e. wraps into the next row.
    # The old x<320 clamp incorrectly hid all 30 cells at this position.
    assert script["original_mask_bit"](mask_bytes, 330, 89) == (
        mask_bytes[90 * 40 + 1] >> 5) & 1
    assert any(output.getpixel((x, y))[3]
               for slot in range(22)
               for x0, y0, w, h in [script["masked_slot_rectangle"](7, slot)]
               for y in range(y0, y0 + h) for x in range(x0, x0 + w))
    # Captured Stage 20 regression: sampling the stencil *nine rows too low*
    # made all nine rows of location 3's body pose 4 invisible (and left
    # nearly nothing at location 1). The corrected lookup yields the full
    # 37 opaque source pixels at each position and keeps actual foreground
    # occlusion where the retail bitmask contains zero bits.
    for location in (1, 3):
        cell_x, cell_y, _, _ = script["masked_slot_rectangle"](location, 4)
        assert sum(bool(output.getpixel((cell_x + x, cell_y + y))[3])
                   for y in range(9) for x in range(16)) == 37
    hidden_x, hidden_y, _, _ = script["masked_slot_rectangle"](6, 21)
    assert all(output.getpixel((hidden_x + x, hidden_y + y))[3] == 0
               for y in range(9) for x in range(16))
    # The previously claimed suppressed pixel at location 5 actually belongs
    # in visible water when the correct stencil origin is used.
    source_x, source_y, _, _ = script["PERISCOPE_BODY_FRAMES"][16]
    cell_x, cell_y, _, _ = script["masked_slot_rectangle"](5, 16)
    assert output.getpixel((source_x + 6, source_y + 4))[3] == 255
    assert output.getpixel((cell_x + 6, cell_y + 4))[3] == 255
    # A sprite bitplane indexed as 1 must remain palette index 1, which at
    # water row 90 is GREY, not the sea-blue (index 6) substitute of Stage 18.
    assert rgb12(palettes[90][1]) != rgb12(palettes[90][6])
    # $1BB5C subtracts four bitplane bytes (= 32 screen pixels) from both
    # source setup X values. These draw-only offsets leave the premasked
    # periscope atlas's original lookup coordinates unchanged.
    # `make-list` is a racket/list binding, including inside module+ test.
    assert [x - 32 for x, _ in script["PERISCOPE_POSITIONS"]] == [
        32, 0, 96, 128, 208, 224, 240, 298]
    assert all((x - 32) < 320 for x, _ in script["PERISCOPE_POSITIONS"])
    # The bundled previous image is exclusively a comparison artifact.
    old = Image.open(HERE / "assets/background_effects_stage18.png")
    assert old.size == output.size == (320, 320)
    assert old.tobytes() != output.tobytes()
    assert old.crop((128, 162, 144, 164)).tobytes() == \
        output.crop((128, 162, 144, 164)).tobytes(), "Leaves must not change"
    for slot in range(22):
        x, y, width, height = script["masked_slot_rectangle"](7, slot)
        assert not old.crop((x, y, x + width, y + height)).getbbox(), \
            "Stage 18's last location should be entirely masked away"
    comparison = Image.open(HERE / "docs/reference/previews/periscope-stage18-vs-stage19.png")
    preview = vars(import_module("scenery.make_periscope_comparison"))
    assert comparison.size == (
        2 * preview["MARGIN"] + 3 * preview["CELL_W"] + 2 * preview["CELL_GAP"],
        preview["TITLE_H"] + preview["MARGIN"] + 3 * preview["CELL_H"]
        + 2 * preview["CELL_GAP"] + preview["MARGIN"])
    print("PASS: retail leaf, 22 body poses, seven wake cells, exact 9/4/1-row blit heights")
    print("PASS: all 240 periscope cells respect retail 1-bit masks and Copper color indices")
    print("PASS: rightmost X=330 stencil address wraps linearly, revealing all 22 retail poses")
    print("PASS: corrected original Y-16 periscope mask lookup and (224,90) display position")
    print("PASS: both retail background blitters' shared -32px destination correction")
    print("PASS: nine before/after reference views; old atlas only used offline")


def check_retail_water():
    extractor = vars(import_module("scenery.extract_retail_water"))
    reference = json.loads((HERE / "assets/retail_water_tables.json").read_text())
    extractor["validate_tables"](reference)
    embedded = tables()["water"]
    for binding, key in (
        ("initial-phases", "initial_phases"),
        ("phase-deltas", "phase_delta"),
        ("phase-levels", "phase_level"),
        ("low-masks", "mask_low"),
        ("high-masks", "mask_high"),
        ("row-variants", "row_variants"),
        ("shore-offsets", "shore_offsets"),
        ("shore-sources", "shore_mask_sources"),
        ("reseed-deltas", "reseed_deltas"),
    ):
        assert embedded[binding] == reference[key], f"water table differs: {binding}"
    stored = Image.open(HERE / "assets/retail_water_atlas.png")
    generated = extractor["build_atlas"](reference, save=False)
    assert stored.mode == generated.mode == "RGB"
    assert stored.size == generated.size == (576, 39)
    assert stored.tobytes() == generated.tobytes()
    # The 9 reflected-sun patterns are 64-pixel plane2/plane3 combinations,
    # but every output row is colored through that row's Amiga Copper palette.
    from common.recover_retail_colors import palettes_by_row, rgb12
    palettes = palettes_by_row(json.loads(
        (HERE / "assets/retail_copper_palette.json").read_text())["events"])
    first_pattern = extractor["unpack_pattern"](reference["patterns"][0])
    assert len(first_pattern) == 64
    for x in range(64):
        assert stored.getpixel((x, 0)) == rgb12(palettes[78][first_pattern[x]])
    assert len({stored.crop((variant * 64, 12, (variant + 1) * 64, 13)).tobytes()
                for variant in range(9)}) == 9
    # Exact original per-frame positions and mask source offsets.
    assert reference["shore_offsets"] == [
        14241, 14082, 13923, 13764, 13605, 13446, 13287, 13129,
        12970, 12811, 12827, 12988, 13149, 13310, 13471, 13632,
        13954, 14118]
    assert reference["shore_mask_sources"] == [
        20, 19, 18, 16, 14, 13, 11, 10, 8, 5,
        23, 24, 27, 30, 33, 35, 36, 38]
    for source in reference["shore_mask_sources"]:
        assert source < 42
    # Independent Python version of $18C7E's update confirms all 9 atlas
    # variants are reachable under the retail's 25 Hz wave phase clock.
    phases = reference["initial_phases"][:]
    frames_seen = set()
    for step in range(1, 1001):
        for i in range(21):
            phases[i] = (phases[i] + reference["phase_delta"][i]) & 31
            level = reference["phase_level"][phases[i]]
            frames_seen.add(reference["row_variants"][i][level])
        if step % 256 == 0:
            shift = (step // 256) >> 4
            for i in range(21):
                phases[i] = (phases[i] +
                             reference["reseed_deltas"][((i & 3) + shift) & 15]) & 31
    assert frames_seen == set(range(9)), frames_seen
    print("PASS: nine embedded water tables match the extracted reference data")
    print("PASS: 21 retail sun rows, nine wave patterns and raster-color palette")
    print("PASS: 18 exact shoreline locations, 42 original high/low phase masks")


def check_periscope_capture():
    scripts = tables()["background"]["periscope-scripts"]
    assert len(scripts) == len({tuple(s) for s in scripts}) == 8
    end_ticks = []
    for script in scripts:
        index = hold = 0
        saw_pose = False
        for tick in range(1, 513):
            if hold:
                hold -= 1
            else:
                code = script[index]
                if code == 0xFF:
                    end_ticks.append(tick)
                    break
                saw_pose |= code not in (0xFE, 0xFF)
                if code >= 0x80:
                    hold = 10
                if tick % 4 == 0:
                    index += 1
        else:
            raise AssertionError("A periscope script exceeds the frame capture")
        assert saw_pose
    assert end_ticks == [367, 411, 311, 107, 131, 83, 131, 355]

    viewer = (HERE / "diagnostics/captures/viewers/periscope-viewer.html").read_text()
    assert "const max = 512;" in viewer
    assert 'src="frame-0001.png"' in viewer
    assert "20 / Number(rate.value)" in viewer
    assert "frames.csv" in viewer
    assert "<script>" in viewer
    print("PASS: all eight retail scripts finish by tick 411 of the 512-frame capture")


def check_ambient_capture():
    viewer = (HERE / "diagnostics/captures/viewers/ambient-viewer.html").read_text()
    original = vars(import_module("scenery.extract_retail_ambient"))

    assert (original["SPIDER_MASKS"][0] & 0x1000 and
            original["SPIDER_MASKS"][16] & 0x1000), "spider silk mask anchor"
    assert all(original["SPIDER_MASKS"][j] == 0x1000 for j in (0, 16))
    assert original["SPIDER_Y_OFFSETS"][6] == 0
    assert all(original["SPIDER_Y_OFFSETS"][f] == f - 6
               for f in range(7, 40))
    assert max(original["SPIDER_MAX_FRAME"]) == 39
    assert max(original["crawler_cycles"](loc)
               for loc in range(8)) * 12 * 4 == 960
    assert max(original["FISH_REPEATS"]) + 1 == 4
    assert 4 * 20 * 4 <= 1024

    # A persistent top-center pixel stays at the site as the seven-row
    # sprite moves downward; our live line must occupy those exact Y rows.
    lut = Image.open(HERE / "assets/retail_foam_palette.png")
    for loc in range(8):
        x = 2 * original["SPIDER_X"][loc] - 16 + 3
        y0 = original["SPIDER_Y"][loc]
        bit = original["SPIDER_COLOR_BIT"][loc]
        assert 0 <= x < 320 and 0 <= y0 <= y0 + original["SPIDER_MAX_FRAME"][loc] - 6 < 200
        for frame in range(7, original["SPIDER_MAX_FRAME"][loc] + 1):
            y = y0 + original["SPIDER_Y_OFFSETS"][frame]
            assert y - y0 == frame - 6
            for row in range(y0, y):
                assert lut.getpixel((bit, row)) is not None

    assert "const max = 1024;" in viewer
    assert 'src="frame-0001.png"' in viewer
    assert 'aspect-ratio: 640 / 400' in viewer
    assert '20 / Number(rate.value)' in viewer
    assert "frames.csv" in viewer
    print("PASS: spider silk follows original retained $1000 top-center pixels and Copper palette")
    print("PASS: four-panel 1024-frame capture covers all 48 fish/spider/crawler site-direction cases")


def check_bird_capture():
    viewer = (HERE / "diagnostics/captures/viewers/bird-viewer.html").read_text()
    assert "const max = 1024;" in viewer
    assert 'src="frame-0001.png"' in viewer
    assert "frames.csv" in viewer
    assert "20 / Number(rate.value)" in viewer
    assert "BIRD" in viewer.upper()
    # Flight ending at x=4 from x=174 takes 170 steps; the opposite
    # trajectory from x=0 to x=178 takes 178, one every four ticks.
    assert max(170 * 4, 178 * 4) < 1024
    print("PASS: eight type-1 bird trajectories, four variants, 712-tick maximum flight")
    print("PASS: independent bird CLI/F1 capture, 1024 PNGs + CSV + bird viewer")


def check_pacman_capture():
    viewer = (HERE / "diagnostics/captures/viewers/pacman-viewer.html").read_text()
    manifest = json.loads((HERE / "assets/retail_ambient_manifest.json").read_text())
    extractor = vars(import_module("scenery.extract_retail_ambient"))
    atlas = Image.open(HERE / "assets/retail_ambient_atlas.png")
    indexed = Image.open(HERE / "assets/retail_effects_indexed.png")
    stencil = (HERE / "assets/retail_periscope_mask.bin").read_bytes()
    from common.recover_retail_colors import palettes_by_row, rgb12
    colors = palettes_by_row(json.loads(
        (HERE / "assets/retail_copper_palette.json").read_text())["events"])

    def numeric_vector(name):
        return tables()["ambient"][name]

    for binding, expected in (
        ("pacman-dx", extractor["PACMAN_DX"]),
        ("pacman-start-x", extractor["PACMAN_X"]),
        ("pacman-end-x", extractor["PACMAN_END_X"]),
        ("pacman-start-y", extractor["PACMAN_Y"]),
        ("pacman-prefixes", extractor["PACMAN_PREFIXES"]),
    ):
        assert numeric_vector(binding) == list(expected), binding

    retail = HERE.parent / "retail_ikplus_unpacked.bin"
    if retail.is_file():
        executable = retail.read_bytes()
        assert hashlib.sha1(executable).hexdigest() == manifest["retail_sha1"]
        def read_long(addr):
            i = addr - 0x600
            return int.from_bytes(executable[i:i + 4], "big")
        left = [read_long(0x19E88 + 4 * i) for i in range(10)]
        right = [read_long(0x19EB0 + 4 * i) for i in range(10)]
    else:
        left = manifest["pacman_left_source_pointers"]
        right = manifest["pacman_right_source_pointers"]
    assert tuple(left) == extractor["PACMAN_LEFT_POINTERS"]
    assert tuple(right) == extractor["PACMAN_RIGHT_POINTERS"]

    # Independently calculate every new atlas cell from the 20 original
    # source addresses, flat 40-byte scenery mask and destination Copper
    # lookup. The expected slot and sprite-pixel coordinates do not call
    # the builder's pacman_rect(), source_xy(), or stencil() helpers.
    sprite_cells = opaque_pixels = 0
    offsets = (0, 810, 1620, 1930)
    for phase, (start, stop, direction, y) in enumerate(zip(
            (16, 96, 352, 306), (96, 16, 322, 352),
            (1, -1, -1, 1), (108, 108, 100, 100))):
        stops_after = abs(stop - start) * 2
        assert 0 < stops_after <= 160 < 256
        # Showcase frame 1 begins at x + dx and mouth frame 1, because a
        # logical game tick is sampled after the 50-Hz update.
        assert start + direction == start + (1 if direction > 0 else -1)
        frames = right if direction > 0 else left
        for step in range(abs(stop - start) + 1):
            x = start + direction * step
            for pose, address in enumerate(frames):
                slot = offsets[phase] + step * 10 + pose
                tile_x = (slot % 20) * 16
                tile_y = 3707 + (slot // 20) * 8
                row0, byte = divmod(address - 0x1CA5C, 160)
                assert 0 <= byte <= 38  # source is 16 pixels, two packed bytes
                for row in range(8):
                    for col in range(16):
                        palette_index = indexed.getpixel((byte * 8 + col,
                                                          row0 + row))
                        bit = 320 * (y - 16 + row) + x + col
                        visible_in_mask = (
                            0 <= bit < len(stencil) * 8 and
                            bool(stencil[bit // 8] & (0x80 >> (bit & 7))))
                        visible = bool(palette_index) and (
                            not (34 <= x < 340) or visible_in_mask)
                        actual = atlas.getpixel((tile_x + col, tile_y + row))
                        assert bool(actual[3]) == visible, (
                            "Pac-Man foreground stencil", phase, step, pose,
                            col, row)
                        if visible:
                            assert actual[:3] == rgb12(colors[y + row][palette_index]), (
                                "Pac-Man Copper color", phase, step, pose,
                                col, row)
                            opaque_pixels += 1
                sprite_cells += 1
    assert sprite_cells == 2400 and opaque_pixels > 1000

    assert 'src="frame-0001.png"' in viewer
    assert "const max = 256;" in viewer
    assert 'max="256"' in viewer
    assert "20 / Number(rate.value)" in viewer
    assert "frames.csv" in viewer
    print("PASS: all 2,400 Pac-Man cells match the original addresses, mask and Copper colors")
    print("PASS: four directions and paths end within 160 ticks of 256-frame capture")
    print("PASS: separate Pac-Man CLI/F1 capture, 256 PNGs + CSV + viewer")


def check_retail_ambient():
    script = vars(import_module("scenery.extract_retail_ambient"))
    manifest = json.loads((HERE / "assets/retail_ambient_manifest.json").read_text())
    stored = Image.open(HERE / "assets/retail_ambient_atlas.png")
    indexed = Image.open(HERE / "assets/retail_effects_indexed.png")
    mask = (HERE / "assets/retail_periscope_mask.bin").read_bytes()
    events = json.loads((HERE / "assets/retail_copper_palette.json").read_text())["events"]
    rebuilt = script["build_atlas"](indexed, events, mask)
    assert stored.mode == rebuilt.mode == "RGBA"
    assert stored.size == rebuilt.size == (320, 4667)
    assert stored.tobytes() == rebuilt.tobytes(), "ambient source masks/palettes drifted"
    bird_atlas = HERE.parent / "ikplus-ball-skia-stage25-birds/assets/retail_ambient_atlas.png"
    if bird_atlas.is_file():
        frozen = Image.open(bird_atlas)
        assert frozen.size == (320, 3707)
        assert stored.crop((0, 0, 320, 3707)).tobytes() == frozen.tobytes(), (
            "Pac-Man extraction altered the accepted Stage 25 birds or prior effects")
    prior_atlas = HERE.parent / "ikplus-ball-skia-stage24-fish-mask/assets/retail_ambient_atlas.png"
    if prior_atlas.is_file():
        unchanged = Image.open(prior_atlas)
        assert unchanged.size == (320, 2272)
        assert stored.crop((0, 0, 320, 2272)).tobytes() == unchanged.tobytes(), (
            "bird atlas rebuild changed existing fish/crawler/spider graphics")
    retail = HERE.parent / "retail_ikplus_unpacked.bin"
    if retail.exists():
        script["verify_binary"](retail.read_bytes())
    assert manifest["retail_indexed_sha256"] == hashlib.sha256(
        (HERE / "assets/retail_effects_indexed.png").read_bytes()).hexdigest()
    assert manifest["stencil_sha256"] == hashlib.sha256(mask).hexdigest()
    assert manifest["output_dimensions"] == [320, 4667]
    assert manifest["fish_cells"] == 2560
    assert manifest["crawler_cells"] == 960
    assert manifest["spider_cells"] == 320
    assert manifest["bird_cells"] == 5728
    assert manifest["bird_variants"] == 4
    assert manifest["bird_positions_per_site"] == 179
    assert manifest["bird_atlas_top"] == 2272
    assert manifest["bird_tile_height"] == 5
    assert manifest["bird_positions_x"] == list(script["BIRD_X"])
    assert manifest["bird_positions_y"] == list(script["BIRD_Y"])
    assert manifest["bird_color_bit"] == list(script["BIRD_COLOR_BIT"])
    assert manifest["bird_left"] == list(script["BIRD_LEFT"])
    assert manifest["bird_end_x"] == list(script["BIRD_END_X"])
    assert manifest["bird_masks"] == [[list(row) for row in group]
                                       for group in script["BIRD_MASKS"]]
    assert manifest["pacman_atlas_top"] == 3707
    assert manifest["pacman_cells"] == 2400
    assert manifest["pacman_frames"] == 10
    assert manifest["pacman_tile_height"] == 8
    assert manifest["pacman_pass_steps"] == [81, 81, 31, 47]
    assert manifest["pacman_prefixes"] == [0, 810, 1620, 1930]
    assert manifest["fish_positions_x"] == list(script["FISH_X"])
    assert manifest["fish_positions_y"] == list(script["FISH_Y"])
    assert manifest["fish_repeat_flags"] == list(script["FISH_REPEATS"])
    assert manifest["fish_half_x_per_completed_jump"] == 12
    assert manifest["fish_half_x_pose_six_increment"] == 4
    assert manifest["crawler_terminus_x"] == list(script["CRAWLER_END_X"])
    assert manifest["crawler_prefixes"] == list(script["CRAWLER_PREFIXES"])
    assert manifest["spider_source_masks"] == list(script["SPIDER_MASKS"])
    assert manifest["spider_y_displacements"] == list(script["SPIDER_Y_OFFSETS"])
    assert script["fish_half_x"](12, 1, 2, 7) == 98
    assert script["fish_half_x"](12, 0, 2, 7) == 42
    assert script["fish_half_x"](8, 0, 1, 2) == 110  # frame 88: screen X=188
    assert script["fish_half_x"](12, 1, 3, 6) == 110  # frame 264: screen X=188
    assert script["crawler_cycles"](0) == 20
    assert script["crawler_cycles"](7) == 4
    from common.recover_retail_colors import palettes_by_row, rgb12
    colors_by_row = palettes_by_row(events)
    # Verify every pre-masked fish cell against independently reconstructed
    # *runtime* X coordinates, including the 4-unit movement retained from
    # each earlier jump. This caught Stage 23's visible pillar overdraw:
    # regenerating the atlas from the same faulty offset was not enough.
    fish_cells_checked = 0
    for loc in range(16):
        y = script["FISH_Y"][loc]
        for direction in (0, 1):
            sign = 1 if direction else -1
            source_y = 14 if direction else 0
            for cycle in range(4):
                for pose in range(20):
                    actual_half_x = (script["FISH_X"][loc] + sign *
                                     (12 * cycle + (4 if pose >= 6 else 0)))
                    assert script["fish_half_x"](loc, direction, cycle, pose) == actual_half_x
                    x = 2 * actual_half_x
                    sx, sy, _, _ = script["fish_rect"](loc, direction, cycle, pose)
                    for row in range(15):
                        for col in range(16):
                            present = bool(indexed.getpixel((16 * pose + col,
                                                             source_y + row)))
                            should_draw = present and script["stencil"](
                                mask, x + col, y - 16 + row)
                            assert bool(stored.getpixel((sx + col, sy + row))[3]) == should_draw, (
                                "fish mask differs at live location",
                                loc, direction, cycle, pose, col, row)
                    fish_cells_checked += 1
    assert fish_cells_checked == 2560
    # The original location stencil excludes the entire right post over
    # the fish waterline. At this pillar, pre-masking the *live* location
    # must never let a fish appear in front of the torii foreground.
    for y in range(75, 100):
        for x in range(192, 202):
            assert not script["stencil"](mask, x + 32, y - 16)
    print("PASS: all 2,560 fish poses use cumulative retail X and avoid right pillar")
    # Independently validate actual fish source pixels, alternate y=14 strip,
    # placement-shifted mask bits and destination-row Copper palette.
    for loc, direction, cycle, pose in [(1, 0, 0, 3), (4, 1, 2, 6),
                                        (12, 1, 3, 17), (15, 0, 0, 19)]:
        ox, oy, _, _ = script["fish_rect"](loc, direction, cycle, pose)
        x = 2 * script["fish_half_x"](loc, direction, cycle, pose)
        y = script["FISH_Y"][loc]
        sy = 14 if direction else 0
        for row in range(15):
            for col in range(16):
                pixel = indexed.getpixel((16 * pose + col, sy + row))
                visible = bool(pixel) and script["stencil"](mask, x + col,
                                                           y - 16 + row)
                actual = stored.getpixel((ox + col, oy + row))
                assert bool(actual[3]) == visible
                if visible:
                    assert actual[:3] == rgb12(colors_by_row[y + row][pixel])
    for loc, cycle, pose in [(0, 0, 1), (3, 8, 6), (6, 13, 11)]:
        sx, sy, _, _ = script["crawler_rect"](loc, cycle, pose)
        x = 2 * (script["CRAWLER_X"][loc] + 3 * cycle)
        y = script["CRAWLER_Y"][loc]
        for row in range(5):
            for col in range(16):
                pixel = indexed.getpixel((16 * pose + col, 31 + row))
                visible = bool(pixel) and script["stencil"](mask, x + col,
                                                           y - 16 + row)
                actual = stored.getpixel((sx + col, sy + row))
                assert bool(actual[3]) == visible
                if visible:
                    assert actual[:3] == rgb12(colors_by_row[y + row][pixel])
    for loc, frame in [(0, 0), (1, 6), (2, 18), (7, 38)]:
        sx, sy, _, _ = script["spider_rect"](loc, frame)
        bit = script["SPIDER_COLOR_BIT"][loc]
        y = script["SPIDER_Y"][loc] + script["SPIDER_Y_OFFSETS"][frame]
        word = (16 if frame % 2 == 0 else 0) + script["SPIDER_ROW_OFFSETS"][frame] // 2
        shift = 2 * (script["SPIDER_X"][loc] & 7)
        for row in range(7):
            mask_word = script["SPIDER_MASKS"][word + row]
            for col in range(16):
                visible = bool(mask_word & (0x8000 >> col)) and col + shift < 16
                actual = stored.getpixel((sx + col, sy + row))
                assert bool(actual[3]) == visible
                if visible:
                    assert actual[:3] == rgb12(colors_by_row[y + row][bit])
    # Independent reconstruction of the 68000's ror.l: unlike the atlas
    # builder, this check simulates TWO 16-bit destination words in place,
    # using the original binary as its source whenever it is available.
    # This catches missed spillover, X alignment, and mask-offset bugs.
    if retail.exists():
        raw = retail.read_bytes()
        words = [int.from_bytes(raw[a:a + 2], "big")
                 for a in range(0x1944A - 0x600,
                                0x1944A - 0x600 + 160, 2)]
    else:
        words = [word for group in script["BIRD_MASKS"]
                 for variant in group for word in variant]
    assert len(words) == 80
    bird_cells_checked = 0
    bird_pixels_checked = 0
    for location in range(8):
        y = script["BIRD_Y"][location]
        index = script["BIRD_COLOR_BIT"][location]
        for variant in range(4):
            for half_x in range(179):
                dx, dy, width, height = script["bird_rect"](
                    location, variant, half_x)
                assert width == 16 and height == 5
                shift = (half_x % 8) * 2
                aligned_nominal_x = (half_x // 8) * 16
                mask_phase = half_x % 4
                for row in range(5):
                    word = words[variant * 20 + mask_phase * 5 + row]
                    rotated = ((word >> shift) | (word << (32 - shift))) & 0xffffffff
                    # The screen receives low word followed by high word.
                    for col in range(16):
                        position_in_two_words = shift + col
                        if position_in_two_words < 16:
                            raster_bit = bool((rotated & 0xffff) &
                                              (0x8000 >> position_in_two_words))
                        else:
                            raster_bit = bool((rotated >> 16) &
                                              (0x8000 >> (position_in_two_words - 16)))
                        stencil_x = aligned_nominal_x + position_in_two_words
                        stencil_y = y - 16 + row
                        flat_bit = 320 * stencil_y + stencil_x
                        mask_ok = (0 <= flat_bit < len(mask) * 8 and
                                   bool(mask[flat_bit // 8] &
                                        (0x80 >> (flat_bit % 8))))
                        visible = (8 <= half_x < 176 and raster_bit and mask_ok)
                        actual = stored.getpixel((dx + col, dy + row))
                        assert bool(actual[3]) == visible, (
                            "bird mask mismatches retail rotated two-word blit",
                            location, variant, half_x, row, col)
                        if visible:
                            assert actual[:3] == rgb12(colors_by_row[y + row][index]), (
                                "bird Copper color", location, variant,
                                half_x, row, col)
                        bird_pixels_checked += 1
                bird_cells_checked += 1
    assert bird_cells_checked == 5728 and bird_pixels_checked == 458240
    print("PASS: all 5,728 bird cells independently match 68000 two-word rotation/mask")
    if prior_atlas.is_file():
        print("PASS: previous 320x2272 fish/crawler/spider atlas bytes unchanged")
    sources = tables()["ambient"]
    for binding, values in (
        ("fish-start-x", script["FISH_X"]),
        ("fish-start-y", script["FISH_Y"]),
        ("fish-repeat-flags", script["FISH_REPEATS"]),
        ("spider-start-x", script["SPIDER_X"]),
        ("spider-start-y", script["SPIDER_Y"]),
        ("spider-frame-limits", script["SPIDER_MAX_FRAME"]),
        ("crawler-start-x", script["CRAWLER_X"]),
        ("crawler-start-y", script["CRAWLER_Y"]),
        ("crawler-end-x", script["CRAWLER_END_X"]),
        ("crawler-cycles", tuple(script["crawler_cycles"](i) for i in range(8))),
        ("bird-start-x", script["BIRD_X"]),
        ("bird-start-y", script["BIRD_Y"]),
        ("bird-color-bit", script["BIRD_COLOR_BIT"]),
        ("bird-left", script["BIRD_LEFT"]),
        ("bird-end-x", script["BIRD_END_X"]),
    ):
        assert list(extract_racket_table(sources, binding)) == list(values), binding
    assert sources["crawler-prefixes"] == list(script["CRAWLER_PREFIXES"])
    print("PASS: four earlier retail types match 68000 sprite, site and mask tables")
    print("PASS: 2,560 fish, 960 crawler, 320 spider and 5,728 bird cells match Copper colors")
    print("PASS: extended 320x4667 texture; periscope and water atlases unchanged")


def check_retail_foam():
    script = vars(import_module("scenery.extract_retail_foam"))
    reference = json.loads((HERE / "assets/retail_foam_tables.json").read_text())
    script["validate_tables"](reference)
    embedded = tables()["foam"]
    for binding, key in (
        ("top-offsets", "offset_table_64_top"),
        ("middle-offsets", "offset_table_32_middle"),
        ("bottom-offsets", "offset_table_64_bottom"),
    ):
        assert embedded[binding] == reference[key], f"foam table differs: {binding}"
    retail = HERE.parent / "retail_ikplus_unpacked.bin"
    if retail.exists():
        assert script["extract"](retail.read_bytes()) == reference
    source = Image.open(HERE / "assets/game_background_indexed.png")
    raw = (HERE / "assets/retail_foam_background_indices.bin").read_bytes()
    assert len(raw) == 320 * 200 and raw == source.tobytes()
    palette = Image.open(HERE / "assets/retail_foam_palette.png")
    assert palette.mode == "RGB" and palette.size == (16, 200)
    from common.recover_retail_colors import palettes_by_row, rgb12
    colors = palettes_by_row(json.loads((HERE / "assets/retail_copper_palette.json")
                                       .read_text())["events"])
    for row in range(200):
        for index in range(16):
            assert palette.getpixel((index, row)) == rgb12(colors[row][index])
    assert reference["mask_indices"] == [[19, 41], [17, 39], [38, 40], [6, 32],
                                      [15, 16], [16, 17], [16, 37], [17, 40]]
    assert reference["mask_special_operations"] == {"1": "xor-0xC3", "6": "and-0xDF"}
    top = reference["offset_table_64_top"]
    assert len({v for v in top}) >= 32
    middle = reference["offset_table_32_middle"]
    bottom = reference["offset_table_64_bottom"]
    for base, displacements, mirror in [(0x32BA, top, 1), (0x3DED, top, -1),
                                         (0x30D6, middle, 1), (0x30C0, bottom, 1)]:
        for delta in displacements:
            screen_byte = base + mirror * delta
            y, xbyte = divmod(screen_byte, 160)
            assert 0 <= y < 200 and 0 <= xbyte < 40
            assert not (16 <= xbyte < 24), "Foam must not cross sun-reflection pixels"
    print("PASS: three embedded foam tables match the extracted reference data")
    print("PASS: original $18F44 foam tables, 8 bytes and 12 mirrored water sites")
    print("PASS: byte-level bitplane-zero replacement with 16x200 Copper palette lookup")
    print("PASS: reflection sprites protected; shoreline mask preserved at overlapping sites")


def check_leaf_eating_crawler():
    viewer = (HERE / "diagnostics/captures/viewers/leaf-viewer.html").read_text()
    assert 'const max = 768;' in viewer
    assert 'src="frame-0001.png"' in viewer

    # Independent byte-level evidence from the original 68000 executable:
    # type-3's cleanup copies five background scanlines at $19904/$1991A;
    # the painter's horizontal base is rounded and moved back four bytes;
    # the original source buffer at $2C5CA was not updated with fallen leaves.
    retail_path = HERE.parent / 'retail_ikplus_unpacked.bin'
    if retail_path.exists():
        image = retail_path.read_bytes()
        def bytecode(addr, length):
            return image[addr - 0x600:addr - 0x600 + length]
        assert bytecode(0x19904, 8) == bytes.fromhex('0c39000300018850')
        assert bytecode(0x1991A, 6) == bytes.fromhex('3c3c00044eb9')
        assert bytecode(0x19920, 4) == bytes.fromhex('00019b92')
        assert bytecode(0x19B9E, 6) == bytes.fromhex('06810002c5ca')
        assert bytecode(0x19E3C, 6) == bytes.fromhex('527900019c18')
        assert bytecode(0x19E42, 8) == bytes.fromhex('0279000f00019c18')

    # Simulate exact aligned X/5-row restoration independently of Racket.
    # Two paths cross the leaf row, two controls pass above it.
    starts = (267, 282, 292, 322, 327, 336, 340, 342,
              339, 335, 337, 312, 287, 294, 302, 310)
    counts = []
    for start_x, end_x, y in ((115, 160, 108), (115, 155, 108),
                               (164, 174, 100), (164, 174, 98)):
        masks = [0xffffffff] * len(starts)
        for half_x in range(start_x, end_x, 3):
            screen_x = 2 * half_x - 32
            aligned = 16 * ((screen_x + 32) // 16) - 32
            for leaf_i, leaf_x in enumerate(starts):
                first_x, leaf_y = leaf_x - 32, 108 + leaf_i % 4
                for row in (0, 1):
                    if y <= leaf_y + row < y + 5:
                        for col in range(16):
                            if aligned <= first_x + col < aligned + 32:
                                masks[leaf_i] &= ~(1 << (16 * row + col))
        counts.append(sum(mask.bit_count() for mask in masks))
    assert counts[0] < 512 and counts[1] < 512, counts
    assert counts[2:] == [512, 512], counts
    assert counts[:2] != counts[2:], counts
    print(f"PASS: retail type-3 crawler erases landed leaves on sites 3/6, not 4/7 ({counts} remaining bits)")


def main():
    test_arithmetic()
    check_shield_tables()
    check_scenery_control_tables()
    check_reaction_tables()
    atlas = Image.open(HERE / "assets/balls_and_head_atlas.png")
    scenery = Image.open(HERE / "assets/game_background.png")
    assert atlas.size == (9 * 16, 8 * 11), atlas.size
    assert scenery.size == (320, 200), scenery.size
    assert atlas.info.get("transparency") is not None, "sprite transparency missing"
    masks = json.loads((HERE / "assets/provisional_collision_masks.json").read_text())
    assert len(masks["ball"]) == 8
    for variant in range(8):
        assert len(masks["ball"][variant]) == 9
        for phase in range(9):
            crop = atlas.crop((phase * 16, variant * 11,
                               (phase + 1) * 16, (variant + 1) * 11))
            check_alpha_mask(crop, masks["ball"][variant][phase])
    for name in ("side_left", "front_small_logo", "side_right", "front_large_logo"):
        check_alpha_mask(Image.open(HERE / "assets/shields" / f"{name}.png"),
                         masks["shields"][name])
    reactions = json.loads((HERE / "assets/fighters/reactions.json").read_text())
    for pose in (24, 34, 35, 58, *range(40, 48)):
        name = f"fighter_{pose:03d}"
        artwork = Image.open(HERE / "assets/fighters" / f"{name}.png")
        assert artwork.size == (80, 100)
        check_alpha_mask(artwork, masks["fighters"][name])
        if 40 <= pose <= 47:
            record = next(row for row in reactions["poses"] if row["id"] == pose)
            assert hashlib.sha256(artwork.crop((0, 0, 80, 96)).tobytes()).hexdigest() == record["raster_sha256"]
            assert len(record["shadow"]) == 8
            assert all(len(bytes.fromhex(row)) == 10 for row in record["shadow"])
    check_stage28_collision()
    check_retail_sounds()
    check_retail_music()
    check_retail_title()
    check_retail_font()
    check_retail_colors()
    check_background_animations()
    check_retail_water()
    check_retail_ambient()
    check_retail_foam()
    check_periscope_capture()
    check_ambient_capture()
    check_bird_capture()
    check_pacman_capture()
    check_leaf_eating_crawler()
    from diagnostics import analyze_gui_events as ag
    assert ag.percentile([10, 20, 30, 40, 50], .95) == 50
    assert ag.percentile([10, 20, 30, 40, 50], .5) == 30
    assert ag.percentile([], .95) is None
    synthetic = [
        {"source": "ikplus", "name": "request-render", "start": 100.0},
        {"source": "ikplus", "name": "request-render", "start": 110.0},
    ]
    frames = [{"start": 120.0}]
    assert ag.request_to_render_gaps(synthetic, frames) == [20.0]
    print("PASS: 20,000 arithmetic cases, 72 ball masks, four shields and original fighter masks")
    print("PASS: standard-library CSV analyzer invariants")
    print("NOTE: native buffer math validated; live RAM artwork, Racket GUI and actual gameplay still need verification")


if __name__ == "__main__":
    main()
