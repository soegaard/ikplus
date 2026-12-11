#!/usr/bin/env python3
"""Build an address-based navigation index from the final, annotated listing.

Direct JSR/BSR and JMP destinations are decoded from preserved instruction
bytes, not guessed from label proximity. Computed transfers are checked against
the independently audited dispatch manifest. An index entry is not a claim
about a routine's extent, reachability or calling ABI.
"""

from __future__ import annotations

import csv
import json
import re
from collections import defaultdict
from pathlib import Path


PROJECT = Path(__file__).resolve().parents[1]
INSTRUCTION = re.compile(
    # IRA's PTRS rows also have address:hex comments. They remain data.
    r"^\s+(?!(?:DC|DS)\.[BWL](?:\s|$))"
    r"([A-Za-z][A-Za-z0-9]*(?:\.[A-Za-z])?)\s*([^;]*?)"
    r"\s*;([0-9a-fA-F]{5,6}):\s*([0-9a-fA-F]+)\s*$"
)
ADDRESS = re.compile(r";([0-9a-fA-F]{5,6})(?::|\s|$)")
LABEL = re.compile(r"^([A-Za-z_][A-Za-z0-9_]*):$")
INDIRECT_NOTES = {
    0x2AFE: "`TitleStageHandlers` at `$2B02`, stages 0..31; "
            "[title sequence](title-presentation.md)",
    0x5458: "`TitlePuzzleShiftHandlers` at `$53BA`, four directions; "
            "[title strip moves](title-presentation.md)",
    0x938E: "`FighterPainterDispatchTable` at `$9366`; "
            "[fighter drawing](fighting-engine.md)",
    0xA5CC: "Selected draw `$1BAFE` or restore `$1BCA8` callback; "
            "[high-score border](text-highscores.md)",
    0xC974: "`BombObjectStateHandlers` at `$C90E`, states 0..7; "
            "[bomb states](bomb-bonus.md)",
}


def address(value: int) -> str:
    return f"${value:06X}"


def direct_target(location: int, raw: bytes) -> int | None:
    opcode = int.from_bytes(raw[:2], "big")
    if opcode == 0x4EB9 and len(raw) == 6:
        return int.from_bytes(raw[2:], "big")
    if opcode == 0x4EB8 and len(raw) == 4:
        return int.from_bytes(raw[2:], "big", signed=True) & 0xFFFFFFFF
    if opcode == 0x4EBA and len(raw) == 4:
        return location + 2 + int.from_bytes(raw[2:], "big", signed=True)
    if opcode & 0xFF00 == 0x6100:
        if raw[1] == 0 and len(raw) == 4:
            delta = int.from_bytes(raw[2:], "big", signed=True)
        elif raw[1] != 0 and len(raw) == 2:
            delta = int.from_bytes(raw[1:2], "big", signed=True)
        else:
            raise ValueError(f"Unexpected 68000 BSR encoding at {address(location)}")
        return location + 2 + delta
    return None


def write_tsv(path: Path, headings: list[str], rows: list[list[object]]) -> None:
    with path.open("w", newline="") as out:
        writer = csv.writer(out, delimiter="\t", lineterminator="\n")
        writer.writerow(headings)
        writer.writerows(rows)


def direct_jump_target(location: int, raw: bytes) -> int | None:
    opcode = int.from_bytes(raw[:2], "big")
    if opcode == 0x4EF9 and len(raw) == 6:
        return int.from_bytes(raw[2:], "big")
    if opcode == 0x4EF8 and len(raw) == 4:
        return int.from_bytes(raw[2:], "big", signed=True) & 0xFFFFFFFF
    if opcode == 0x4EFA and len(raw) == 4:
        return location + 2 + int.from_bytes(raw[2:], "big", signed=True)
    return None


