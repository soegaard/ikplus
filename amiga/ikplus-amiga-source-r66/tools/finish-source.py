#!/usr/bin/env python3
"""Add a readable front matter and symbolic hardware includes to IRA output.

The disassembler's opcode choices and address comments are retained.  In
particular, this script never restructures instruction sizes or byte data.
"""

from __future__ import annotations

import argparse
import re
from pathlib import Path
from equate_layout import format_equates


INTRODUCTION = format_equates("""; ============================================================================
; IK+ (International Karate Plus), Commodore Amiga — annotated 68000 source
; Source/reference edition R66
; ============================================================================
;
; WHAT THIS FILE IS
;   A byte-exact reconstruction of the unpacked Amiga retail program, not
;   recovered author source. Names and explanations are reconstructed. Code
;   and data remain in original address order, including unresolved fields.
;   Runtime addresses use file offset = address - $600. The image is 362,496
;   bytes and loads at $00000600.
;
; WHAT THE PLAYER SEES
;   Three fighters exchange attacks beside a shore and setting sun. Separate
;   services animate water, creatures and other background events. Bonus
;   rounds replace fighting with ball deflection or bomb kicking. The title,
;   results, score display and sound have their own state and timing.
;
; HOW TO READ THE PROGRAM
;   Start at DispatchGameMode, then follow StepFightRound for normal combat.
;   Human input or AI selects a move; animation selects a visible pose. The
;   fight loop draws and publishes before resolving contact, so reactions
;   appear on a later pass. Video refreshes, fight passes and animation
;   entries are different events; do not call them all frames.
;
;   docs/reference-guide.md is the main entry point for this source edition.
;   docs/reading-routes.md gives task-oriented paths through code and notes.
;   docs/subsystem-map.md links major services to source landmarks.
;   docs/static-tables-and-assets.md catalogs table counts and markers.
;   docs/glossary.md distinguishes terms that must not be merged.
;   docs/current-status.md separates established behavior from open questions.
;
; DATA CONVENTIONS
;   Words and longwords are big-endian. Most fighter fields are parallel
;   three-byte arrays indexed by fighter slot 0..2, not large records. Move
;   ID, animation cursor, pose ID and contact-shape ID are distinct. Fighter X
;   uses coarse units of two pixels. Bonus objects use split 8.8 positions and
;   velocities; title particles use six fraction bits. Round points,
;   packed-BCD numerical scores and score graphics are separate. Graphics are
;   planar; palette and Copper state determine displayed colors.
;
; COMMENT STYLE
;   Maintained full-line prose is limited to 76 characters before the comment
;   prefix. Banner headings are uppercase phrases without terminal
;   punctuation.
;   Prose uses VBlank, framebuffer, drawing buffer, bitplane, longword and
;   color consistently. Routine comments emphasize inputs, state changes,
;   outputs and non-obvious limits. Repeated subsystem explanations belong in
;   the reader documents instead of every local helper.
;
; STATUS AND EVIDENCE
;   Local comments describe current understanding; unresolved names say so.
;   Historical experiments and unsuccessful trials remain in the R35 evidence
;   baseline. This source edition does not bundle their machine snapshots.
;   docs/evidence-baseline.json identifies that unchanged archive. Original
;   disk-check execution remains deferred; its retail call is intact.
;
; BUILD AND EDIT
;   See README.md for assembly and source-only checks. Regeneration also needs
;   an independently supplied unpacked image and IRA; it is not emulation.
;   Maintain full-line comments in disassembly/annotations and this front
;   matter in tools/finish-source.py. Do not edit only the generated listing.
;   Use tab stops every 8 columns. Preserve operand widths, address comments,
;   label values and original byte order when improving presentation.
;
; AMIGA HARDWARE NAMES
;   Register names use meithecatte/amiga-includes. Lower-case header symbols
;   are register offsets; upper-case aliases here are absolute addresses.
;   Assemble with the Include directory on vasm's include path.
; ============================================================================

	INCLUDE	"hardware/custom.i"
	INCLUDE	"hardware/cia.i"
	INCLUDE	"hardware/intbits.i"
	INCLUDE	"hardware/dmabits.i"

CIAA_BASE	EQU	$BFE001
CIAB_BASE	EQU	$BFD000

""")

