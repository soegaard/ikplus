#!/usr/bin/env python3
"""Text-only tests for readable EQU columns and historical-marker migration."""

from __future__ import annotations

import importlib.util
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import unittest
from unittest import mock


ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from equate_layout import canonicalize_block, format_equate, format_equates, parse_equate


def load(stem):
    spec = importlib.util.spec_from_file_location(stem.replace("-", "_"),
                                                ROOT / "tools" / f"{stem}.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


TOPICS = ("music-fields", "particle-fields", "planar-operands")
ANALYZERS = {topic: load("analyze-" + topic) for topic in TOPICS}
NORMALIZERS = {topic: load("normalize-" + topic) for topic in TOPICS}


def legacy_block(analyzer, newline="\n"):
    block = analyzer.canonical_block(newline)
    block = block.replace(analyzer.BEGIN, analyzer.LEGACY_BEGIN)
    block = block.replace(analyzer.END, analyzer.LEGACY_END)
    result = []
    for line in block.splitlines(keepends=True):
        row = parse_equate(line)
        if row:
            name, directive, expression, comment, ending = row
            result.append(f"{name}\t{directive}\t{expression}\t{comment}{ending}")
        else:
            result.append(line)
    return "".join(result)


def normalize_text_fixture(topic, source):
    """Exercise normalizer plumbing; decoding is tested separately, not mocked as proof."""
    normalizer = NORMALIZERS[topic]
    catalog = json.loads((ROOT / "docs" / f"{topic}.json").read_text())
    with mock.patch.dict(normalizer.AUDIT,
                         {"analyze": lambda image, text: catalog, "TARGETS": ()}):
        return normalizer.normalize_source(source, b"text-only fixture")


class EquateLayoutTests(unittest.TestCase):
    def test_standard_columns(self):
        line = format_equate("MusicVoiceBypassWord", "$0000", "; 2-byte field")
        self.assertEqual(line.index("EQU"), 40)
        self.assertEqual(line.index("$0000"), 48)
        self.assertEqual(line.index(";"), 56)

    def test_different_name_lengths_align(self):
        source = "A\tEQU\t$0000\t; short\nMusicVoiceModulationSubtractStep\tEQU\t$0038\t; long\n"
        for line in format_equates(source).splitlines():
            self.assertEqual(line.index("EQU"), 40)
            self.assertEqual(line.index("$"), 48)
            self.assertEqual(line.index(";"), 56)

    def test_output_columns_do_not_depend_on_tab_setting(self):
        result = format_equates("Name\tEQU\t$1234\t; test\n")
        self.assertNotIn("\t", result)
        for width in (2, 4, 8):
            self.assertEqual(result.expandtabs(width), result)

    def test_expressions_are_not_rewritten(self):
        source = "A EQU HARDBASE+aud0+ac_ptr\nB EQU (2 +  3) * -4\nC EQU Other\t+\t8\n"
        before = [parse_equate(line)[2] for line in source.splitlines()]
        after = [parse_equate(line)[2] for line in format_equates(source).splitlines()]
        self.assertEqual(before, after)

    def test_inline_comment_is_retained_exactly(self):
        comment = "; Existing  note; more text  "
        result = format_equates("Name EQU $10   " + comment + "\n")
        self.assertEqual(parse_equate(result)[3], comment)

    def test_semicolon_in_single_quoted_expression(self):
        result = format_equates("A EQU ';' ; character\n")
        self.assertEqual(parse_equate(result)[2:4], ("';'", "; character"))

    def test_semicolon_in_double_quoted_expression(self):
        result = format_equates('A EQU "x;y" ; text\n')
        self.assertEqual(parse_equate(result)[2:4], ('"x;y"', "; text"))

    def test_doubled_quote_is_not_comment_boundary(self):
        result = format_equates("A EQU 'x'';y' ; text\n")
        self.assertEqual(parse_equate(result)[2:4], ("'x'';y'", "; text"))

    def test_directive_spelling_is_preserved(self):
        self.assertEqual(parse_equate(format_equates("A equ $12\n"))[1], "equ")

    def test_non_equate_lines_are_unchanged(self):
        source = ("; Name EQU value is an example\n\nStart:\n"
                  "\tMOVE.W\t#$20,D0\t;00600: 303c0020\n"
                  "\tDC.B\t'EQU',0\t;00604\n")
        self.assertEqual(format_equates(source), source)

    def test_mixed_listing_preserves_non_equate_lines(self):
        source = "; banner\nA\tEQU\t$12\n\tORG\t$600\n\tRTS\t;00600: 4e75\n"
        before = [line for line in source.splitlines(keepends=True) if not parse_equate(line)]
        after = [line for line in format_equates(source).splitlines(keepends=True)
                 if not parse_equate(line)]
        self.assertEqual(before, after)

    def test_format_is_idempotent(self):
        once = format_equates("A EQU $1234 ; note\nB\tEQU\t(1+2)*3\n")
        self.assertEqual(format_equates(once), once)

    def test_crlf_is_preserved(self):
        source = "A\tEQU\t$12\r\n\tNOP\t;00600: 4e71\r\n"
        result = format_equates(source)
        self.assertEqual(result.count("\r\n"), 2)
        self.assertNotIn("\n", result.replace("\r\n", ""))

    def test_missing_final_newline_is_preserved(self):
        self.assertFalse(format_equates("A EQU $12").endswith("\n"))

    def test_long_names_expand_columns_without_merging_tokens(self):
        long_name = "A" * 40
        result = format_equates(f"{long_name} EQU $12 ; long\nB EQU $13 ; short\n")
        for line in result.splitlines():
            self.assertEqual(line.index("EQU"), 48)
            self.assertEqual(line.index("$"), 56)
            self.assertEqual(line.index(";"), 64)
        self.assertEqual(parse_equate(result.splitlines()[0])[0], long_name)

    def test_long_expressions_expand_comment_column_for_all_rows(self):
        source = "A EQU AReallyLongExpression+123 ; first\nB EQU 1 ; second\n"
        rows = format_equates(source).splitlines()
        self.assertEqual(rows[0].index(";"), rows[1].index(";"))
        self.assertGreater(rows[0].index(";"), 56)
        self.assertEqual(parse_equate(rows[0])[2], "AReallyLongExpression+123")

    def test_missing_expression_is_rejected(self):
        with self.assertRaisesRegex(ValueError, "Missing EQU expression"):
            format_equates("A EQU ; no value\n")

    def test_invalid_generated_identifier_is_rejected(self):
        with self.assertRaises(ValueError):
            format_equate("Not a name", "$12")

    def test_multiline_generated_field_is_rejected(self):
        with self.assertRaises(ValueError):
            format_equate("A", "$12\nNOP")

    def test_generated_comment_requires_semicolon(self):
        with self.assertRaises(ValueError):
            format_equate("A", "$12", "explanation")


class GeneratedBlockTests(unittest.TestCase):
    def test_generated_markers_have_only_topic_names(self):
        for topic, analyzer in ANALYZERS.items():
            with self.subTest(topic=topic):
                block = analyzer.canonical_block("\n")
                self.assertEqual(block.count(analyzer.BEGIN), 1)
                self.assertEqual(block.count(analyzer.END), 1)
                self.assertIsNone(re.search(r"\bR\d+\b", block))

    def test_generated_block_columns_match(self):
        for topic, analyzer in ANALYZERS.items():
            with self.subTest(topic=topic):
                for line in analyzer.canonical_block("\n").splitlines():
                    if parse_equate(line):
                        self.assertNotIn("\t", line)
                        self.assertEqual(line.index("EQU"), 40)
                        self.assertEqual(line.index("$"), 48)
                        self.assertEqual(line.index(";"), 56)

    def test_generated_values_equal_maintained_constants(self):
        for topic, analyzer in ANALYZERS.items():
            with self.subTest(topic=topic):
                source = analyzer.canonical_block("\n") + "\tORG\t$600\n"
                found, bounds, _ = analyzer.equate_block(source)
                self.assertEqual(found, analyzer.CONSTANTS)
                self.assertIsNotNone(bounds)

    def test_legacy_markers_are_accepted_as_input(self):
        for topic, analyzer in ANALYZERS.items():
            with self.subTest(topic=topic):
                found, _, _ = analyzer.equate_block(legacy_block(analyzer) + "\tORG\t$600\n")
                self.assertEqual(found, analyzer.CONSTANTS)

    def test_mixed_marker_versions_are_rejected(self):
        for topic, analyzer in ANALYZERS.items():
            with self.subTest(topic=topic), self.assertRaisesRegex(ValueError, "Mixed"):
                source = analyzer.canonical_block("\n").replace(analyzer.BEGIN, analyzer.LEGACY_BEGIN)
                analyzer.equate_block(source + "\tORG\t$600\n")

    def test_duplicate_current_and_legacy_blocks_are_rejected(self):
        for topic, analyzer in ANALYZERS.items():
            with self.subTest(topic=topic), self.assertRaisesRegex(ValueError, "duplicate"):
                analyzer.equate_block(analyzer.canonical_block("\n") + legacy_block(analyzer) +
                                     "\tORG\t$600\n")

    def test_changed_constant_values_are_rejected(self):
        for topic, analyzer in ANALYZERS.items():
            with self.subTest(topic=topic), self.assertRaises(ValueError):
                source = analyzer.canonical_block("\n")
                source = re.sub(r"\$[0-9A-F]{4}", "$FFFF", source, count=1)
                analyzer.equate_block(source + "\tORG\t$600\n")

    def test_normalizers_replace_legacy_block_once(self):
        for topic, analyzer in ANALYZERS.items():
            with self.subTest(topic=topic):
                source = legacy_block(analyzer) + "\tORG\t$600\n"
                result = normalize_text_fixture(topic, source)
                self.assertEqual(result, analyzer.canonical_block("\n") + "\tORG\t$600\n")
                self.assertNotIn(analyzer.LEGACY_BEGIN, result)
                self.assertEqual(result.count(analyzer.BEGIN), 1)

    def test_normalizer_migration_is_idempotent(self):
        for topic, analyzer in ANALYZERS.items():
            with self.subTest(topic=topic):
                once = normalize_text_fixture(topic, legacy_block(analyzer) + "\tORG\t$600\n")
                self.assertEqual(normalize_text_fixture(topic, once), once)

    def test_normalizers_preserve_custom_comments_and_unrelated_text(self):
        for topic, analyzer in ANALYZERS.items():
            with self.subTest(topic=topic):
                block = legacy_block(analyzer).replace(analyzer.LEGACY_END,
                                                       "; Custom field note\n" + analyzer.LEGACY_END)
                suffix = "\tORG\t$600\nStart:\n\tNOP\t;00600: 4e71\n"
                result = normalize_text_fixture(topic, block + suffix)
                self.assertIn("; Custom field note\n", result)
                self.assertTrue(result.endswith(suffix))

    def test_normalizers_insert_missing_block_once(self):
        for topic, analyzer in ANALYZERS.items():
            with self.subTest(topic=topic):
                result = normalize_text_fixture(topic, "; before\n\tORG\t$600\n")
                self.assertEqual(result.count(analyzer.BEGIN), 1)
                self.assertEqual(result.count(analyzer.END), 1)
                self.assertEqual(normalize_text_fixture(topic, result), result)

    def test_normalizers_preserve_crlf(self):
        for topic, analyzer in ANALYZERS.items():
            with self.subTest(topic=topic):
                source = legacy_block(analyzer, "\r\n") + "\tORG\t$600\r\n"
                result = normalize_text_fixture(topic, source)
                self.assertNotIn("\n", result.replace("\r\n", ""))
                self.assertEqual(result, analyzer.canonical_block("\r\n") + "\tORG\t$600\r\n")

    def test_canonicalize_rejects_incomplete_block(self):
        with self.assertRaises(ValueError):
            canonicalize_block(["; Only one marker\n"], "; BEGIN", "; END")


class FormatterCommandTests(unittest.TestCase):
    def test_check_failure_does_not_write(self):
        with tempfile.TemporaryDirectory(prefix="ikplus-equate-test-") as directory:
            path = Path(directory) / "listing.asm"
            original = b"Name\tEQU\t$12\n"
            path.write_bytes(original)
            result = subprocess.run([sys.executable, str(ROOT / "tools/format-equates.py"),
                                     str(path), "--check"], capture_output=True, text=True)
            self.assertEqual(result.returncode, 1)
            self.assertEqual(path.read_bytes(), original)

    def test_write_then_check_succeeds(self):
        with tempfile.TemporaryDirectory(prefix="ikplus-equate-test-") as directory:
            path = Path(directory) / "listing.asm"
            path.write_bytes(b"Name\tEQU\t$12\r\n")
            command = [sys.executable, str(ROOT / "tools/format-equates.py"), str(path)]
            first = subprocess.run(command, capture_output=True, text=True)
            self.assertEqual(first.returncode, 0, first.stderr)
            saved = path.read_bytes()
            second = subprocess.run([*command, "--check"], capture_output=True, text=True)
            self.assertEqual(second.returncode, 0, second.stderr)
            self.assertEqual(path.read_bytes(), saved)
            self.assertTrue(saved.endswith(b"\r\n"))


if __name__ == "__main__":
    unittest.main()
