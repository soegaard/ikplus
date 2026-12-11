#!/usr/bin/env python3
"""Source-edition boundary tests using private text fixtures, never gameplay."""

from __future__ import annotations

import contextlib
import copy
import hashlib
import importlib.util
import io
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest import mock


ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import source_edition as edition


def load(name, filename):
    spec = importlib.util.spec_from_file_location(name, ROOT / "tools" / filename)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


checker = load("source_checker", "check-source.py")
regenerate = load("source_regenerator", "regenerate.py")


class TextFixture(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="ikplus-source-test-")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        for name in ("source", "docs", "disassembly/annotations"):
            (self.root / name).mkdir(parents=True, exist_ok=True)
        self.plan = {
            "schema": "ikplus-r63-editorial-comment-plan-v1",
            "address_ranges": [[0x1000, 0x1004]],
            "anchors": [{"address": 0x1000, "banner": ["Purpose"], "comments": ["Reason"]},
                        {"address": 0x1002, "banner": [], "comments": []}],
        }
        self.config = ("LABEL Start $001000\nBANNER $001000 Purpose\n"
                       "COMMENT $001000 Reason\n")
        self.listing = (f"; {edition.SEPARATOR}\n; Purpose\n; {edition.SEPARATOR}\n"
                        "Start:\n; Reason\n\tRTS\t;01000: 4e75\n\tNOP\t;01002: 4e71\n")
        self.put("disassembly/ikplus.cnf", self.config)
        self.put("disassembly/ikplus-automatic.cnf", "MACHINE 68000\nCODE $1000 - $1004\nEND\n")
        self.put("source/ikplus.asm", self.listing)
        self.put("disassembly/ikplus-annotated", self.listing)
        self.put("docs/editorial-baseline.json", json.dumps(edition.BASELINE_VALUES))

    def put(self, name, text):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)
        return path

    def quiet_error(self, call, *args):
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as error:
            call(*args)
        self.assertEqual(error.exception.code, 2)


class IdentityTests(TextFixture):
    def test_comments_do_not_change_identity(self):
        self.assertEqual(edition.noncomment_identity(self.listing),
                         edition.noncomment_identity("; Added explanation\n" + self.listing))

    def test_blank_lines_do_not_change_identity(self):
        self.assertEqual(edition.noncomment_identity(self.listing),
                         edition.noncomment_identity("\n" + self.listing + "\n"))

    def test_instruction_change_changes_identity(self):
        self.assertNotEqual(edition.noncomment_identity(self.listing),
                            edition.noncomment_identity(self.listing.replace("RTS", "NOP")))

    def test_inline_address_is_preserved(self):
        self.assertNotEqual(edition.noncomment_identity(self.listing),
                            edition.noncomment_identity(self.listing.replace("01000:", "01004:")))

    def test_noncomment_spacing_is_preserved(self):
        self.assertNotEqual(edition.noncomment_identity(self.listing),
                            edition.noncomment_identity(self.listing.replace("\tRTS", "  RTS")))

    def test_current_baseline_accepted(self):
        self.assertEqual(edition.read_baseline(self.root), edition.BASELINE_VALUES)

    def test_additional_baseline_provenance_allowed(self):
        baseline = {**edition.BASELINE_VALUES, "provenance": {"history": "retained"}}
        self.put("docs/editorial-baseline.json", json.dumps(baseline))
        self.assertEqual(edition.read_baseline(self.root), baseline)

    def test_changed_baseline_rejected(self):
        baseline = {**edition.BASELINE_VALUES, "assembled_bytes": 1}
        self.put("docs/editorial-baseline.json", json.dumps(baseline))
        with self.assertRaisesRegex(ValueError, "assembled_bytes"):
            edition.read_baseline(self.root)

    def test_missing_baseline_field_rejected(self):
        baseline = dict(edition.BASELINE_VALUES)
        del baseline["source_noncomment_sha256"]
        self.put("docs/editorial-baseline.json", json.dumps(baseline))
        with self.assertRaises(ValueError):
            edition.read_baseline(self.root)

    def test_repeated_same_label_address_accepted(self):
        self.put("disassembly/annotations/extra.cnf", "LABEL Start $001000\n")
        self.assertEqual(edition.configured_labels(self.root), {"Start": 0x1000})

    def test_conflicting_label_address_rejected(self):
        self.put("disassembly/annotations/extra.cnf", "LABEL Start $001002\n")
        with self.assertRaisesRegex(ValueError, "Conflicting"):
            edition.configured_labels(self.root)

    def test_config_comments_do_not_change_identity(self):
        before = edition.config_identity(self.root)
        self.put("disassembly/ikplus.cnf", self.config + "COMMENT $001002 Explanation\n; Note\n")
        self.assertEqual(edition.config_identity(self.root), before)

    def test_config_label_change_changes_identity(self):
        before = edition.config_identity(self.root)
        self.put("disassembly/ikplus.cnf", self.config.replace("LABEL Start", "LABEL Other"))
        self.assertNotEqual(edition.config_identity(self.root), before)

    def test_config_boundary_change_changes_identity(self):
        before = edition.config_identity(self.root)
        self.put("disassembly/ikplus-automatic.cnf", "MACHINE 68000\nCODE $1000 - $1006\nEND\n")
        self.assertNotEqual(edition.config_identity(self.root), before)

    def test_config_end_marker_is_not_a_semantic_change(self):
        before = edition.config_identity(self.root)
        self.put("disassembly/ikplus.cnf", self.config + "END\n")
        self.assertEqual(edition.config_identity(self.root), before)


