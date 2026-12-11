#!/usr/bin/env python3
"""Validate the consolidated static-table and stored-asset catalog."""
from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CATALOG = ROOT / "docs/static-table-catalog.json"


def require(condition: bool, message: str) -> None:
    if not condition:
        raise ValueError(message)


def load(name: str):
    return json.loads((ROOT / "docs" / name).read_text())


def validate() -> dict:
    catalog = json.loads(CATALOG.read_text())
    require(catalog.get("schema") == "ikplus-static-table-catalog-v1", "catalog schema")
    entries = catalog["entries"]
    require(catalog["summary"] == {"annotation_anchors": 31, "categories": 7, "entries": 31},
            "catalog summary")
    require(len(entries) == len({e["id"] for e in entries}) == 31, "entry IDs")
    require(len(entries) == len({e["address"] for e in entries}), "entry addresses")
    require(all(e["byte_count"] == e["end_exclusive"] - e["address"] > 0 for e in entries),
            "entry extents")

    symbols = {}
    for line in (ROOT / "docs/symbol-index.tsv").read_text().splitlines():
        fields = line.split("\t")
        if len(fields) >= 2 and fields[0].startswith("$"):
            symbols[fields[1]] = int(fields[0][1:], 16)
    for entry in entries:
        require(symbols.get(entry["label"]) == entry["address"],
                f"symbol address: {entry['label']}")

    animation = load("fighter-animation-tables.json")
    require(animation["move_count"] == 41 and len(animation["move_offsets"]) == 42,
            "move boundaries")
    require(animation["used_frame_entry_count"] == 243 and
            animation["allocated_stream_entry_count"] == 244, "animation streams")
    require(len(animation["pose_edge_spans"]) == 80 and
            animation["computer_recovery_thresholds"] == [125, 100, 75, 50, 25, 0],
            "pose spans and thresholds")

    poses = load("fighter-pose-catalog.json")
    require((poses["slot_count"], poses["nonzero_pointer_count"], poses["drawn_pose_count"]) ==
            (96, 88, 85), "pose slots")
    require(poses["empty_list_pose_ids"] == [85, 86, 87] and
            poses["zero_pointer_pose_ids"] == list(range(88, 96)), "empty/null pose slots")

    contact = load("fighter-contact-tables.json")
    by_label = {t["label"]: t for t in contact["tables"]}
    require(by_label["AttackPoseIds"]["byte_count"] == 11 and
            by_label["AttackPoseIds"]["bytes"][-1] == 0xFF, "attack pose terminator")
    require(by_label["HitReactionMoveDescriptors"]["byte_count"] == 40, "reaction table")
    require(by_label["TargetPoseContactShapes"]["byte_count"] == 73, "shape map")
    require(by_label["TargetShapeContactXOffsets"]["byte_count"] == 217 and
            by_label["TargetShapeContactXOffsets"]["bytes"][-1] == 0, "shape anchors")

    fonts = load("font-layout.json")
    require(fonts["summary"]["color_mask_records"] == 16 and
            fonts["summary"]["hud_glyphs"] == 64 and
            fonts["summary"]["scene_glyphs"] == 48, "font counts")

    text = load("text-scripts.json")
    pointers = {p["label"]: p for p in text["pointer_tables"]}
    expected_pointer_counts = {"AuxiliaryMessagePointers": 41, "SceneMessagePointers": 42,
                               "GermanSceneMessagePointers": 42,
                               "GermanAuxiliaryMessagePointers": 24}
    for label, count in expected_pointer_counts.items():
        require(pointers[label]["stored_entry_count"] == count, f"message pointers: {label}")
    require(len(text["streams"]) == 105 and all(s["bytes"][-1] == 0x9B for s in text["streams"]),
            "message stream terminators")

    effects = load("effect-samples.json")
    tables = {t["label"]: t for t in effects["tables"]}
    for label in ("SoundTriggerPoseIds", "MovementSoundIds", "MovementSoundDelays",
                  "MovementDelayedSoundIds", "ContactSoundIds", "ContactSoundDelays",
                  "ContactDelayedSoundIds", "ReactionSoundIds"):
        require(tables[label]["byte_count"] == 17, f"pose-sound table: {label}")
    require(tables["EffectSampleStartOffsets"]["byte_count"] == 128 and
            tables["EffectSampleEndOffsets"]["byte_count"] == 128, "effect offsets")
    require(len(effects["summary"]["accepted_ids"]) == 18 and
            effects["summary"]["stored_sample_bytes"] == 81454 and
            effects["summary"]["programmed_bytes_total"] == 81444, "effect sample bank")

    music = load("music-layout.json")
    require(music["summary"]["voice_records"] == 4 and music["summary"]["bootstrap_bytes"] == 10,
            "music state")
    require(music["summary"]["event_records"] == 1054 and
            music["summary"]["referenced_event_records"] == 1030 and
            music["summary"]["unlisted_event_records"] == 24, "music events")
    require(music["summary"]["descriptor_records"] == 18 and
            music["summary"]["envelope_streams"] == 26, "music record counts")

    return {"schema": "ikplus-static-table-catalog-check-v1", "status": "PASS",
            "entries": len(entries), "categories": len(catalog["categories"]),
            "labels_checked": len(entries)}


if __name__ == "__main__":
    print(json.dumps(validate(), indent=2))
