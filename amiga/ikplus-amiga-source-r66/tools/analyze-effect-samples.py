#!/usr/bin/env python3
"""Extract exact effect extents, audio-register values and audited ID provenance.

This is a bounded static analysis of the known unpacked image. It does not
emulate interrupts, listen to samples, or infer an audible name from a trigger.
Manual control-flow associations are accompanied by original opcode evidence;
sample/table boundaries and the register arithmetic are independently computed.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
from pathlib import Path


PROJECT = Path(__file__).resolve().parents[1]
ORIGIN = 0x600
IMAGE_SIZE = 362496
IMAGE_SHA256 = "009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d"
TABLES_SHA256 = "c49df2d52d501cc7eec547c1f2b2a53f9ad7a474a5bd98d9683ae08519e92a61"
BANK = 0x343CA
BANK_END = 0x481F8
TABLES = (
    ("SoundTriggerPoseIds", 0x145C, 17, "MovementSoundIds", "poses"),
    ("MovementSoundIds", 0x146D, 17, "MovementSoundDelays", "immediate_ids"),
    ("MovementSoundDelays", 0x147E, 17, "MovementDelayedSoundIds", "delays"),
    ("MovementDelayedSoundIds", 0x148F, 17, "ContactSoundIds", "delayed_ids"),
    ("ContactSoundIds", 0x14A0, 17, "ContactSoundDelays", "immediate_ids"),
    ("ContactSoundDelays", 0x14B1, 17, "ContactDelayedSoundIds", "delays"),
    ("ContactDelayedSoundIds", 0x14C2, 17, "ReactionSoundIds", "delayed_ids"),
    ("ReactionSoundIds", 0x14D3, 17, "PoseSoundTablePadding", "immediate_ids"),
    ("EffectSampleStartOffsets", 0x342CA, 128, "EffectSampleEndOffsets", "starts"),
    ("EffectSampleEndOffsets", 0x3434A, 128, "EffectSampleData", "ends"),
)

# address, exact instruction bytes, purpose of this evidence. These are decoded
# instruction starts, not searches for plausible data bytes or new CODE ranges.
EVIDENCE = (
    (0xB04, "323c000f", "RestartGame selects ID $0F after StartFightGame"),
    (0xFC2, "4eb9000015e6", "VBlank promotes pending requests before delayed service"),
    (0x100A, "600001f2", "Suppressed display path skips eligible delayed service"),
    (0x10A2, "4e73", "Restart redirects execution before delayed service"),
    (0x10C4, "60000138", "Title VBlank path skips delayed service"),
    (0x10E2, "6600011a", "Frozen foreground skips delayed service"),
    (0x1152, "5338086e", "Decrement shared delayed count"),
    (0x1156, "6600000e", "Only a new zero count reaches the request"),
    (0x115C, "1238086f", "Load retained delayed ID; it is not cleared here"),
    (0x1404, "11fc0002086b", "Start fighter sound traversal at slot 2"),
    (0x1426, "11802000", "Remember the current pose before eligibility tests"),
    (0x142C, "67000018", "An unchanged pose skips the selector"),
    (0x1446, "5338086b", "Traverse fighter slots 2, 1, 0"),
    (0x150E, "4a301000", "Contact flag takes priority"),
    (0x152E, "11c3086e", "Positive contact delay overwrites the shared count"),
    (0x1536, "11f02000086f", "Contact table overwrites the shared delayed ID"),
    (0x1546, "10301000", "Nonzero hit class selects the reaction branch"),
    (0x1560, "0240004d", "Movement branch tests flags AND $4D"),
    (0x1564, "67000032", "Any nonzero selected flag bit admits the movement branch"),
    (0x1580, "11c3086e", "Positive movement delay overwrites the shared count"),
    (0x1588, "11f02000086f", "Movement table overwrites the shared delayed ID"),
    (0x158E, "4a00", "Immediate ID is checked after possible delay assignment"),
    (0x1590, "6b000006", "Negative immediate ID preserves any earlier selection"),
    (0x159A, "0241001f", "Request ID is first masked to five bits"),
    (0x159E, "0c010012", "Only masked IDs 0..17 are accepted"),
    (0x15A6, "4a380611", "SoundEffectsEnabled gates requests"),
    (0x15AE, "4a380616", "InVBlankService selects one of two request latches"),
    (0x15E6, "31f815da15dc", "Foreground pending latch has promotion priority"),
    (0x1630, "0241001f", "Programmer repeats the five-bit ID mask"),
    (0x1634, "0c010012", "Programmer repeats the 18-ID limit"),
    (0x1648, "e549", "Scale accepted ID by four for longword offsets"),
    (0x164A, "4df9000342ca", "Start-offset table address"),
    (0x1654, "2803", "Retain the unaligned relative start for length subtraction"),
    (0x1656, "0683000343ca", "Add sample bank base"),
    (0x165C, "0243fffe", "Clear low address bit using a word operation"),
    (0x1660, "23c300dff0d0", "Write absolute start to AUD3LCH/AUD3LCL"),
    (0x1666, "4df90003434a", "End-offset table address"),
    (0x1670, "9684", "Subtract original relative start from relative end"),
    (0x1672, "e24b", "Shift only the low word of the difference"),
    (0x1674, "028300007ffe", "Keep an even word count, clearing all high bits"),
    (0x167A, "33c300dff0d4", "Write word count to AUD3LEN"),
    (0x1680, "343c0166", "Mode 7 retains period 358"),
    (0x1698, "343c01a4", "Mode 5 period begins at 420"),
    (0x169E, "1038069c", "Mode 5 reads BonusSpawnCount"),
    (0x16A2, "d040", "Double spawn count"),
    (0x16A4, "9440", "Subtract doubled spawn count from period"),
    (0x16AA, "02400007", "Add low three master-tick bits"),
    (0x16BA, "0240003f", "Other modes use six low bits of one random result"),
    (0x16C6, "0240000f", "Other modes use four low bits of another random result"),
    (0x16CC, "0640013a", "Other-mode period base is 314"),
    (0x16D8, "33fc004000dff0d8", "Audio-3 effect volume is 64"),
    (0x5E9E, "0c380006086f", "Post-round suppression tests retained ID $06 alone"),
    (0xBA66, "323c000d", "Bonus pose $2E selects delayed ID $0D"),
    (0xBA6A, "0c30002e2000", "First bonus reaction pose comparison"),
    (0xBA74, "323c000e", "Bonus pose $2A selects delayed ID $0E"),
    (0xBA78, "0c30002a2000", "Second bonus reaction pose comparison"),
    (0xBA82, "11c1086f", "Bonus helper overwrites delayed ID"),
    (0xBA86, "11fc0003086e", "Bonus helper reloads delay 3 on every qualifying call"),
    (0xBAEE, "4a301000", "Shield overlap byte gates the ball deflection path"),
    (0xBAFA, "323c000f", "Ordinary shield contact selects ID $0F"),
    (0xBB02, "0c3100072000", "Sprite kind 7 selects the alternate shield effect"),
    (0xBB0C, "323c000b", "Alternate shield contact selects ID $0B"),
    (0xBB54, "4a301000", "Body overlap byte gates the ball player-contact path"),
    (0xBB5C, "4a3806a5", "Existing player-hit state distinguishes first/additional contact"),
    (0xBB7C, "323c0003", "Additional ball body contact selects ID $03"),
    (0xBBA0, "323c0011", "First ball body contact selects ID $11"),
    (0xBD38, "b043", "Shared object physics compares Y to its floor"),
    (0xBD54, "4eb90000beb2", "Reflect vertical velocity on floor contact"),
    (0xBD62, "803010f6", "Require a nonzero integer/fraction velocity pair"),
    (0xBD72, "4a3806a2", "Deflection cooldown must be zero for the floor request"),
    (0xBD7A, "4a3806a3", "Impact cooldown must also be zero"),
    (0xBD82, "11fc000a06a3", "Floor request sets impact cooldown to 10"),
    (0xBD88, "323c0003", "Shared floor bounce selects ID $03"),
    (0xCD80, "6600000a", "Only old central-explosion cursor zero requests the effect"),
    (0xCD84, "323c0010", "First accepted explosion draw selects ID $10"),
    (0xCEB0, "4a83", "Fragment helper returned nonzero body-mask overlap"),
    (0xCEB6, "4a3806a5", "Fragment contact requires player not already hit"),
    (0xCEBE, "323c0011", "Fragment contact selects ID $11"),
    (0xCEC2, "11c1086f", "Fragment contact also stores delayed ID $11"),
    (0xCEC6, "11fc0003086e", "Fragment contact sets delay 3"),
)

REQUEST_SITES = (
    (0xB08, "RestartGame", [15], "foreground",
     "After StartFightGame returns in the restart path."),
    (0x1160, "GameVBlankInterrupt", None, "interrupt",
     "Shared delayed countdown has just reached zero; request retained DelayedSoundId."),
    (0x1454, "DispatchFighterPoseSounds", None, "foreground callers",
     "Last nonnegative immediate selection from changed fighter poses, slots 2,1,0."),
    (0xBB10, "DispatchBonusBall", [15, 11], "interrupt",
     "Active object slot below 4, flag bit 1 clear, shield overlap; kind 7 selects $0B, otherwise $0F."),
    (0xBB80, "DispatchBonusBall", [3], "interrupt",
     "Body overlap with BonusPlayerHit already nonzero; shield path was not taken."),
    (0xBBA4, "DispatchBonusBall", [17], "interrupt",
     "Body overlap while BonusPlayerHit was zero; this branch sets it to one."),
    (0xBD8C, "AdvanceBallFixedPoint", [3], "interrupt callers",
     "Reflected floor contact with nonzero vertical velocity and both shared cooldowns zero; balls, bombs and fragments call this helper."),
    (0xCD88, "DrawBombExplosion", [16], "foreground",
     "Old central-explosion cursor zero and adjusted X in [16,152); request precedes cursor increment."),
    (0xCECC, "RestoreBombFragmentAndCheckPlayer", [17], "interrupt",
     "Saved fragment drawing exists, body-mask overlap is nonzero, and BonusPlayerHit is zero; same ID also delayed by 3 eligible services."),
)

POSE_DISPATCH_CALLERS = (
    (0x1E8C, "StepFightRound", "After CheckAllFighterContacts."),
    (0x5C74, "RunPauseMode", "PausePoseSoundsEnabled must be nonzero."),
    (0x5ECE, "AnimatePostRoundRecovery", "RoundRecoverySoundSuppressed must be zero."),
    (0xC87E, "ServiceBombBonusFrame", "After the bomb frame is published and central explosions are drawn."),
)

PHYSICS_CALLERS = (
    (0xBC2E, "DispatchBonusBall"),
    (0xCB46, "StepBombInitialFuseWait"),
    (0xCC4C, "StepBombEarlyFuse"),
    (0xCC8A, "StepBombMiddleFuseWait"),
    (0xCCD8, "StepBombLateFuse"),
    (0xCDF2, "StepBombFragment"),
)


def sample_label(sample_id: int) -> str:
    return "EffectSampleData" if sample_id == 0 else f"EffectSample{sample_id:02X}"


def analyze(raw: bytes) -> dict:
    if len(raw) != IMAGE_SIZE or hashlib.sha256(raw).hexdigest() != IMAGE_SHA256:
        raise ValueError("Input is not the known unpacked retail image")

    def at(address: int, count: int) -> bytes:
        offset = address - ORIGIN
        if offset < 0 or count < 0 or offset + count > len(raw):
            raise ValueError(f"Reference read outside image at ${address:X}")
        return raw[offset:offset + count]

    def instruction(address: int, expected: str) -> bytes:
        data = bytes.fromhex(expected)
        if at(address, len(data)) != data:
            raise ValueError(f"Opcode evidence differs at ${address:X}")
        return data

    evidence = [dict(runtime_address=a, hex=instruction(a, h).hex(), meaning=m)
                for a, h, m in EVIDENCE]
    tables = []
    table_data = {}
    for label, address, count, following, style in TABLES:
        data = at(address, count)
        table_data[label] = data
        tables.append(dict(label=label, runtime_address=address,
                           file_offset=address-ORIGIN, byte_count=count,
                           following_label=following, display_style=style,
                           bytes=list(data), sha256=hashlib.sha256(data).hexdigest()))
    if hashlib.sha256(b"".join(table_data.values())).hexdigest() != TABLES_SHA256:
        raise ValueError("Table aggregate does not match independently checked bytes")

    pose_rows = []
    associations = {i: [] for i in range(18)}
    for i, pose in enumerate(table_data["SoundTriggerPoseIds"]):
        row = dict(index=i, pose_id=pose)
        for branch, prefix in (("movement", "Movement"), ("contact", "Contact")):
            immediate = table_data[prefix + "SoundIds"][i]
            delay = table_data[prefix + "SoundDelays"][i]
            delayed = table_data[prefix + "DelayedSoundIds"][i]
            row[branch] = dict(immediate_id_byte=immediate, delay_byte=delay,
                               delayed_id_byte=delayed, schedules_delay=0 < delay < 128)
            if immediate < 128:
                if immediate >= 18:
                    raise ValueError("Unexpected nonnegative pose ID outside accepted sample range")
                associations[immediate].append(dict(kind=branch + "_immediate",
                                                    pose_id=pose, row_index=i,
                                                    request_site=0x1454))
            if 0 < delay < 128:
                if delayed >= 18:
                    raise ValueError("Unexpected delayed pose ID outside accepted sample range")
                associations[delayed].append(dict(kind=branch + "_delayed",
                                                  pose_id=pose, row_index=i,
                                                  delay_eligible_services=delay,
                                                  request_site=0x1160))
        reaction = table_data["ReactionSoundIds"][i]
        row["reaction_id_byte"] = reaction
        if reaction < 128:
            if reaction >= 18:
                raise ValueError("Unexpected reaction ID outside accepted sample range")
            associations[reaction].append(dict(kind="reaction_immediate", pose_id=pose,
                                               row_index=i, request_site=0x1454))
        pose_rows.append(row)

    requests = []
    for address, routine, ids, context, condition in REQUEST_SITES:
        opcode = "4eb8159a" if address >= 0xBB10 else "4eb90000159a"
        code = instruction(address, opcode)
        requests.append(dict(runtime_address=address, routine=routine,
                             possible_fixed_ids=ids, context=context,
                             condition=condition, instruction_hex=code.hex()))
        for sample_id in ids or []:
            associations[sample_id].append(dict(kind="direct_request",
                                                request_site=address, condition=condition))

    # All occurrences of the two literal JSR encodings agree with the decoded
    # call-site catalog. This byte scan is corroboration, not a code classifier.
    literal_calls = set()
    for opcode in (bytes.fromhex("4eb8159a"), bytes.fromhex("4eb90000159a")):
        offset = 0
        while (offset := raw.find(opcode, offset)) >= 0:
            literal_calls.add(offset + ORIGIN)
            offset += 1
    if literal_calls != {site[0] for site in REQUEST_SITES}:
        raise ValueError("Literal request-call encodings differ from the audited catalog")

    for pose, sample_id in ((0x2E, 13), (0x2A, 14)):
        associations[sample_id].append(dict(kind="bonus_reaction_delayed", pose_id=pose,
                                            writer=0xBA82, request_site=0x1160,
                                            delay_eligible_services=3))
    associations[17].append(dict(kind="fragment_contact_delayed", writer=0xCEC2,
                                 request_site=0x1160, delay_eligible_services=3))

    def longs(data: bytes) -> list[int]:
        return [int.from_bytes(data[i:i+4], "big") for i in range(0, len(data), 4)]

    starts = longs(table_data["EffectSampleStartOffsets"])
    ends = longs(table_data["EffectSampleEndOffsets"])
    if (len(starts) != 32 or len(ends) != 32 or starts[0] != 0
            or starts[18:] != [0] * 14 or ends[18:] != [0] * 14
            or ends[17] != BANK_END - BANK):
        raise ValueError("Unexpected accepted/reserved offset layout")
    samples = []
    playback_gaps = []
    for i in range(18):
        start, end = starts[i], ends[i]
        if end <= start or (i and starts[i] != ends[i-1]):
            raise ValueError("Stored sample intervals are not positive and contiguous")
        stored_length = end - start
        programmed_start = (BANK + start) & 0xFFFFFFFE
        words = ((stored_length & 0xFFFF) >> 1) & 0x7FFE
        programmed_bytes = 2 * words
        programmed_end = programmed_start + programmed_bytes
        if programmed_start != BANK + start or programmed_end > BANK + end:
            raise ValueError("Unexpected address alignment or programmed sample extent")
        payload = at(BANK + start, stored_length)
        played = at(programmed_start, programmed_bytes)
        omitted = at(programmed_end, BANK + end - programmed_end)
        sample = dict(id=i, id_hex=f"${i:02X}", label=sample_label(i),
                      start_offset=start, end_offset_exclusive=end,
                      stored_start=BANK + start, stored_end_exclusive=BANK + end,
                      file_offset=BANK + start - ORIGIN, stored_bytes=stored_length,
                      programmed_start=programmed_start, alignment_delta=0,
                      aud3len_words=words, programmed_bytes=programmed_bytes,
                      programmed_end_exclusive=programmed_end,
                      omitted_tail_bytes=len(omitted), omitted_tail_hex=omitted.hex(),
                      stored_sha256=hashlib.sha256(payload).hexdigest(),
                      programmed_sha256=hashlib.sha256(played).hexdigest(),
                      request_associations=associations[i])
        samples.append(sample)
        if omitted:
            playback_gaps.append(dict(after_id=i, start=programmed_end,
                                      end_exclusive=BANK + end, byte_count=len(omitted),
                                      hex=omitted.hex()))

    if at(0x14E4, 2) != bytes(2) or at(BANK_END, 40) != bytes(40):
        raise ValueError("Expected zero padding differs")

    def caller(address: int, target: int, label: str, condition: str = "") -> dict:
        short = target < 0x8000 and target == 0x13F6
        opcode = ("4eb8" + f"{target:04x}") if short else ("4eb9" + f"{target:08x}")
        return dict(runtime_address=address, routine=label, condition=condition,
                    instruction_hex=instruction(address, opcode).hex())

    pose_callers = [caller(a, 0x13F6, label, condition)
                    for a, label, condition in POSE_DISPATCH_CALLERS]
    physics_callers = [caller(a, 0xBCDC, label) for a, label in PHYSICS_CALLERS]
    bonus_reaction_callers = [caller(0xB890, 0xBA5A, "Ball bonus recovery loop"),
                              caller(0xC73E, 0xBA5A, "Bomb bonus recovery loop")]
    coverage = sorted(i for i in range(18) if associations[i])
    return dict(
        schema_version=1,
        provenance=dict(sha256=IMAGE_SHA256, image_size_bytes=IMAGE_SIZE,
                        load_address=ORIGIN,
                        input_description="Locally rebuilt R2 reference matching the recorded unpacked retail SHA-256; no new disk extraction",
                        method="Exact byte extraction and word-width arithmetic with bounded static control-flow audit; no audio listening or runtime emulation"),
        summary=dict(accepted_ids=list(range(18)), stored_slots_per_offset_table=32,
                     rejected_zero_slots=list(range(18, 32)),
                     stored_sample_bytes=BANK_END-BANK,
                     programmed_bytes_total=sum(s["programmed_bytes"] for s in samples),
                     omitted_tail_bytes_total=sum(s["omitted_tail_bytes"] for s in samples),
                     direct_request_call_sites=len(requests), delayed_id_write_sites=4,
                     ids_with_identified_request_provenance=coverage,
                     ids_without_identified_request_provenance=[i for i in range(18) if i not in coverage],
                     recovered_code_bytes=0, formatted_table_bytes=sum(t[2] for t in TABLES)),
        layout=dict(bank_start=BANK, bank_end_exclusive=BANK_END,
                    stored_gaps=[], stored_overlaps=[], programmed_tail_gaps=playback_gaps,
                    pose_table_padding=dict(start=0x14E4, end_exclusive=0x14E6,
                                            byte_count=2, hex="0000"),
                    after_bank_padding=dict(start=BANK_END, end_exclusive=0x48220,
                                            byte_count=40, hex=bytes(40).hex(),
                                            following_label="FighterPoseOffsets")),
        programming=dict(id_formula="D1.W & 0x1F; reject masked IDs >= 18",
                         pointer_formula="(0x343CA + start_offset) & 0xFFFFFFFE",
                         length_formula="(((end_offset - start_offset) & 0xFFFF) >> 1) & 0x7FFE",
                         length_unit="16-bit sample words; programmed byte count is twice AUD3LEN",
                         observed_simplification="All starts are even and all extents fit 16 bits; byte lengths round down to multiples of four",
                         volume=64,
                         periods=dict(mode_7="358", mode_5="(420 - 2*BonusSpawnCount + (MasterVBlankTick & 7)) & 0xFFFF",
                                      other_modes="314 + (first RetailRandomByte & 63) + (second RetailRandomByte & 15)")),
        tables=tables, tables_sha256=TABLES_SHA256, pose_rows=pose_rows, samples=samples,
        request_sites=requests,
        delayed_id_writers=[
            dict(runtime_address=0x1536, count_write_address=0x152E, source="ContactDelayedSoundIds", gate="Signed delay > 0"),
            dict(runtime_address=0x1588, count_write_address=0x1580, source="MovementDelayedSoundIds", gate="Signed delay > 0"),
            dict(runtime_address=0xBA82, count_write_address=0xBA86, source="Pose $2E -> ID $0D; pose $2A -> ID $0E", delay=3, gate="Current selected fighter pose matches; no pose-edge test"),
            dict(runtime_address=0xCEC2, count_write_address=0xCEC6, source="ID $11", delay=3, gate="First fragment/body contact; immediate request at $CECC also follows")],
        pose_dispatch_callers=pose_callers, shared_physics_callers=physics_callers,
        bonus_reaction_callers=bonus_reaction_callers, opcode_evidence=evidence,
        caveats=[
            "Request associations describe conditional code paths, not guaranteed audible playback or a sample's audible identity.",
            "Immediate and delayed pose choices share independent last-writer selections; they can originate from different fighter slots.",
            "Foreground and interrupt requests are overwriteable single-entry latches; foreground promotion has priority.",
            "Delayed service is skipped during screen suppression, restart redirection, title mode and foreground freeze; promotion occurs earlier in VBlank.",
            "The retained delayed ID is not cleared on expiry; post-round suppression compares it to $06 without testing the count.",
            "ID $0A has a valid accepted sample entry but no request association in the currently decoded catalog; this is not proof of total runtime unreachability.",
            "The omitted sample tails contain original nonzero bytes; they are not zero padding. The separate 40-byte gap after the bank is zero-filled.",
            "All annotations and formatted tables are DATA; no CODE range or recovered-code count is added."])


def check_source(source: str) -> None:
    """Corroborate the bounded direct-call and direct delayed-write inventory."""
    calls = {int(m[1], 16) for m in re.finditer(
        r"^\s*JSR\s+RequestSoundEffect(?:\.W)?\s*;([0-9a-f]+):", source, re.M)}
    if calls != {site[0] for site in REQUEST_SITES}:
        raise ValueError("Decoded source has an unexpected RequestSoundEffect call catalog")
    writes = set()
    for line in source.splitlines():
        if re.match(r"\s*MOVE\.B\s+.*?,DelayedSoundId(?:\.W)?\s*;", line):
            match = re.search(r";([0-9a-f]+):", line)
            if match is None:
                raise ValueError("Delayed-ID write lacks an instruction address")
            writes.add(int(match[1], 16))
    if writes != {0x1536, 0x1588, 0xBA82, 0xCEC2}:
        raise ValueError("Decoded source has an unexpected delayed-ID writer catalog")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("original", type=Path, help="Known unpacked image or identical R2 reference")
    parser.add_argument("--output", type=Path, default=PROJECT / "docs" / "effect-samples.json")
    parser.add_argument("--source", type=Path, help="Also check decoded direct call/write inventory")
    parser.add_argument("--check", action="store_true", help="Compare existing manifest without writing")
    args = parser.parse_args()
    metadata = analyze(args.original.read_bytes())
    if args.source:
        check_source(args.source.read_text())
    text = json.dumps(metadata, indent=2) + "\n"
    if args.check:
        if args.output.read_text() != text:
            raise ValueError("Existing effect manifest differs from reproducible analysis")
    else:
        args.output.write_text(text)
    print("PASS: 18 accepted samples, 81454 stored bytes, 81444 programmed bytes, "
          "10 table arrays / 392 DATA bytes, 9 direct request sites, 4 delayed-ID writers; no new CODE")


if __name__ == "__main__":
    main()
