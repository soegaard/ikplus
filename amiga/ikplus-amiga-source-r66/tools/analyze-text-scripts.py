#!/usr/bin/env python3
"""Extract the two IK+ text grammars, their bounded tables and exact byte streams.

This is a static retail-image analysis, not a game emulator.  Font characters
come from the five-row font, not ASCII punctuation.  The scene grammar's $5F
exclusion is intentional here: the original code skips the stored U-umlaut.
Only docs/text-scripts.json is written.  --check compares the saved extraction.
"""

from __future__ import annotations

import argparse
import hashlib
import json
from collections import Counter, defaultdict
from pathlib import Path


PROJECT = Path(__file__).resolve().parents[1]
ORIGIN = 0x600
IMAGE_SIZE = 362496
IMAGE_SHA256 = "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d"
GLYPHS = dict(zip(range(0x30, 0x60),
                  "0123456789,!.+©█ ABCDEFGHIJKLMNOPQRSTUVWXYZ=-'/Ü"))
# Keep this explicit: index $0C is a full stop, not the ASCII '<'.
assert len(GLYPHS) == 48 and GLYPHS[0x3C] == "." and GLYPHS[0x40] == " "

# Label, address, physical length, next label, formatter style.  The English
# auxiliary allocation contains 25 pointers followed by 16 zero longwords;
# the selector can read only the first 32 slots.  The German table ends at 24.
FIXED_TABLES = (
    ("AuxiliaryMessagePointers", 0x200E, 164, "EnglishAuxiliaryMessage00", "pointers_aux_en"),
    ("AuxiliaryTextPadding", 0x2483, 1, "AuxiliaryMessageColors", "padding"),
    ("AuxiliaryMessageColors", 0x2484, 40, "RunTitlePresentation", "aux_colors"),
    ("FighterNameLengths", 0x8324, 3, "FighterNameOffsets", "bytes"),
    ("FighterNameOffsets", 0x8327, 3, "EnglishFighterNames", "bytes"),
    ("EnglishFighterNames", 0x832A, 15, "FighterNameTextColors", "names"),
    ("FighterNameTextColors", 0x8339, 3, "SceneMessageLineOffsets", "bytes"),
    ("SceneMessageLineOffsets", 0x833C, 16, "EnglishSceneMessage00", "line_offsets"),
    ("SceneMessageWidths", 0x88FD, 41, "SceneMessagePointers", "widths"),
    ("SceneMessagePointers", 0x8926, 168, "SceneMessageColors", "pointers_scene_en"),
    ("SceneMessageColors", 0x89CE, 48, "MessageSpeakerAnimationFlags", "scene_values"),
    ("MessageSpeakerAnimationFlags", 0x89FE, 48, "InterpretSceneMessage", "scene_values"),
    ("Font8x5Rows", 0x909E, 240, "HitReactionEffectXOffsets", "font"),
    ("EnglishBeltNames", 0xAA12, 192, "Fighter0BeltColors", "belts"),
    ("EnglishHighScoreHeadings", 0xAB32, 28, "DrawHighScoreHeadings", "fixed_text"),
    ("GermanSceneMessageWidths", 0x1B844, 42, "GermanSceneMessagePointers", "widths"),
    ("GermanSceneMessagePointers", 0x1B86E, 168, "GermanAuxiliaryMessage00", "pointers_scene_de"),
    ("GermanAuxiliaryMessagePointers", 0x1B9A4, 96, "GermanFighterNameLengthsCopy", "pointers_aux_de"),
    ("GermanFighterNameLengthsCopy", 0x1BA04, 3, "GermanFighterNameOffsetsCopy", "bytes"),
    ("GermanFighterNameOffsetsCopy", 0x1BA07, 3, "GermanFighterNames", "bytes"),
    ("GermanFighterNames", 0x1BA0A, 15, "GermanFighterNameColorsCopy", "names"),
    ("GermanFighterNameColorsCopy", 0x1BA19, 3, "GermanTimeHudText", "bytes"),
    ("GermanTimeHudText", 0x1BA1C, 6, "GermanHighScoreHeadings", "hud_fixed_text"),
    ("GermanHighScoreHeadings", 0x1BA22, 28, "GermanBeltNames", "fixed_text"),
    ("GermanBeltNames", 0x1BA3E, 192, "DrawBonusSpriteAndShield", "belts"),
)