def audited_dispatches(docs: Path, instructions: dict, curated: dict,
                       computed: list[dict]) -> list[dict]:
    manifest = json.loads((docs / "dispatch-tables.json").read_text())
    if (manifest.get("schema_version") != 1 or manifest.get("provenance", {}).get("sha256")
            != "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d"):
        raise ValueError("Unexpected dispatch manifest schema/provenance")
    sites = manifest["dispatch_sites"]
    expected = {site["runtime_address"]: site for site in sites}
    if len(expected) != len(sites) or set(expected) != {site["address"] for site in computed}:
        raise ValueError("Decoded computed transfers do not match the dispatch manifest")
    for value, site in expected.items():
        ins = instructions[value]
        if (ins["mnemonic"] != site["instruction"]
                or ins["operands"] != f"({site['register']})"
                or bytes.fromhex(ins["bytes"]) != bytes(site["instruction_bytes"])):
            raise ValueError(f"Dispatch instruction mismatch at {address(value)}")
        targets = site["target_addresses"]
        if len(targets) != len(set(targets)) or len(targets) != len(site["target_labels"]):
            raise ValueError(f"Invalid target set at {address(value)}")
        for target, name in zip(targets, site["target_labels"]):
            if target not in instructions or curated.get(target, (None,))[0] != name:
                raise ValueError(f"Unverified dispatch destination {name} at {address(target)}")
        for binding in site.get("callback_bindings", []):
            ins = instructions.get(binding["load_address"], {})
            if bytes.fromhex(ins.get("bytes", "")) != bytes(binding["load_bytes"]):
                raise ValueError("Callback load instruction differs from its audit")
    return sites


def source_constant_inventory(text: str, docs: Path) -> dict[str, list[dict]]:
    """Keep verified source constants and selected include bits out of addresses.

    The topic analyzers establish each meaning and encoded operand. This
    inventory checks the final definitions and is also used by verify.py to
    compare their actual assembled values. It does not infer constants from
    arbitrary numeric operands or treat an offset as an absolute address.
    """
    domains = (("music-fields", "Music voice records", 25),
               ("particle-fields", "Title particles", 10),
               ("planar-operands", "Shared planar painters", 4))
    expected = {}
    for stem, domain, count in domains:
        manifest = json.loads((docs / f"{stem}.json").read_text())
        constants = manifest["constants"]
        if len(constants) != count:
            raise ValueError(f"Unexpected constant count in {stem}")
        for item in constants:
            name, value = item["name"], item["value"]
            kind = item.get("kind")
            if stem == "music-fields":
                kind = "record_stride" if name == "MusicVoiceSize" else "field_offset"
            if (not re.fullmatch(r"[A-Za-z_]\w*", name) or type(value) is not int
                    or value < 0 or not isinstance(kind, str) or not kind
                    or name in expected):
                raise ValueError(f"Invalid or duplicate constant in {stem}: {name}")
            expected[name] = {"name": name, "value": value, "kind": kind,
                              "domain": domain, "guide": f"{stem}.md",
                              "manifest": f"{stem}.json"}
    definitions = {}
    equate = re.compile(r"^([A-Za-z_]\w*)[ \t]+EQU[ \t]+\$([0-9a-fA-F]+)"
                        r"[ \t]*(?:;[^\r\n]*)?$", re.I)
    for number, line in enumerate(text.splitlines(), 1):
        match = equate.fullmatch(line)
        if match and match[1] in expected:
            name, value = match[1], int(match[2], 16)
            if name in definitions or value != expected[name]["value"]:
                raise ValueError(f"Duplicate or changed source constant {name}")
            definitions[name] = {**expected[name], "line": number}
    if definitions.keys() != expected.keys():
        raise ValueError("Missing source constants: " + ", ".join(sorted(expected.keys() - definitions.keys())))
    source = sorted(definitions.values(), key=lambda item: item["line"])
    effect = json.loads((docs / "effect-operands.json").read_text())
    includes = []
    seen = set()
    for item in effect["include_constants"]:
        name, value = item["name"], item["value"]
        if (name in seen or name in expected or not re.fullmatch(r"[A-Za-z_]\w*", name)
                or type(value) is not int or not isinstance(item["include_file"], str)):
            raise ValueError(f"Invalid include constant: {name}")
        seen.add(name)
        includes.append({"name": name, "value": value, "kind": "hardware_bits",
                         "domain": "Audio control", "guide": "effect-operands.md",
                         "manifest": "effect-operands.json", "include_file": item["include_file"]})
    if len(includes) != 10:
        raise ValueError("Unexpected audio include-constant count")
    return {"source": source, "includes": sorted(includes, key=lambda item: item["name"])}