class CommentTests(TextFixture):
    def check(self):
        return edition.check_comment_plan(self.root, self.plan)

    def test_exact_two_listing_sync(self):
        self.assertEqual(self.check()["anchors"], 2)

    def test_changed_source_comment_rejected(self):
        self.put("source/ikplus.asm", self.listing.replace("Reason", "Other"))
        with self.assertRaisesRegex(ValueError, "comment mismatch"):
            self.check()

    def test_changed_upstream_comment_rejected(self):
        self.put("disassembly/ikplus-annotated", self.listing.replace("Purpose", "Other"))
        with self.assertRaises(ValueError):
            self.check()

    def test_old_extra_comment_rejected(self):
        self.put("source/ikplus.asm", self.listing.replace("; Reason", "; Old note\n; Reason"))
        with self.assertRaises(ValueError):
            self.check()

    def test_changed_authority_rejected(self):
        self.put("disassembly/ikplus.cnf", self.config.replace("Reason", "Other"))
        with self.assertRaisesRegex(ValueError, "annotation/plan"):
            self.check()

    def test_omitted_edited_anchor_rejected(self):
        self.plan["anchors"] = self.plan["anchors"][1:]
        with self.assertRaises(ValueError):
            self.check()

    def test_duplicate_plan_anchor_rejected(self):
        self.plan["anchors"].append(copy.deepcopy(self.plan["anchors"][0]))
        with self.assertRaisesRegex(ValueError, "Duplicate"):
            self.check()

    def test_out_of_scope_anchor_rejected(self):
        self.plan["anchors"][0]["address"] = 0x2000
        with self.assertRaises(ValueError):
            self.check()

    def test_empty_scope_rejected(self):
        self.plan["address_ranges"] = []
        with self.assertRaises(ValueError):
            self.check()

    def test_chronology_in_current_contract_rejected(self):
        self.plan["anchors"][0]["comments"] = ["R35 live observation"]
        with self.assertRaisesRegex(ValueError, "chronology"):
            self.check()

    def test_newer_round_chronology_also_rejected(self):
        self.plan["anchors"][0]["comments"] = ["R37 live observation"]
        with self.assertRaisesRegex(ValueError, "chronology"):
            self.check()

    def test_banner_after_label_rejected(self):
        altered = self.listing.replace("Start:\n", "")
        self.put("source/ikplus.asm", "Start:\n" + altered)
        with self.assertRaisesRegex(ValueError, "placement"):
            self.check()

    def test_comment_before_label_rejected(self):
        self.put("source/ikplus.asm", self.listing.replace("Start:\n; Reason", "; Reason\nStart:"))
        with self.assertRaisesRegex(ValueError, "placement"):
            self.check()

    def test_missing_original_address_rejected(self):
        self.put("source/ikplus.asm", self.listing.replace("01000:", "01004:"))
        with self.assertRaises(ValueError):
            self.check()

    def test_duplicate_address_rejected(self):
        with self.assertRaisesRegex(ValueError, "Duplicate"):
            edition.listing_comment_groups(self.listing + "\tRTS\t;01000: 4e75\n")

    def test_empty_removed_comment_group_is_checked(self):
        self.put("source/ikplus.asm", self.listing.replace("\tNOP", "; Forgotten old note\n\tNOP"))
        with self.assertRaises(ValueError):
            self.check()