POINTER_TABLES = (
    ("scene_en", "SceneMessagePointers", 0x8926, 42, "scene", "English", 0x88FD),
    ("scene_de", "GermanSceneMessagePointers", 0x1B86E, 42, "scene", "German", 0x1B844),
    ("aux_en", "AuxiliaryMessagePointers", 0x200E, 41, "auxiliary", "English", None),
    ("aux_de", "GermanAuxiliaryMessagePointers", 0x1B9A4, 24, "auxiliary", "German", None),
)

# These are existing decoded instruction starts.  Exact opcode bytes prevent a
# later source edit from silently changing the conclusions of this extractor.
EVIDENCE = (
    (0x1EFE, "4eb900001f1c", "auxiliary draw caller after the frame-specific signed hold > 20 gate"),
    (0x1F08, "4eb900001f1c", "alternate auxiliary draw order for color 15"),
    (0x6044, "4eb81f1c", "remaining-time award caller only requires a nonzero auxiliary hold"),
    (0x6560, "4eb81f1c", "fight-frame caller only requires a nonzero auxiliary hold"),
    (0x1F20, "0240001f", "auxiliary ID is masked to five bits"),
    (0x1F32, "0c400060", "special branch compares the scaled ID with $60 (ID 24)"),
    (0x1F3E, "0c460032", "special branch uses signed word countdown <= 50"),
    (0x1F46, "20c053b8136666f8", "successive longword writes and code-word decrement loop"),
    (0x1F4E, "41f90000200e", "English auxiliary table base"),
    (0x1F5C, "41f90001b9a4", "German auxiliary table base"),
    (0x1F62, "20300000", "indexed auxiliary pointer read"),
    (0x1F6A, "4278095242780954", "null pointer clears auxiliary hold and ID"),
    (0x1F78, "31fc0258065831fc00a00950", "auxiliary origin: cell 600 plus one scanline"),
    (0x1F90, "0c00009c", "auxiliary next-row token"),
    (0x1FA6, "0c40009b", "auxiliary end token"),
    (0x1FAE, "0c400014", "auxiliary numeric skips include zero through twenty"),
    (0x1FBA, "0c40009f", "player-zero belt substitution token"),
    (0x1FD8, "0c4000a0", "player-one belt substitution token"),
    (0x1FF6, "0c400020", "auxiliary $20 advances without painting"),
    (0x1FFE, "044000304eb90000a5e8", "auxiliary fallback subtracts $30 and calls small glyph painter"),
    (0x7E72, "b43c0028", "message update rejects changed IDs >= 40"),
    (0x7E78, "41f9000088fd", "English scene widths"),
    (0x7E86, "41f90001b844", "German scene widths"),
    (0x8A3A, "0c400028", "scene interpreter accepts zero-extended IDs below 40"),
    (0x8A70, "41f9000089ce", "shared scene color bytes"),
    (0x8A84, "41f900008926", "English scene pointers"),
    (0x8A92, "41f90001b86e", "German scene pointers"),
    (0x8AA8, "0c40000a", "scene bytes below ten enter the blank-glyph count loop"),
    (0x8ACE, "0c40000d", "scene name substitutions are $0A through $0C"),
    (0x8AE4, "41f900008324", "both languages use the original name-length table"),
    (0x8AEE, "41f900008327", "both languages use the original name-offset table"),
    (0x8B02, "41f900008339", "both languages use the original name-color table"),
    (0x8B12, "41f90000832a", "English substituted names"),
    (0x8B20, "41f90001ba0a", "German substituted names"),
    (0x8B44, "0c400030", "scene glyph lower bound"),
    (0x8B4C, "0c40005f6c00000e", "scene glyph upper bound is exclusive; $5F is skipped"),
    (0x8B60, "0c40009a", "scene double-height token"),
    (0x8B86, "0c40009b", "scene end token"),
    (0x8B94, "0c40009c", "scene next-line token"),
    (0x8BA0, "0c000003", "scene line advance stops at line index three"),
    (0x8BBE, "0c40009d", "scene packed-BCD substitution token"),
    (0x8BFC, "0c40009e", "scene normal-height token"),
    (0x8C1A, "523808816b000008", "scene byte cursor increments then exits when negative"),
    (0xA604, "0240003f", "small painter masks the font index to six bits"),
    (0xA908, "41f90000aa12", "English eight-byte belt names"),
    (0xA916, "41f90001ba3e", "German eight-byte belt names"),
    (0xAB60, "41f90000ab32", "English fixed-length high-score heading"),
    (0xAB6E, "41f90001ba22", "German fixed-length high-score heading"),
    (0x6B58, "41f90001ba1c", "German fixed-length HUD time label"),
    (0x1172, "0c38002607df", "conditional auxiliary ID 24 request at packed-BCD time $26"),
    (0x117C, "41f8fe4a4a6807d0", "sign-extended $FE4A + 2000 addresses startup status $061A"),
    (0x1188, "31fc00c8095231fc00180954", "conditional request sets hold 200 and auxiliary ID 24"),
    (0x5E14, "41f85cd0", "result-message nibble source"),
    (0x5E30, "41f85cec", "no-human result-message choices"),
    (0x5E38, "11c00694", "save selected result-message ID"),
    (0x5EEC, "11f806940691", "publish selected result-message ID"),
    (0x6928, "4240d038060cd038060a", "Help ID = human count plus human flag for slot one"),
    (0x693A, "303c0004", "keyboard signature messages begin at ID 4"),
    (0x693E, "45f900006a68", "keyboard signature source; full mapping remains in R6 guide"),
    (0x6956, "0c430014", "twenty signature comparisons"),
    (0x6960, "31c00954", "publish keyboard auxiliary-message ID"),
)

