#!/usr/bin/env python3
"""Release contracts for the R66 native-build and final-validation pass."""

from __future__ import annotations

import hashlib
import importlib.util
import json
from pathlib import Path
import runpy
import unittest

ROOT = Path(__file__).resolve().parents[1]
TOOLCHAIN = json.loads((ROOT / "docs/native-toolchain.json").read_text())
NATIVE = json.loads((ROOT / "docs/native-build-verification.json").read_text())
BASELINE = json.loads((ROOT / "docs/editorial-baseline.json").read_text())
SOURCE_PATH = ROOT / "source/ikplus.asm"
SOURCE = SOURCE_PATH.read_text()
PACKAGER = (ROOT / "tools/package-source-edition.py").read_text()
CHECKER = (ROOT / "tools/check-source.py").read_text()

_spec = importlib.util.spec_from_file_location("verify_source", ROOT / "tools/verify.py")
if _spec is None or _spec.loader is None:
    raise ImportError("Cannot load native verifier")
VERIFY = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(VERIFY)
VALIDATOR = runpy.run_path(str(ROOT / "tools/validate-final-release.py"))
RESULT = VALIDATOR["validate"](ROOT)


def file_identity(path: Path) -> dict[str, int | str]:
    raw = path.read_bytes()
    return {"bytes": len(raw), "sha256": hashlib.sha256(raw).hexdigest()}