def write_constant_index(docs: Path, inventory: dict[str, list[dict]]) -> None:
    source, includes = inventory["source"], inventory["includes"]
    out = ["# Assembly constants", "",
           "Generated from the final [assembly listing](../source/ikplus.asm) and "
           "the checked topic manifests by [build-source-index.py](../tools/build-source-index.py). "
           "The [verification tool](../tools/verify.py) compares each listed value with "
           "vasm's assembled symbol table.", "",
           f"The source defines **{len(source)} constants** for record fields, strides, counts "
           "and coordinate scaling. They are separate from runtime-address symbols and "
           "from the direct-call inventory. An offset of zero is a byte position within "
           "a record; it is not an address at which the program runs.", "",
           "Source line numbers identify definitions in this exact listing. For sortable "
           "data use [assembly-constants.tsv](assembly-constants.tsv). The JSON index keeps "
           "all source constants in `assembly_constants` and the field-offset/record-stride "
           "subset in `record_layout_equates`.", ""]
    for domain in dict.fromkeys(item["domain"] for item in source):
        entries = [item for item in source if item["domain"] == domain]
        out.extend([f"## {domain}", "", f"Meaning and operand evidence: [{entries[0]['guide']}]({entries[0]['guide']}).", "",
                    "| Constant | Hex | Decimal | Role | Source line |",
                    "| --- | ---: | ---: | --- | ---: |"])
        for item in entries:
            out.append(f"| `{item['name']}` | `${item['value']:04X}` | {item['value']} | "
                       f"{item['kind'].replace('_', ' ')} | {item['line']} |")
        out.append("")
    out.extend(["## External audio-control bit names", "",
                f"R18 uses these **{len(includes)} existing include definitions** in selected "
                "audio instructions. They are not new local equates, and this table is not "
                "an inventory of every symbol supplied by the Amiga headers. The "
                "[audio-operand guide](effect-operands.md) identifies each command or mask "
                "and its exact instruction. Addition combines the listed disjoint bit masks; "
                "the original command value and operand width are preserved.", "",
                "| Include name | Hex | Declaring include |",
                "| --- | ---: | --- |"])
    for item in includes:
        out.append(f"| `{item['name']}` | `${item['value']:04X}` | `{item['include_file']}` |")
    out.extend(["", "The two audio data-address operands use existing runtime labels and "
                "remain in the address-symbol inventory. Hardware set/clear commands are "
                "not complete register readback values. See the audio guide for the "
                "read/modify/write instruction directed at `INTREQR` and its hardware limits.", ""])
    (docs / "assembly-constants.md").write_text("\n".join(out))
    write_tsv(docs / "assembly-constants.tsv",
              ["name", "hex_value", "decimal_value", "kind", "domain", "definition_file", "source_line"],
              [[item["name"], f"${item['value']:04X}", item["value"], item["kind"], item["domain"],
                "source/ikplus.asm", item["line"]] for item in source] +
              [[item["name"], f"${item['value']:04X}", item["value"], item["kind"], item["domain"],
                item["include_file"], ""] for item in includes])