SCENE_IMMEDIATES = (
    (0x5F74, 36, "inactive human fighter zero"),
    (0x5FBA, 37, "inactive human fighter one"),
    (0x5FF0, 35, "return wholly inactive human session to title"),
    (0x602A, 16, "remaining-time award"),
    (0x61AA, 17, "match over"),
    (0xA1A2, 19, "score did not qualify"),
    (0xA1C8, 20, "practice recommendation after qualification failure/zero score"),
    (0xA234, 18, "high-score candidate located after sorting"),
    (0xB7CA, 22, "shield-bonus instructions"),
    (0xB828, 21, "shield-bonus survival award"),
    (0xC68A, 32, "bomb-bonus instructions"),
    (0xC6E2, 21, "bomb-bonus survival award"),
)
HIDE_SCENE_WRITES = (0x6120, 0x647E, 0x7834, 0xA440, 0xB7EE,
                     0xB834, 0xB924, 0xC6A8, 0xC6EE, 0xC7F8)


def glyph_text(data: bytes) -> str:
    return "".join(GLYPHS.get(v, f"<${v:02X}>") for v in data)


def lex(data: bytes, grammar: str, address: int) -> list[dict]:
    """Keep exact source bytes and separate painted glyphs from cursor operations."""
    out: list[dict] = []
    for offset, value in enumerate(data):
        item = dict(offset=offset, runtime_address=address+offset, bytes=[value])
        if grammar == "scene":
            if value < 10:
                item.update(kind="blank_count", cells=value or 256)
            elif 10 <= value <= 12:
                item.update(kind="ranked_name", rank=value-10)
            elif 0x30 <= value < 0x5F:
                item.update(kind="font_blank" if value == 0x40 else "glyphs",
                            text=GLYPHS[value], glyph_indices=[value-0x30])
            elif value in (0x9A, 0x9B, 0x9C, 0x9D, 0x9E):
                item.update(kind={0x9A: "double_height", 0x9B: "end", 0x9C: "next_line",
                                  0x9D: "number_bcd", 0x9E: "normal_height"}[value])
                if value in (0x9A, 0x9E):
                    item["leading_byte"] = offset == 0
            else:
                item.update(kind="ignored", font_character_if_available=GLYPHS.get(value))
        else:
            if value <= 0x14:
                item.update(kind="advance_cells", cells=value)
            elif value == 0x20:
                item.update(kind="space_without_paint", cells=1)
            elif value in (0x9B, 0x9C):
                item.update(kind="end" if value == 0x9B else "next_row")
            elif value in (0x9F, 0xA0):
                item.update(kind="belt_name", fighter_slot=value-0x9F, cells=8)
            else:
                glyph = (value-0x30) & 0x3F
                if glyph >= 48:
                    raise ValueError(f"Stored auxiliary fallback exceeds verified font at ${address+offset:X}")
                item.update(kind="glyphs", text=GLYPHS[glyph+0x30], glyph_indices=[glyph])
        # Compact only runs with identical semantics; every source byte remains.
        if out and item["kind"] in ("glyphs", "font_blank", "space_without_paint", "next_row") \
                and item["kind"] == out[-1]["kind"]:
            previous = out[-1]
            previous["bytes"].extend(item["bytes"])
            if "text" in item:
                previous["text"] += item["text"]
                previous["glyph_indices"].extend(item["glyph_indices"])
            if "cells" in item:
                previous["cells"] += item["cells"]
        else:
            out.append(item)
    return out