class Tests(unittest.TestCase):
    def test_01_toolchain_schema(self):
        self.assertEqual(TOOLCHAIN["schema"], "ikplus-r66-native-toolchain-v1")

    def test_02_toolchain_status(self):
        self.assertEqual(TOOLCHAIN["status"], "PINNED")

    def test_03_assembler_product(self):
        self.assertEqual(TOOLCHAIN["assembler"]["product"], "vasmm68k_mot")

    def test_04_assembler_repository(self):
        self.assertEqual(TOOLCHAIN["assembler"]["distribution"]["repository"],
                         "prb28/vscode-amiga-assembly")

    def test_05_workflow_run(self):
        self.assertEqual(TOOLCHAIN["assembler"]["distribution"]["workflow_run_id"],
                         40086347206)

    def test_06_workflow_head(self):
        self.assertEqual(TOOLCHAIN["assembler"]["distribution"]["workflow_head_sha"],
                         "a5e3983b90fd1c1f25474ce75c6db340b49101aa")

    def test_07_artifact_id(self):
        self.assertEqual(TOOLCHAIN["assembler"]["distribution"]["artifact_id"],
                         12556944355)

    def test_08_artifact_digest(self):
        self.assertEqual(TOOLCHAIN["assembler"]["distribution"]["artifact_digest"],
                         "sha256:89e56c4dd3ee968e12df8dede428ff54e77e3ea66a67ca9c47ccd12bef8faca7")

    def test_09_vsix_name(self):
        self.assertEqual(TOOLCHAIN["assembler"]["distribution"]["vsix"]["name"],
                         "amiga-assembly-1.9.0.vsix")

    def test_10_assembler_binary_size(self):
        self.assertEqual(TOOLCHAIN["assembler"]["binary"]["bytes"], 1324016)

    def test_11_assembler_binary_hash(self):
        self.assertEqual(TOOLCHAIN["assembler"]["binary"]["sha256"],
                         "9fcdbc2b57aee88d521241ea4de2a50e0f2cf73b8c9a5749dd553ed784ed4118")

    def test_12_assembler_banner(self):
        self.assertTrue(TOOLCHAIN["assembler"]["banner"][0].startswith("vasm 1.8k "))

    def test_13_include_repository(self):
        self.assertEqual(TOOLCHAIN["includes"]["repository"],
                         "meithecatte/amiga-includes")

    def test_14_include_commit(self):
        self.assertEqual(TOOLCHAIN["includes"]["commit"],
                         "899280c5bf164b439f0c025fb9fd5886bc83ccb5")

    def test_15_include_file_count(self):
        self.assertEqual(len(TOOLCHAIN["includes"]["files"]), 4)

    def test_16_custom_blob(self):
        self.assertEqual(TOOLCHAIN["includes"]["files"]["hardware/custom.i"]["git_blob_sha1"],
                         "d77ffe4b23fac5e7bd9316237f8169b77bfaa39a")

    def test_17_cia_blob(self):
        self.assertEqual(TOOLCHAIN["includes"]["files"]["hardware/cia.i"]["git_blob_sha1"],
                         "61f44a6fff879ae6fabbec409d2b4ce49a06da92")

    def test_18_intbits_blob(self):
        self.assertEqual(TOOLCHAIN["includes"]["files"]["hardware/intbits.i"]["git_blob_sha1"],
                         "5f1de7c9447c1181dd8ca23c0e4fee674d0e577c")

    def test_19_dmabits_blob(self):
        self.assertEqual(TOOLCHAIN["includes"]["files"]["hardware/dmabits.i"]["git_blob_sha1"],
                         "6e26c7f1907381c23085b7ae16bc499e8f8b0fc1")

    def test_20_external_tools_not_redistributed(self):
        self.assertFalse(TOOLCHAIN["redistribution"]["assembler_binary_in_source_archive"])
        self.assertFalse(TOOLCHAIN["redistribution"]["include_checkout_in_source_archive"])

    def test_21_native_schema(self):
        self.assertEqual(NATIVE["schema"], "ikplus-r66-native-build-v1")

    def test_22_native_status(self):
        self.assertEqual(NATIVE["status"], "PASS")

    def test_23_native_source_identity(self):
        self.assertEqual(NATIVE["source"], file_identity(SOURCE_PATH))

    def test_24_native_assembler_size(self):
        self.assertEqual(NATIVE["assembler"]["bytes"], 1324016)

    def test_25_native_assembler_hash(self):
        self.assertEqual(NATIVE["assembler"]["sha256"],
                         TOOLCHAIN["assembler"]["binary"]["sha256"])

    def test_26_native_include_identities(self):
        for name, metadata in TOOLCHAIN["includes"]["files"].items():
            self.assertEqual(NATIVE["include_files"][name], {
                "bytes": metadata["bytes"], "sha256": metadata["sha256"]})

    def test_27_assembly_invocation(self):
        self.assertEqual(NATIVE["assembly_invocation"]["status"], "PASS")

    def test_28_listing_fallback_recorded(self):
        self.assertTrue(NATIVE["assembly_invocation"]["fallback_used"])

    def test_29_listing_option(self):
        self.assertEqual(NATIVE["assembly_invocation"]["listing_option"],
                         "default-symbol-table")

    def test_30_assembled_size(self):
        self.assertEqual(NATIVE["output"]["bytes"], 362496)

    def test_31_assembled_hash(self):
        self.assertEqual(NATIVE["output"]["sha256"],
                         "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d")

    def test_32_maintained_labels(self):
        self.assertEqual(NATIVE["listing"]["maintained_labels"], 2685)

    def test_33_source_constants(self):
        self.assertEqual(NATIVE["listing"]["source_constants"], 39)

    def test_34_include_constants(self):
        self.assertEqual(NATIVE["listing"]["selected_include_constants"], 10)

    def test_35_listing_style(self):
        self.assertEqual(NATIVE["listing"]["listing_style"], "legacy-expr")

    def test_36_listing_symbol_population(self):
        self.assertGreater(NATIVE["listing"]["listing_symbols"], 2685)

    def test_37_exact_reference_match(self):
        self.assertIs(NATIVE["exact_reference_identity_match"], True)

    def test_38_no_direct_original_comparison(self):
        self.assertIs(NATIVE["direct_original_comparison"], False)

    def test_39_parse_current_listing(self):
        symbols, style = VERIFY.parse_listing_symbols("Alpha A:00000600\nBeta E:0000002A\n")
        self.assertEqual(symbols, {"Alpha": 0x600, "Beta": 0x2A})
        self.assertEqual(style, "current-a-e")

    def test_40_parse_legacy_listing(self):
        symbols, style = VERIFY.parse_listing_symbols(
            "Alpha EXPR(1536=0x600) ABS \nBeta EXPR(42=0x2a) EQU \n")
        self.assertEqual(symbols, {"Alpha": 0x600, "Beta": 42})
        self.assertEqual(style, "legacy-expr")

    def test_41_parse_signed_legacy_address(self):
        symbols, _ = VERIFY.parse_listing_symbols(
            "Address EXPR(-438=0xfffffe4a) ABS \n")
        self.assertEqual(symbols["Address"], 0xFFFFFE4A)

    def test_42_final_validator(self):
        self.assertEqual(RESULT["status"], "PASS")
        self.assertEqual(RESULT["external_tool_files_bundled"], 0)
        self.assertEqual(RESULT["audio_files_bundled"], 0)
        self.assertEqual(RESULT["ball_shield_audio_evidence"]["members"], 27)

    def test_43_source_revision(self):
        self.assertIn("Source/reference edition R66", SOURCE[:800])

    def test_44_baseline_schema(self):
        self.assertEqual(BASELINE["schema"], "ikplus-r66-editorial-baseline-v1")

    def test_45_baseline_revision_and_scope(self):
        self.assertEqual(BASELINE["revision"], "R66")
        self.assertEqual(BASELINE["editorial_scope"],
                         "Ball/shield human-audio interpretation")

    def test_46_r65_release_preserved(self):
        release = ROOT / "docs/research-history/r65-release"
        self.assertEqual(len(list(release.glob("*"))), 6)

    def test_47_r65_front_matter_and_navigation_preserved(self):
        history = ROOT / "docs/research-history"
        self.assertTrue((history / "source-front-matter-r65.txt").is_file())
        self.assertTrue((history / "navigation-reference-r65.json").is_file())

    def test_48_release_boundary_and_registration(self):
        self.assertIn('ARCHIVE_ROOT = "ikplus-amiga-source-r66"', PACKAGER)
        self.assertIn('("test-final-release-validation.py", 48)', CHECKER)
        self.assertIn('("test-human-audio-editorial.py", 42)', CHECKER)


if __name__ == "__main__":
    unittest.main()