class RunnerTests(TextFixture):
    def test_default_requires_assembly_inputs(self):
        self.quiet_error(checker.validated_args, [])

    def test_static_only_is_explicit(self):
        self.assertTrue(checker.validated_args(["--static-only"]).static_only)

    def test_static_and_assembler_cannot_mix(self):
        self.quiet_error(checker.validated_args, ["--static-only", "--assembler", "anything"])

    def test_missing_assembler_rejected(self):
        self.quiet_error(checker.validated_args,
                         ["--assembler", str(self.root / "absent"), "--include-dir", str(self.root)])

    def test_missing_include_rejected(self):
        assembler = self.put("assembler", "private unit fixture")
        self.quiet_error(checker.validated_args,
                         ["--assembler", str(assembler), "--include-dir", str(self.root)])

    def test_existing_report_never_overwritten(self):
        report = self.put("result.json", "retained")
        self.quiet_error(checker.validated_args,
                         ["--static-only", "--report", str(report)])
        self.assertEqual(report.read_text(), "retained")

    def test_failed_subprocess_is_not_passed(self):
        result = subprocess.CompletedProcess([], 1, "Ran 1 test in 0.1s\nFAILED\n")
        with mock.patch.object(checker.subprocess, "run", return_value=result), \
             contextlib.redirect_stdout(io.StringIO()), self.assertRaises(ValueError):
            checker.run_suite("fixture.py", 1)

    def test_empty_test_run_is_not_passed(self):
        result = subprocess.CompletedProcess([], 0, "Ran 0 tests in 0.1s\nOK\n")
        with mock.patch.object(checker.subprocess, "run", return_value=result), \
             contextlib.redirect_stdout(io.StringIO()), self.assertRaises(ValueError):
            checker.run_suite("fixture.py", None)

    def test_changed_test_population_rejected(self):
        result = subprocess.CompletedProcess([], 0, "Ran 2 tests in 0.1s\nOK\n")
        with mock.patch.object(checker.subprocess, "run", return_value=result), \
             contextlib.redirect_stdout(io.StringIO()), self.assertRaises(ValueError):
            checker.run_suite("fixture.py", 1)

    def test_successful_test_count_recorded(self):
        result = subprocess.CompletedProcess([], 0, "Ran 2 tests in 0.1s\nOK\n")
        with mock.patch.object(checker.subprocess, "run", return_value=result), \
             contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(checker.run_suite("fixture.py", 2)["tests"], 2)


class EvidenceBoundaryTests(TextFixture):
    def test_missing_manifest_is_clear_error(self):
        with self.assertRaisesRegex(ValueError, "not available in this source package"):
            edition.preflight_evidence(self.root)

    def test_changed_manifest_rejected(self):
        self.put(next(iter(edition.EVIDENCE_MANIFESTS)), "{}")
        with self.assertRaisesRegex(ValueError, "inventory changed"):
            edition.evidence_requirements(self.root)

    def test_missing_corpus_file_fails_preflight(self):
        with mock.patch.object(edition, "evidence_requirements", return_value=["runtime/absent"]):
            with self.assertRaisesRegex(ValueError, "No regeneration was started"):
                edition.preflight_evidence(self.root)

    def test_availability_is_not_content_verification(self):
        self.put("runtime/fixture", "private unit fixture")
        with mock.patch.object(edition, "evidence_requirements", return_value=["runtime/fixture"]):
            result = edition.preflight_evidence(self.root)
        self.assertEqual(result["status"], "AVAILABLE")
        self.assertFalse(result["content_verified"])

    def arguments(self):
        original = self.put("original", "private unit fixture")
        ira = self.put("ira", "not executed")
        assembler = self.put("assembler", "not executed")
        self.put("includes/hardware/custom.i", "not assembled")
        return ["--original", str(original), "--ira", str(ira),
                "--assembler", str(assembler), "--include-dir", str(self.root / "includes")]

    def test_source_regeneration_does_not_call_evidence_preflight(self):
        args = self.arguments()
        digest = hashlib.sha256(b"private unit fixture").hexdigest()
        with mock.patch.object(regenerate, "PROJECT", self.root), \
             mock.patch.object(regenerate, "EXPECTED", digest), \
             mock.patch.object(regenerate, "preflight_evidence") as preflight, \
             mock.patch.object(regenerate, "run") as run, \
             contextlib.redirect_stdout(io.StringIO()):
            regenerate.main(args)
        preflight.assert_not_called()
        commands = [call.args[0] for call in run.call_args_list]
        self.assertTrue(any("check-source.py" in command[1] for command in commands))
        self.assertFalse(any("/runtime/" in " ".join(command) for command in commands))
        self.assertFalse(any("analyze-native-runtime.py" in " ".join(command) for command in commands))

    def test_evidence_preflight_happens_before_any_write(self):
        args = self.arguments() + ["--with-evidence"]
        with mock.patch.object(regenerate, "PROJECT", self.root), \
             mock.patch.object(regenerate, "preflight_evidence",
                               side_effect=ValueError("missing complete corpus")), \
             mock.patch.object(regenerate, "run") as run:
            self.quiet_error(regenerate.main, args)
        run.assert_not_called()
        self.assertFalse((self.root / "build").exists())

    def test_requested_legacy_label_audit_is_read_only(self):
        args = self.arguments() + ["--with-evidence"]
        digest = hashlib.sha256(b"private unit fixture").hexdigest()
        with mock.patch.object(regenerate, "PROJECT", self.root), \
             mock.patch.object(regenerate, "EXPECTED", digest), \
             mock.patch.object(regenerate, "preflight_evidence") as preflight, \
             mock.patch.object(regenerate, "run") as run, \
             contextlib.redirect_stdout(io.StringIO()):
            regenerate.main(args)
        preflight.assert_called_once_with(self.root)
        commands = [call.args[0] for call in run.call_args_list]
        label_audit = next(command for command in commands if "analyze-label-audit.py" in command[1])
        self.assertIn("--check", label_audit)
        self.assertTrue(any("analyze-native-runtime.py" in " ".join(command) for command in commands))


if __name__ == "__main__":
    unittest.main()