def program(tokens: list[dict], compact: bool = False) -> str:
    text = []
    for item in tokens:
        kind, count = item["kind"], len(item["bytes"])
        if kind == "glyphs":
            text.append(item["text"])
        elif kind == "font_blank":
            text.append(" "*count if compact else f"<BLANK40:{count}>")
        elif kind == "space_without_paint":
            text.append(" "*count if compact else f"<SPACE20:{count}>")
        elif kind == "blank_count":
            text.append(f"<BLANKS:{item['cells']}>")
        elif kind == "advance_cells":
            text.append(f"<ADVANCE:{item['cells']}>")
        elif kind == "ranked_name":
            text.append(f"<NAME{item['rank']+1}>")
        elif kind == "belt_name":
            text.append(f"<BELT{item['fighter_slot']}>")
        elif kind == "next_row":
            text.append(f"<ROW+{count}>")
        elif kind == "ignored":
            value = item["bytes"][0]
            char = f"={item['font_character_if_available']}" if item['font_character_if_available'] else ""
            text.append(f"<IGNORED:${value:02X}{char}>")
        else:
            text.append({"next_line": "<LINE>", "end": "<END>", "number_bcd": "<BCD84C>",
                         "double_height": "<DOUBLE>", "normal_height": "<NORMAL>"}[kind])
    return "".join(text)