HARDWARE_EQUATES = {
    "CIAA_PRA": "CIAA_BASE+ciapra",
    "CIAA_SDR": "CIAA_BASE+ciasdr",
    "CIAA_CRA": "CIAA_BASE+ciacra",
    "CIAB_PRB": "CIAB_BASE+ciaprb",
    "VPOSR": "HARDBASE+vposr",
    "JOY0DAT": "HARDBASE+joy0dat",
    "JOY1DAT": "HARDBASE+joy1dat",
    "INTREQR": "HARDBASE+intreqr",
    "COP1LCH": "HARDBASE+cop1lc",
    "COPJMP1": "HARDBASE+copjmp1",
    "DIWSTRT": "HARDBASE+diwstrt",
    "DIWSTOP": "HARDBASE+diwstop",
    "DDFSTRT": "HARDBASE+ddfstrt",
    "DDFSTOP": "HARDBASE+ddfstop",
    "DMACON": "HARDBASE+dmacon",
    "INTENA": "HARDBASE+intena",
    "INTREQ": "HARDBASE+intreq",
    "AUD3PER": "HARDBASE+aud3+ac_per",
    "AUD3VOL": "HARDBASE+aud3+ac_vol",
    "BPL1PTH": "HARDBASE+bplpt",
    "BPL2PTH": "HARDBASE+bplpt+4",
    "BPL3PTH": "HARDBASE+bplpt+8",
    "BPL4PTH": "HARDBASE+bplpt+12",
    "BPLCON0": "HARDBASE+bplcon0",
    "BPLCON1": "HARDBASE+bplcon1",
    "BPLCON2": "HARDBASE+bplcon2",
    "BPL1MOD": "HARDBASE+bpl1mod",
    "BPL2MOD": "HARDBASE+bpl1mod+2",
    "COLOR00": "HARDBASE+color",
}

# These registers become visible when R3's IRQ/music code is decoded.
# Keep compatibility with an IRA build which does not emit an unused alias.
ADDITIONAL_HARDWARE_EQUATES = {"INTENAR": "HARDBASE+intenar"}
for channel in range(4):
    for suffix, offset in {"LCH": "ac_ptr", "LCL": "ac_ptr+2",
                           "LEN": "ac_len", "PER": "ac_per",
                           "VOL": "ac_vol", "DAT": "ac_dat"}.items():
        name = f"AUD{channel}{suffix}"
        if name not in HARDWARE_EQUATES:
            ADDITIONAL_HARDWARE_EQUATES[name] = f"HARDBASE+aud{channel}+{offset}"


def normalize_stencil_alias(body: str) -> str:
    """Preserve the true data address embedded in the final restore opcode.

    IRA attaches a label inside an instruction to its start and compensates
    operands with +4. The binary still matches, but the public label then has
    the wrong value. This one audited alias must denote $1A324 exactly.
    IRA may place maintained instruction comments between label and opcode;
    retain them while requiring the same immediately following CLR.L bytes.
    """
    definition = re.compile(
        r"^SceneryScreenStencil:\n"
        r"(?=(?:[ \t]*;[^\n]*\n)*[ \t]+CLR\.L\s+[^;\n]+;1a320: 42b900019bcc$)",
        re.MULTILINE)
    body, count = definition.subn(
        "; The stencil base is inside the following CLR.L/RTS byte sequence.\n"
        "SceneryScreenStencil\tEQU\t$1A324\n", body)
    if count != 1:
        raise ValueError(f"Expected the one overlapping stencil alias, got {count}")

    expected_sites = {0x195B0, 0x1BBAC, 0x1BE68}
    sites = set()
    for line in body.splitlines():
        if line.lstrip().startswith(";") or "SceneryScreenStencil" not in line:
            continue
        if re.match(r"^SceneryScreenStencil\s+EQU\s+\$1A324$", line):
            continue
        reference = re.fullmatch(
            r"\s+LEA\s+SceneryScreenStencil\+4,A4\s*;"
            r"([0-9a-f]+): 49f90001a324", line)
        if reference is None:
            raise ValueError(f"Unexpected stencil reference: {line}")
        sites.add(int(reference[1], 16))
    if sites != expected_sites:
        raise ValueError(f"Unexpected stencil reference sites: {sorted(sites)}")
    return body.replace("SceneryScreenStencil+4,A4", "SceneryScreenStencil,A4")


