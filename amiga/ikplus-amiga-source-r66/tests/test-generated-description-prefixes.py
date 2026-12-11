#!/usr/bin/env python3
"""Generated data descriptions use topics, preserving their technical content."""

from __future__ import annotations

import importlib.util
from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[1]


def load(filename):
    spec = importlib.util.spec_from_file_location(filename[:-3].replace("-", "_"),
                                                 ROOT / "tools" / filename)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


music = load("format-music-data.py")
water = load("format-water-data.py")
font = load("format-hud-font-data.py")
title = load("format-title-tables.py")
ambient = load("format-scenery-tables.py")


class GeneratedDescriptionTests(unittest.TestCase):
    def row(self, note="duration and command"):
        return {"address": 0x1234, "bytes": "00010203", "width": 2, "note": note}

    def region(self, **changes):
        result = {"start": 0x1234, "end": 0x123C, "width": 2, "per_row": 4,
                  "help_stream": False, "name": "palette words"}
        result.update(changes)
        return result

    def test_music_complete_record(self):
        self.assertEqual(music.row_comment(0x1234, bytes.fromhex("00010203"), self.row()),
                         "01234: music: duration and command")

    def test_music_partial_record(self):
        self.assertEqual(music.row_comment(0x1236, bytes.fromhex("0203"), self.row()),
                         "01236: music: duration and command; record bytes 2..3")

    def test_water_complete_record(self):
        self.assertEqual(water.row_comment(0x1234, bytes.fromhex("00010203"), self.row("row offset")),
                         "01234: water: row offset")

    def test_water_partial_record(self):
        self.assertEqual(water.row_comment(0x1234, bytes.fromhex("0001"), self.row("row offset")),
                         "01234: water: row offset; record bytes 0..1")

    def test_font_complete_record(self):
        self.assertEqual(font.row_comment(0x1234, bytes.fromhex("00010203"), self.row("glyph 7")),
                         "01234: font: glyph 7")

    def test_font_partial_record(self):
        self.assertEqual(font.row_comment(0x1236, bytes.fromhex("0203"), self.row("glyph 7")),
                         "01236: font: glyph 7; record bytes 2..3")

    def test_title_single_entry(self):
        self.assertEqual(title.row_note(0x1236, bytes.fromhex("0001"), self.region()),
                         "01236: title: palette words; entry 1")

    def test_title_multiple_entries(self):
        self.assertEqual(title.row_note(0x1234, bytes.fromhex("00010203"), self.region()),
                         "01234: title: palette words; entries 0..1")

    def test_title_help_word_fields(self):
        self.assertEqual(title.row_note(0x1236, bytes.fromhex("a123"), self.region(help_stream=True)),
                         "01236: title: help word 1; low12=$123; high4=10")

    def test_ambient_single_entry(self):
        self.assertEqual(ambient.row_note(0x1236, bytes.fromhex("0001"), self.region()),
                         "01236: ambient: palette words; entry 1")

    def test_ambient_multiple_entries(self):
        self.assertEqual(ambient.row_note(0x1234, bytes.fromhex("00010203"), self.region()),
                         "01234: ambient: palette words; entries 0..1")

    def test_row_data_validation_retained(self):
        for formatter in (music, water, font):
            with self.subTest(formatter=formatter.__name__):
                self.assertIsNone(formatter.row_comment(0x1234, bytes.fromhex("0001ffff"), self.row()))
                self.assertIsNone(formatter.row_comment(0x1235, bytes.fromhex("0102"), self.row()))
                self.assertIsNone(formatter.row_comment(0x1234, b"", self.row()))

    def test_region_bounds_validation_retained(self):
        for formatter in (title, ambient):
            with self.subTest(formatter=formatter.__name__):
                self.assertIsNone(formatter.row_note(0x123C, b"\0\0", self.region()))
                self.assertIsNone(formatter.row_note(0x1235, b"\0\0", self.region()))
                self.assertIsNone(formatter.row_note(0x1234, b"", self.region()))

    def test_note_content_is_not_globally_stripped(self):
        note = "R16 comparison belongs to the supplied note"
        self.assertEqual(music.row_comment(0x1234, bytes.fromhex("00010203"), self.row(note)),
                         "01234: music: " + note)

    def test_font_private_reader_uses_topic_formatter(self):
        reader = font.strict_reader()
        self.assertEqual(reader.row_comment(0x1234, bytes.fromhex("00010203"), self.row("glyph 7")),
                         "01234: font: glyph 7")
        self.assertEqual(music.row_comment(0x1234, bytes.fromhex("00010203"), self.row("glyph 7")),
                         "01234: music: glyph 7")


if __name__ == "__main__":
    unittest.main()