def analyze(raw: bytes) -> dict:
    if len(raw) != IMAGE_SIZE or hashlib.sha256(raw).hexdigest() != IMAGE_SHA256:
        raise ValueError("Input is not the exact known unpacked retail image")

    def at(address: int, count: int) -> bytes:
        if count < 0 or address < ORIGIN or address+count > ORIGIN+len(raw):
            raise ValueError(f"Out-of-image read at ${address:X}")
        return raw[address-ORIGIN:address-ORIGIN+count]

    def evidence(address: int, hexbytes: str, meaning: str) -> dict:
        expected = bytes.fromhex(hexbytes)
        if at(address, len(expected)) != expected:
            raise ValueError(f"Opcode evidence changed at ${address:X}")
        return dict(runtime_address=address, bytes=list(expected), meaning=meaning)

    proofs = [evidence(*row) for row in EVIDENCE]
    for address, value, reason in SCENE_IMMEDIATES:
        proofs.append(evidence(address, f"11fc00{value:02x}0691", reason))
    for address in HIDE_SCENE_WRITES:
        proofs.append(evidence(address, "11fc00ff0691", "suppress scene message with $FF"))

    def data_record(label: str, address: int, length: int, following: str, style: str) -> dict:
        data = at(address, length)
        return dict(label=label, runtime_address=address, file_offset=address-ORIGIN,
                    byte_count=length, end_address_exclusive=address+length,
                    following_label=following, display_style=style,
                    bytes=list(data), sha256=hashlib.sha256(data).hexdigest())

    tables = [data_record(*spec) for spec in FIXED_TABLES]
    pointers, streams = [], {}
    for key, label, base, count, grammar, language, widths in POINTER_TABLES:
        entries = []
        for ident in range(count):
            target = int.from_bytes(at(base+ident*4, 4), "big")
            entry = dict(id=ident, slot_address=base+ident*4, target_address=target)
            if grammar == "scene":
                entry.update(interpreter_accepts_id=ident < 40,
                             width_cells_without_panel_border=at(widths+ident, 1)[0] if ident < 40 else None,
                             color_index=at(0x89CE+ident, 1)[0],
                             speaker_animation_flag=at(0x89FE+ident, 1)[0])
            else:
                entry.update(within_masked_selector=ident < 32,
                             color_index=at(0x2484+ident, 1)[0] if ident < 32 else None)
            if target:
                if target not in streams:
                    owner_language = language
                    stream_label = f"{owner_language}{'Scene' if grammar == 'scene' else 'Auxiliary'}Message{ident:02X}"
                    if grammar == "scene":
                        limit = 0x88FD if language == "English" else 0x1B844
                    else:
                        limit = 0x2483 if language == "English" else 0x1B9A4
                    end = target
                    while end < min(limit, target+128 if grammar == "scene" else limit):
                        end += 1
                        if at(end-1, 1) == b"\x9b":
                            break
                    if at(end-1, 1) != b"\x9b":
                        raise ValueError(f"No bounded end token for {stream_label}")
                    payload = at(target, end-target)
                    tokens = lex(payload, grammar, target)
                    streams[target] = dict(label=stream_label, runtime_address=target,
                                           end_address_exclusive=end, grammar=grammar,
                                           storage_language=owner_language, bytes=list(payload),
                                           byte_count=len(payload), tokens=tokens,
                                           program=program(tokens), readable=program(tokens, True),
                                           references=[])
                stream = streams[target]
                if stream["grammar"] != grammar:
                    raise ValueError("One stream unexpectedly uses both grammars")
                entry["target_label"] = stream["label"]
                stream["references"].append(dict(table_key=key, id=ident, slot_address=base+ident*4))
            else:
                entry["target_label"] = None
            entries.append(entry)
        pointers.append(dict(key=key, label=label, runtime_address=base,
                             stored_entry_count=count, entries=entries))

    # This adjacent, terminated text has no table pointer.  It is not a second
    # part of ID 24: the interpreter has already returned at the preceding $9B.
    orphan_start, orphan_end = 0x246C, 0x2483
    payload = at(orphan_start, orphan_end-orphan_start)
    tokens = lex(payload, "auxiliary", orphan_start)
    streams[orphan_start] = dict(label="UnreferencedAuxiliaryFourTimesText",
                                runtime_address=orphan_start, end_address_exclusive=orphan_end,
                                grammar="auxiliary", storage_language="English", bytes=list(payload),
                                byte_count=len(payload), tokens=tokens, program=program(tokens),
                                readable=program(tokens, True), references=[])
    stream_list = sorted(streams.values(), key=lambda s: s["runtime_address"])
    region_ends = {0x2483: "AuxiliaryTextPadding", 0x88FD: "SceneMessageWidths",
                   0x1B844: "GermanSceneMessageWidths", 0x1B9A4: "GermanAuxiliaryMessagePointers"}
    for stream in stream_list:
        start, end = stream["runtime_address"], stream["end_address_exclusive"]
        following = streams[end]["label"] if end in streams else region_ends.get(end)
        if following is None:
            raise ValueError(f"Unclassified gap after {stream['label']}")
        tables.append(data_record(stream["label"], start, end-start, following, "stream"))
        if b"".join(bytes(t["bytes"]) for t in stream["tokens"]) != at(start, end-start):
            raise ValueError("Token round-trip differs from original stream")
        stream["ignored_byte_addresses"] = [t["runtime_address"] for t in stream["tokens"]
                                             if t["kind"] == "ignored"]
        expected_hits = sorted(ref["slot_address"] for ref in stream["references"])
        hits, position = [], 0
        while (found := raw.find(start.to_bytes(4, "big"), position)) != -1:
            hits.append(found+ORIGIN)
            position = found+1
        stream["raw_longword_address_pattern_matches"] = hits
        stream["unclassified_raw_address_pattern_matches"] = sorted(set(hits)-set(expected_hits))
        if not set(expected_hits) <= set(hits):
            raise ValueError("Pointer reference missing from raw address-pattern scan")

    intervals = [(s["runtime_address"], s["end_address_exclusive"]) for s in stream_list]
    overlaps = [(left, right) for i, left in enumerate(intervals) for right in intervals[i+1:]
                if right[0] < left[1]]
    if overlaps:
        raise ValueError("Unexpected interior shared tail; update the extraction model")
    aliases = [dict(target_address=s["runtime_address"], target_label=s["label"], references=s["references"])
               for s in stream_list if len(s["references"]) > 1]
    equal_payloads = defaultdict(list)
    for s in stream_list:
        equal_payloads[bytes(s["bytes"])].append(s["runtime_address"])
    duplicates = [dict(addresses=addresses, bytes=list(data))
                  for data, addresses in equal_payloads.items() if len(addresses) > 1]

    outcome = at(0x5CD0, 28)
    demo = at(0x5CEC, 32)
    normal_result_ids = sorted({b >> 4 for i, b in enumerate(outcome) if i % 7 != 0})
    selector_refs = defaultdict(list)
    for ident in normal_result_ids:
        offsets = [i for i, b in enumerate(outcome) if i % 7 != 0 and b >> 4 == ident]
        selector_refs[ident].append(dict(kind="ranked_human_result", table_address=0x5CD0,
                                         table_byte_addresses=[0x5CD0+i for i in offsets],
                                         publish_address=0x5EEC))
    for ident in sorted(set(demo)):
        selector_refs[ident].append(dict(kind="no_human_result_choice", table_address=0x5CEC,
                                         selector_indices=[i for i, v in enumerate(demo) if v == ident],
                                         publish_address=0x5EEC))
    for address, ident, reason in SCENE_IMMEDIATES:
        selector_refs[ident].append(dict(kind="immediate_write", instruction_address=address, reason=reason))
    selector_ids = sorted(selector_refs)
    for table in pointers:
        for entry in table["entries"]:
            if table["key"].startswith("scene"):
                entry["reviewed_selection_evidence"] = selector_refs.get(entry["id"], [])
                entry["selection_status"] = ("outside_scene_ID_gate" if entry["id"] >= 40 else
                                             "selector_found" if entry["id"] in selector_refs else
                                             "no_selector_found_in_reviewed_paths")
            else:
                ident = entry["id"]
                entry["selection_status"] = ("Help_participant_formula" if ident < 4 else
                                             "keyboard_signature" if ident < 24 else
                                             "conditional_startup_status_path" if ident == 24 else
                                             "no_selector_found_in_reviewed_paths" if ident < 32 else
                                             "outside_masked_selector")
                if 4 <= ident < 24:
                    entry["keyboard_signature_address"] = 0x6A68+4*(ident-4)
                    entry["keyboard_signature_index"] = ident-4
                    entry["keyboard_reference"] = "keyboard-commands.json:auxiliary_signatures"

    # Exactly eight possible masked German reads fall beyond its real table.
    german_overreads = [dict(id=ident, read_address=0x1B9A4+4*ident,
                             bytes=list(at(0x1B9A4+4*ident, 4)),
                             value=int.from_bytes(at(0x1B9A4+4*ident, 4), "big"),
                             classification="following name metadata/text, not a script pointer")
                        for ident in range(24, 32)]
    names = []
    for language, base in (("English", 0x832A), ("German", 0x1BA0A)):
        for slot, (length, offset) in enumerate(zip(at(0x8324, 3), at(0x8327, 3))):
            data = at(base+offset, length)
            names.append(dict(language=language, fighter_slot=slot, runtime_address=base+offset,
                              glyph_count=length, bytes=list(data), text=glyph_text(data),
                              color_index=at(0x8339+slot, 1)[0]))
    belts = []
    for language, base in (("English", 0xAA12), ("German", 0x1BA3E)):
        for rank in range(24):
            data = at(base+8*rank, 8)
            belts.append(dict(language=language, rank_index=rank, runtime_address=base+8*rank,
                              bytes=list(data), text=glyph_text(data)))
    font = [dict(code=value, glyph_index=value-0x30, text=GLYPHS[value],
                 runtime_address=0x909E+5*(value-0x30), rows=list(at(0x909E+5*(value-0x30), 5)),
                 accepted_by_scene_stream=value < 0x5F)
            for value in range(0x30, 0x60)]
    counts = Counter(t["kind"] for s in stream_list for t in s["tokens"])
    # The emitted region list contains all data exactly once.  Neither language
    # overreads nor opcode evidence is included in the formatter's owned regions.
    tables.sort(key=lambda t: t["runtime_address"])
    for a, b in zip(tables, tables[1:]):
        if a["end_address_exclusive"] > b["runtime_address"]:
            raise ValueError("Formatter regions overlap")

    return dict(
        schema_version=1,
        provenance=dict(sha256=IMAGE_SHA256, image_size_bytes=len(raw), load_address=ORIGIN,
                        input_note="Saved R2 rebuilt image matching the retail reference hash"),
        scope="Static grammar, font, table and selector analysis; no game execution or suspicious-branch execution",
        tables=tables,
        tables_sha256=hashlib.sha256(b"".join(bytes(t["bytes"]) for t in tables)).hexdigest(),
        pointer_tables=pointers, streams=stream_list, font=font,
        grammars=dict(
            scene=dict(interpreter_address=0x8A2E, accepted_IDs=list(range(40)),
                       maximum_consumed_source_bytes=128, end_byte=0x9B,
                       literal_range_inclusive=[0x30, 0x5E], ignored_5f=True,
                       blank_count_range=[0, 9], zero_blank_count_cells=256,
                       rank_substitution_bytes=[0x0A, 0x0B, 0x0C],
                       double_height_byte=0x9A, next_line_byte=0x9C,
                       number_bcd_byte=0x9D, normal_height_byte=0x9E,
                       initial_line=0, line_offsets=[int.from_bytes(at(0x833C+4*i, 4), "big") for i in range(4)],
                       leading_double_height_behavior="save current line then select line 3; do not reset column",
                       leading_normal_height_behavior="restore saved line; do not reset column",
                       next_line_behavior="if line < 3, increment and reset column to left edge + 1; otherwise no change",
                       unrecognized_byte_behavior="skip byte without advancing the glyph column"),
            auxiliary=dict(interpreter_address=0x1F1C, ID_mask=31,
                           maximum_consumed_source_bytes=None, end_byte=0x9B,
                           numeric_advance_range=[0, 0x14], zero_advance_cells=0,
                           space_without_paint_byte=0x20, next_row_byte=0x9C,
                           belt_substitution_bytes=[0x9F, 0xA0],
                           initial_base_cell=600, initial_scanline_byte_offset=160,
                           next_row_base_increment=40, painter_horizontal_offset_mask=255,
                           painter_cell_mask=1023, painter_font_index_mask=63,
                           fallback_behavior="font index (byte - $30) AND $3F; no source-font bound check")),
        substitutions=dict(names=names, belts=belts,
                           rank_permutation_address=0x695, number_bcd_address=0x84C,
                           number_assignment_evidence=[
                               dict(instruction_address=0x601A, value_source="FightTimeBcd at $7DF"),
                               dict(instruction_address=0xB816, value=0x50, role="shield survival bonus"),
                               dict(instruction_address=0xC6D0, value=0x50, role="bomb survival bonus")],
                           german_metadata_copies_are_not_used_by_reviewed_name_substitution=True),
        aliases=aliases, identical_separate_payloads=duplicates, proper_shared_tails=[],
        evidence=proofs,
        scene_selection=dict(reviewed_selected_ids=selector_ids,
                             accepted_ids_without_selector=[i for i in range(40) if i not in selector_ids],
                             physically_stored_but_rejected_ids=[40, 41],
                             outcome_table_bytes=list(outcome), demo_choice_bytes=list(demo),
                             suppression_write_addresses=list(HIDE_SCENE_WRITES),
                             scope="Direct writes and the decoded result/demo selectors; table presence alone is not reachability"),
        auxiliary_selection=dict(mask=31, normal_help_ids=[0, 1, 2, 3], keyboard_signature_ids=list(range(4, 24)),
                                 conditional_id=24, german_out_of_table_reads=german_overreads,
                                 orphan_text_address=orphan_start,
                                 orphan_scope="No pointer-table entry or full 32-bit address literal found; not a computed-reference proof"),
        notable_cases=dict(
            german_scene_ignored_5f_addresses=[t["runtime_address"] for s in stream_list
                                              if s["grammar"] == "scene" for t in s["tokens"]
                                              if t["kind"] == "ignored" and t["bytes"] == [0x5F]],
            german_scene_ignored_21_addresses=[t["runtime_address"] for s in stream_list
                                              if s["grammar"] == "scene" for t in s["tokens"]
                                              if t["kind"] == "ignored" and t["bytes"] == [0x21]],
            raw_pointer_pattern_false_positives=[
                dict(match_address=0x6017, target=0x8411, explanation="unaligned bytes crossing branch operand and following MOVE opcode"),
                dict(match_address=0x28CA2, target=0x88A0, explanation="inside TitleGraphicsSheet bitmap bytes"),
                dict(match_address=0x4B6FA, target=0x2130, explanation="inside fighter pose packet bitmap bytes")],
            normal_height_command_occurrences=counts["normal_height"],
            zero_blank_count_occurrences=sum(t["kind"] == "blank_count" and t["bytes"] == [0]
                                             for s in stream_list for t in s["tokens"])),
        summary=dict(physical_pointer_slots=sum(t[3] for t in POINTER_TABLES),
                     nonnull_pointer_slots=sum(e["target_address"] != 0 for t in pointers for e in t["entries"]),
                     unique_pointer_selected_streams=len(stream_list)-1,
                     auxiliary_orphan_streams=1, total_physical_streams=len(stream_list),
                     stream_byte_count=sum(s["byte_count"] for s in stream_list),
                     scene_stream_count=sum(s["grammar"] == "scene" for s in stream_list),
                     auxiliary_stream_count=sum(s["grammar"] == "auxiliary" for s in stream_list),
                     maximum_scene_stream_bytes=max(s["byte_count"] for s in stream_list if s["grammar"] == "scene"),
                     maximum_auxiliary_stream_bytes=max(s["byte_count"] for s in stream_list if s["grammar"] == "auxiliary"),
                     formatter_region_count=len(tables), formatter_byte_count=sum(t["byte_count"] for t in tables),
                     opcode_evidence_count=len(proofs), font_glyph_count=48,
                     token_roundtrips=len(stream_list), proper_shared_tail_count=0))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--image", required=True, type=Path)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    metadata = analyze(args.image.read_bytes())
    target = PROJECT / "docs" / "text-scripts.json"
    encoded = json.dumps(metadata, indent=2, ensure_ascii=False)+"\n"
    if args.check:
        if not target.is_file() or target.read_text() != encoded:
            raise SystemExit("FAIL: text-scripts.json differs from the deterministic extraction")
    else:
        target.write_text(encoded)
    summary = metadata["summary"]
    print(f"PASS: {summary['physical_pointer_slots']} stored pointer slots, "
          f"{summary['total_physical_streams']} physical streams, "
          f"{summary['stream_byte_count']} script bytes, "
          f"{summary['opcode_evidence_count']} opcode checks; "
          + ("saved manifest matches" if args.check else "manifest written"))


if __name__ == "__main__":
    main()
