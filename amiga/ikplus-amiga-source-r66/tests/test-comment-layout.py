#!/usr/bin/env python3
"""Text-only checks for precise comment placement and preservation."""

import sys
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from comment_layout import comment_groups, rewrite_comments


class CommentLayoutTests(unittest.TestCase):
    def test_plain_instruction(self):
        group = comment_groups("; Note\nStart:\n\tRTS\t;01000: 4e75\n")[0x1000]
        self.assertEqual(group["comments"], ["Note"])
        self.assertEqual(group["label_offsets"], [1])

    def test_standalone_string_address(self):
        text = '; Data note\n\t;00b32\n\t;DC.B $4e,$71\n\tDC.B "Nq"\n; Code\n\tRTS ;00b34: 4e75\n'
        groups = comment_groups(text)
        self.assertEqual(groups[0xb32]["comments"], ["Data note"])
        self.assertEqual(groups[0xb34]["comments"], ["Code"])

    def test_standalone_and_matching_inline_are_one_row(self):
        groups = comment_groups("; Data\nTable:\n\t;01000\n\tDC.W $1234 ;01000: values\n")
        self.assertEqual(list(groups), [0x1000])
        self.assertEqual(groups[0x1000]["comments"], ["Data"])

    def test_conflicting_address_markers_rejected(self):
        with self.assertRaisesRegex(ValueError, "disagree"):
            comment_groups("\t;01000\n\tDC.W $1234 ;01002: values\n")

    def test_dangling_address_rejected(self):
        with self.assertRaisesRegex(ValueError, "Trailing"):
            comment_groups("\t;01000\n")

    def test_two_markers_without_data_rejected(self):
        with self.assertRaisesRegex(ValueError, "intervening"):
            comment_groups("\t;01000\n\t;01002\n\tDC.W 0\n")

    def test_duplicate_instruction_address_rejected(self):
        with self.assertRaisesRegex(ValueError, "Duplicate"):
            comment_groups("\tNOP ;01000: 4e71\n\tNOP ;01000: 4e71\n")

    def test_quoted_semicolon_not_address(self):
        text = '\t;01000\n\tDC.B ";12345"\n'
        self.assertEqual(list(comment_groups(text)), [0x1000])

    def test_real_comment_after_quoted_semicolon(self):
        text = '\tDC.B ";12345" ;01000: string\n'
        self.assertEqual(list(comment_groups(text)), [0x1000])

    def test_alias_labels_share_group(self):
        group = comment_groups("; Banner\nA:\nB:\n; Detail\n\tRTS ;01000: 4e75\n")[0x1000]
        self.assertEqual(group["label_offsets"], [1, 1])

    def test_blank_lines_are_not_comments(self):
        group = comment_groups("; A\n\nStart:\n\n\tRTS ;01000: 4e75\n")[0x1000]
        self.assertEqual(group["comments"], ["A"])

    def test_rewrite_keeps_other_rows_exact(self):
        text = "; Old\nStart:\n\tRTS ;01000: 4e75\n; Keep me\nNext:\n\tNOP ;01002: 4e71\n"
        result = rewrite_comments(text, {0x1000: {"banner": [], "comments": ["Current"]}})
        self.assertEqual(result, "Start:\n; Current\n\tRTS ;01000: 4e75\n; Keep me\nNext:\n\tNOP ;01002: 4e71\n")

    def test_banner_before_labels_comment_after(self):
        result = rewrite_comments("; Old\nA:\nB:\n\tRTS ;01000: 4e75\n",
                                  {0x1000: {"banner": ["Purpose"], "comments": ["Detail"]}})
        group = comment_groups(result)[0x1000]
        self.assertEqual(group["comments"], ["-"*78, "Purpose", "-"*78, "Detail"])
        self.assertEqual(group["label_offsets"], [3, 3])

    def test_unlabelled_comment_precedes_instruction(self):
        result = rewrite_comments("\tRTS ;01000: 4e75\n",
                                  {0x1000: {"banner": [], "comments": ["Detail"]}})
        self.assertEqual(result, "; Detail\n\tRTS ;01000: 4e75\n")

    def test_rewrite_preserves_address_and_raw_dc_spelling(self):
        text = '; Old\n\t;00b32\n\t;DC.B $4e,$71\n\tDC.B "Nq"\n'
        result = rewrite_comments(text, {0xb32: {"banner": [], "comments": ["Current"]}})
        self.assertEqual(result, '; Current\n\t;00b32\n\t;DC.B $4e,$71\n\tDC.B "Nq"\n')

    def test_label_then_standalone_address(self):
        result = rewrite_comments('Table:\n; Old\n\t;01000\n\tDC.B "A"\n',
                                  {0x1000: {"banner": [], "comments": ["New"]}})
        self.assertEqual(result, 'Table:\n; New\n\t;01000\n\tDC.B "A"\n')

    def test_empty_replacement_removes_only_prose(self):
        text = "; Old\nA:\n\tRTS ;01000: 4e75\n"
        self.assertEqual(rewrite_comments(text, {0x1000: {"banner": [], "comments": []}}),
                         "A:\n\tRTS ;01000: 4e75\n")

    def test_rewrite_is_idempotent(self):
        plan = {0x1000: {"banner": ["Title"], "comments": ["Note"]}}
        once = rewrite_comments("A:\n\tRTS ;01000: 4e75\n", plan)
        self.assertEqual(rewrite_comments(once, plan), once)

    def test_multiple_anchors_are_independent(self):
        text = "; Old A\n\tNOP ;01000: 4e71\n; Old B\n\tRTS ;01002: 4e75\n"
        result = rewrite_comments(text, {0x1000: {"banner": [], "comments": ["A"]},
                                         0x1002: {"banner": [], "comments": ["B"]}})
        self.assertEqual(result, "; A\n\tNOP ;01000: 4e71\n; B\n\tRTS ;01002: 4e75\n")

    def test_missing_address_rejected(self):
        with self.assertRaisesRegex(ValueError, "Missing"):
            rewrite_comments("\tRTS ;01000: 4e75\n", {0x2000: {"banner": [], "comments": []}})

    def test_multiline_comment_rejected(self):
        with self.assertRaisesRegex(ValueError, "Invalid"):
            rewrite_comments("\tRTS ;01000: 4e75\n", {0x1000: {"banner": [], "comments": ["A\nB"]}})

    def test_crlf_preserved(self):
        result = rewrite_comments("; Old\r\n\tRTS ;01000: 4e75\r\n",
                                  {0x1000: {"banner": [], "comments": ["New"]}})
        self.assertEqual(result, "; New\r\n\tRTS ;01000: 4e75\r\n")

    def test_mixed_newlines_rejected(self):
        with self.assertRaisesRegex(ValueError, "Mixed"):
            rewrite_comments("; Old\r\n\tRTS ;01000: 4e75\n", {})

    def test_missing_final_newline_preserved(self):
        result = rewrite_comments("; Old\n\tRTS ;01000: 4e75",
                                  {0x1000: {"banner": [], "comments": ["New"]}})
        self.assertFalse(result.endswith("\n"))


if __name__ == "__main__":
    unittest.main()