def main() -> None:
    source = PROJECT / "source" / "ikplus.asm"
    docs = PROJECT / "docs"
    text = source.read_text()
    constant_inventory = source_constant_inventory(text, docs)
    source_constants = constant_inventory["source"]
    layout_equates = [item for item in source_constants
                      if item["kind"] in {"field_offset", "record_stride"}]
    instructions: dict[int, dict[str, object]] = {}
    source_labels: dict[int, list[str]] = defaultdict(list)
    pending: list[str] = []

    for number, line in enumerate(text.splitlines(), 1):
        match = LABEL.fullmatch(line)
        if match:
            pending.append(match[1])
        location = ADDRESS.search(line)
        if location:
            value = int(location[1], 16)
            source_labels[value].extend(pending)
            pending = []
        elif line.strip() and not line.lstrip().startswith(";") and not match:
            # Formatted data rows can lack address comments. Do not attach
            # their labels to a later, unrelated instruction or table.
            pending = []
        match = INSTRUCTION.match(line)
        if not match:
            continue
        mnemonic, operands, location, encoded = match.groups()
        value = int(location, 16)
        if value in instructions:
            raise ValueError(f"Duplicate instruction address {address(value)}")
        instructions[value] = {"mnemonic": mnemonic.upper(),
                               "operands": operands.strip(),
                               "bytes": encoded.lower(), "line": number}

    curated: dict[int, tuple[str, str]] = {}
    banners: set[int] = set()
    configs = [PROJECT / "disassembly" / "ikplus.cnf",
               *sorted((PROJECT / "disassembly" / "annotations").glob("*.cnf"))]
    for path in configs:
        for line in path.read_text().splitlines():
            fields = line.split()
            if not fields:
                continue
            if fields[0] in {"LABEL", "SYMBOL"}:
                name = fields[1]
                value = int(fields[2].lstrip("$"), 16)
                previous = curated.get(value)
                if previous and previous[0] != name:
                    raise ValueError(f"Conflicting semantic names at {address(value)}")
                curated[value] = (name, str(path.relative_to(PROJECT)))
            elif fields[0] == "BANNER":
                banners.add(int(fields[1].lstrip("$"), 16))

    def name_at(value: int) -> str:
        if value in curated:
            return curated[value][0]
        labels = source_labels.get(value, [])
        return next((name for name in labels if name != "SECSTRT_0"),
                    f"unlabelled_{value:06X}")

    calls: list[dict[str, object]] = []
    by_target: dict[int, list[int]] = defaultdict(list)
    indirect: list[dict[str, object]] = []
    for value, instruction in sorted(instructions.items()):
        if str(instruction["mnemonic"]).split(".")[0] not in {"JSR", "BSR"}:
            continue
        target = direct_target(value, bytes.fromhex(str(instruction["bytes"])))
        call = {"address": value, **instruction, "target": target,
                "target_name": name_at(target) if target is not None else None}
        calls.append(call)
        if target is None:
            indirect.append(call)
        else:
            by_target[target].append(value)

    jumps = []
    for value, instruction in sorted(instructions.items()):
        if str(instruction["mnemonic"]).split(".")[0] != "JMP":
            continue
        target = direct_jump_target(value, bytes.fromhex(str(instruction["bytes"])))
        if target is not None and target not in instructions:
            raise ValueError(f"Direct JMP has an undecoded destination at {address(value)}")
        jumps.append({"address": value, **instruction, "target": target,
                      "target_name": name_at(target) if target is not None else None})
    computed_jumps = [jump for jump in jumps if jump["target"] is None]
    dispatches = audited_dispatches(docs, instructions, curated, indirect + computed_jumps)
    dispatch_manifest = json.loads((docs / "dispatch-tables.json").read_text())

    groups: list[tuple[str, list[int]]] = [
        ("Named direct call targets", sorted(a for a in by_target if a in curated)),
        ("Direct call targets retaining provisional names",
         sorted(a for a in by_target if a not in curated)),
    ]
    out = ["# Subroutine and call-site index", "",
           "Generated from the final [assembly listing](../source/ikplus.asm) by "
           "[build-source-index.py](../tools/build-source-index.py). All addresses "
           "are hexadecimal Amiga runtime addresses; file offset = address − `$600`.", "",
           "This index records direct `JSR`/`BSR` targets, including shared or "
           "alternate entries. It does **not** infer routine ends, register "
           "contracts, or caller ownership from the nearest label. Interrupt "
           "vectors and computed transfers require their own analysis; see the "
           "[control-flow index](control-flow-index.md) and the "
           "[exception/return audit](exception-transfers.md). Absence from this table "
           "does not mean an entry is unused. Calls inside residual code also "
           "do not establish an external path into that code.", "",
           f"The listing contains **{len(calls)} call instructions**: "
           f"**{len(calls) - len(indirect)} direct calls** to "
           f"**{len(by_target)} distinct addresses**, plus "
           f"**{len(indirect)} indirect call sites**.", "",
           "For complete sortable data use [call-sites.tsv](call-sites.tsv), "
           "[symbol-index.tsv](symbol-index.tsv), and "
           "[source-index.json](source-index.json). The "
           f"[assembly-constant index](assembly-constants.md) records {len(source_constants)} "
           "source-defined constants separately from runtime addresses; those "
           "field offsets, strides, counts and scale values are not callable targets.", ""]

    for title, targets in groups:
        out.extend([f"## {title}", ""])
        if not targets:
            out.extend(["None in the currently decoded direct-call set.", ""])
            continue
        out.extend([
                    "| Address | Entry label | Calls | Call-site addresses |",
                    "| --- | --- | ---: | --- |"])
        for target in targets:
            sites = by_target[target]
            state = "" if target in instructions else " **opaque/data in listing**"
            out.append(f"| `{address(target)}` | `{name_at(target)}`{state} | "
                       f"{len(sites)} | " + ", ".join(f"`{address(s)}`" for s in sites) + " |")
        out.append("")

    out.extend(["## Indirect calls", "",
                "The encoded instruction does not determine a single destination. "
                "The verified selection tables or callback choices are linked below; "
                "these are kept separate from direct instruction-encoded edges. "
                "The [dispatch audit](dispatch-tables.md) records every stored slot, "
                "duplicate, selector constraint and the two computed JMP sites.", "",
                "| Call site | Instruction | Selection source |",
                "| --- | --- | --- |"])
    for call in indirect:
        out.append(f"| `{address(int(call['address']))}` | "
                   f"`{call['mnemonic']} {call['operands']}` | "
                   f"{INDIRECT_NOTES.get(int(call['address']), 'Not yet documented')} |")
    out.append("")
    (docs / "subroutine-index.md").write_text("\n".join(out))

    control = ["# Computed transfers and direct jumps", "",
               "Generated from the final [assembly listing](../source/ikplus.asm) "
               "and the independently extracted [dispatch manifest](dispatch-tables.json). "
               "See [dispatch-tables.md](dispatch-tables.md) for selector arithmetic "
               "and range limitations.", "",
               f"The decoded image has **{len(dispatches)} computed transfers**: "
               f"**{len(indirect)} JSR** sites and **{len(computed_jumps)} JMP** sites. "
               f"Six stored tables contain **{sum(t['entry_count'] for t in dispatch_manifest['tables'])} "
               "pointer slots**; the high-score border instead loads one of two "
               "callback addresses directly.", "",
               "A stored or assigned target is a static candidate, not proof that "
               "every input selects it in normal play. In particular, title slot 32 "
               "is outside ordinary stage progression, and the music-command gate "
               "does not independently prove table bounds or four-byte alignment. "
               "No caller ownership or function end is inferred from label proximity.", "",
               "## Audited computed sites", "",
               "| Site | Instruction | Selection source | Stored slots | Distinct targets |",
               "| --- | --- | --- | ---: | ---: |"]
    for site in dispatches:
        selection = f"`{site['table_label']}`" if site["table_label"] else "Two immediate callback assignments"
        control.append(f"| `{address(site['runtime_address'])}` | "
                       f"`{site['instruction']} ({site['register']})` | {selection} | "
                       f"{site['stored_table_entry_count']} | {site['unique_target_count']} |")
    control.extend(["", "Every candidate below starts at a decoded instruction and "
                    "has a maintained semantic label whose assembled address is checked "
                    "by [verify.py](../tools/verify.py).", ""])
    for site in dispatches:
        control.extend([f"### {address(site['runtime_address'])}: "
                        f"{site['table_label'] or 'high-score border callback'}", "",
                        "| Target | Label |", "| --- | --- |"])
        for target, name in zip(site["target_addresses"], site["target_labels"]):
            control.append(f"| `{address(target)}` | `{name}` |")
        control.append("")
    direct_jumps = [jump for jump in jumps if jump["target"] is not None]
    control.extend(["## Direct JMP inventory", "",
                    f"There are **{len(direct_jumps)} direct JMP instructions** to "
                    f"**{len({j['target'] for j in direct_jumps})} distinct decoded addresses**. "
                    "These include internal branches and tail entries, so they are not "
                    "counted as independent subroutines. All sites, encodings and target "
                    "addresses are in [jump-sites.tsv](jump-sites.tsv) and "
                    "[source-index.json](source-index.json).", "",
                    "## Other ways execution changes address", "",
                    "The seven-site inventory covers decoded computed JSR/JMP opcodes. "
                    "It does not claim to enumerate interrupt vectors, RTS/RTE stacks, "
                    "conditional branches or self-modifying behavior. R7's separate "
                    "[exception/return audit](exception-transfers.md) and "
                    "[manifest](exception-transfers.json) record vector installation, "
                    "masking, synthesized frames, patched return PCs and specific "
                    "writes to executable storage. The delayed round-result return "
                    "rewrite is also explained in [round-results.md](round-results.md). "
                    "Unproven external entries are retained in "
                    "[residual-code.md](residual-code.md), "
                    "[residual-print.md](residual-print.md) and the R7 drive-line audit. "
                    "[Copper programs](display-copper.md) are decoded separately as "
                    "non-CPU data. R8's [sprite contracts](sprite-contracts.md), "
                    "[ball-bonus contracts](ball-bonus-contracts.md), "
                    "[score contracts](highscore-contracts.md) and "
                    "[random service](random-service.md) explain internal stages "
                    "without counting them as additional call targets. R9 extends this with "
                    "[fighter control](fighter-control-contracts.md), "
                    "[fighter painters](fighter-painter-contracts.md), "
                    "[music runtime](music-runtime-contracts.md) and "
                    "[frame timing](frame-timing.md). R10 adds "
                    "[input sampling](input-sampling.md), "
                    "[fighter contacts](fighter-contact-contracts.md), "
                    "[text painters](text-painter-contracts.md) and "
                    "[artwork preparation](artwork-preparation.md). "
                    "The [loaded counted names](counted-name-records.md) remain "
                    "data; their values are not established game routine addresses. "
                    "R11 adds [AI runtime](ai-runtime-contracts.md), "
                    "[bomb runtime](bomb-runtime-contracts.md), "
                    "[title particles](title-particle-contracts.md) and "
                    "[round outcomes](round-outcome-contracts.md), with exact "
                    "internal stages, signed domains and local return contracts. "
                    "R12 adds [effect runtime](effect-runtime-contracts.md), "
                    "[title puzzles](title-puzzle-contracts.md), "
                    "[water runtime](water-runtime-contracts.md) and "
                    "[scenery events](scenery-event-contracts.md), with exact "
                    "stored scripts, ordered updates and bounded write footprints. "
                    "R13 adds [birds](bird-runtime-contracts.md), "
                    "[spiders, crawlers and fish](creature-runtime-contracts.md), "
                    "[leaves and the visitor](leaf-visitor-contracts.md), and "
                    "[scenery reset](scenery-reset-contracts.md), tracing local "
                    "movement, restoration, two-buffer writes and retained state. "
                    "R14 adds [title miniatures](title-replica-contracts.md), "
                    "[palette/help state](title-palette-contracts.md), "
                    "[panel painters](title-panel-contracts.md), and "
                    "[floor shadows](floor-shadow-contracts.md), checking sampled "
                    "pixels, ordered state reads, boundary rows and complete "
                    "filter chains. R15's [complete automatic-label audit](label-audit.md) "
                    "accounts for all 325 R14 automatic labels, assigning 261 internal "
                    "instruction names and 54 data names, removing three artificial "
                    "address anchors and retaining seven unresolved data fields. "
                    "These are local naming decisions, with no new callable routine count. "
                    "R16 adds a [code-boundary inventory](code-boundaries.md), "
                    "[low-state access audit](unresolved-low-state.md), "
                    "[scenery-state access audit](unresolved-scenery-state.md), and "
                    "[physical music layout](music-layout.md). It establishes no new CPU "
                    "routine and retains all seven unresolved fields. R17 adds "
                    "[named music field offsets](music-fields.md), "
                    "[readable water records](water-layout.md), "
                    "[font records and atlas](font-layout.md), and "
                    "[ordered display-enable/startup contracts](machine-ownership.md). "
                    "R18 names [particle field/count operands](particle-fields.md), "
                    "[planar geometry operands](planar-operands.md), and "
                    "[audio control bits and data addresses](effect-operands.md). "
                    "The [assembly constants](assembly-constants.md) are kept separate "
                    "from runtime addresses and include-defined hardware bits.", ""])
    (docs / "control-flow-index.md").write_text("\n".join(control))

    write_tsv(docs / "call-sites.tsv",
              ["call_address", "mnemonic", "operand", "target_address", "target_label"],
              [[address(int(c["address"])), c["mnemonic"], c["operands"],
                address(int(c["target"])) if c["target"] is not None else "",
                c["target_name"] or ""] for c in calls])
    write_tsv(docs / "jump-sites.tsv",
              ["jump_address", "mnemonic", "operand", "target_address", "target_label"],
              [[address(int(j["address"])), j["mnemonic"], j["operands"],
                address(int(j["target"])) if j["target"] is not None else "",
                j["target_name"] or ""] for j in jumps])
    write_tsv(docs / "symbol-index.tsv",
              ["address", "name", "listing_kind", "direct_calls", "annotation_file"],
              [[address(a), item[0],
                "instruction" if a in instructions else "data/address",
                len(by_target.get(a, [])), item[1]] for a, item in sorted(curated.items())])
    write_constant_index(docs, constant_inventory)
    summary = {
        "semantic_labels": len(curated), "record_layout_equates": len(layout_equates),
        "assembly_constants": len(source_constants),
        "referenced_include_constants": len(constant_inventory["includes"]),
        "banner_sections": len(banners),
        "instruction_lines": len(instructions),
        "instruction_bytes": sum(len(str(i["bytes"])) // 2 for i in instructions.values()),
        "call_instructions": len(calls), "direct_calls": len(calls) - len(indirect),
        "direct_call_targets": len(by_target), "indirect_calls": len(indirect),
        "named_direct_call_targets": sum(a in curated for a in by_target),
        "opaque_direct_call_targets": [address(a) for a in sorted(by_target)
                                       if a not in instructions],
        "direct_jumps": len(direct_jumps),
        "direct_jump_targets": len({j["target"] for j in direct_jumps}),
        "computed_jumps": len(computed_jumps),
        "audited_computed_transfers": len(dispatches),
        "dispatch_table_slots": sum(t["entry_count"] for t in dispatch_manifest["tables"]),
    }
    (docs / "source-index.json").write_text(json.dumps(
        {"origin": 0x600, "summary": summary, "calls": calls, "jumps": jumps,
         "computed_dispatches": dispatches,
         "assembly_constants": source_constants,
         "record_layout_equates": layout_equates,
         "referenced_include_constants": constant_inventory["includes"],
         "symbols": [{"address": a, "name": item[0], "annotation_file": item[1],
                      "instruction": a in instructions}
                     for a, item in sorted(curated.items())]}, indent=2) + "\n")
    print(json.dumps(summary, indent=2))


if __name__ == "__main__":
    main()