def symbolize_copper_selections(body: str) -> str:
    """Replace six verified list-address immediates with maintained symbols."""
    expected = {0xF30:(0xBF0,"SceneCopperList"),
                0xFEA:(0xE74,"PlainDisplayCopperList"),
                0x1060:(0xE74,"PlainDisplayCopperList"),
                0x10AE:(0xE74,"PlainDisplayCopperList"),
                0x10D2:(0xBF0,"SceneCopperList"),
                0x2CBE:(0x2D3C,"TitleWipeCopperList")}
    found = set()
    lines = []
    for line in body.splitlines(keepends=True):
        match = re.fullmatch(r"(\s+MOVE\.L\s+)#([^,]+),COP1LCH(\s*;([0-9a-f]+): ([0-9a-f]+)\n?)",line)
        if match:
            site = int(match[4],16)
            if site not in expected:
                raise ValueError("Unexpected Copper list selection")
            target,name = expected[site]
            if match[5] != f"23fc{target:08x}00dff080":
                raise ValueError("Copper selector opcode differs")
            operand = match[2]
            if operand != name and (not re.fullmatch(r"\$[0-9a-fA-F]+",operand)
                                    or int(operand[1:],16) != target):
                raise ValueError("Copper selector operand differs")
            found.add(site)
            line = match[1]+"#"+name+",COP1LCH"+match[3]
        lines.append(line)
    if found != set(expected):
        raise ValueError("Missing expected Copper list selection")
    return "".join(lines)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", type=Path, help="IRA's configured listing")
    parser.add_argument("output", type=Path, help="final assembly source")
    args = parser.parse_args()
    body = args.input.read_text()
    body = body.replace("DFFSTOP", "DDFSTOP")  # Correct IRA's custom-chip spelling.

    for name, expression in HARDWARE_EQUATES.items():
        equ_pattern = rf"^{name}\s+EQU\s+\$[0-9a-fA-F]+\s*$"
        body, count = re.subn(equ_pattern, f"{name}\tEQU\t{expression}", body,
                              count=1, flags=re.MULTILINE)
        if count != 1:
            raise ValueError(f"Expected exactly one original {name} EQU, got {count}")

    for name, expression in ADDITIONAL_HARDWARE_EQUATES.items():
        body = re.sub(rf"^{name}\s+EQU\s+\$[0-9a-fA-F]+\s*$",
                      f"{name}\tEQU\t{expression}", body, flags=re.MULTILINE)

    original = "\tMOVE.W\t#$0020,INTREQ\t\t;00f92: 33fc002000dff09c"
    replacement = "\tMOVE.W\t#INTF_VERTB,INTREQ\t;00f92: 33fc002000dff09c"
    if body.count(original) != 1:
        raise ValueError("Expected VBlank acknowledge at $0F92 exactly once")
    body = body.replace(original, replacement)
    body = normalize_stencil_alias(body)
    body = symbolize_copper_selections(body)

    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(format_equates(INTRODUCTION + body))
    print(f"Wrote {args.output} ({len(body.splitlines())} listing lines)")


if __name__ == "__main__":
    main()
