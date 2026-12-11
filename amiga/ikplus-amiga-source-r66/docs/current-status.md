# Current status and limits

R66 adds a checked human/audio interpretation of the ball-and-shield bonus to
the completed source reference. It connects the exact effect request paths to
what the six extracted samples sound like, while keeping perceptual labels
separate from recovered code facts and original author terminology.

The maintained source still has the R65 native proof, and R66 repeats that
native assembly after changing only the source-edition comment line. The
separate listening package is identified by hash but its WAV files and
interactive player are not bundled here.

The original disk-check remains a separate deferred research task.

## Exact source boundary

The listing represents the **362,496-byte unpacked image** loaded at `$0600`.
The R66 native build reproduced this SHA-256:

```text
009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d
```

The maintained non-comment assembly identity remains:

```text
39240 lines
38c39291a032d07e3993230bdf9c1663217833e707a0c3d2e73e0b3126e260dc
```

R66 changes reader documentation, navigation metadata, validation tools,
tests, release metadata, and the source-edition line in the generated front
matter. Instructions, operands, labels, symbol values, stored bytes, inline
address comments, code/data boundaries, and all 1,873 maintained body-comment
anchors are unchanged.

The source is a reconstruction, not original author source or a bootable disk
image. A descriptive name records the best established interpretation; it does
not prove the original author's terminology or intent.

## Evidence levels

The [reference guide](reference-guide.md) uses five levels:

1. **Exact storage** — bytes, addresses, instruction encodings, table sizes,
   selector domains, and preserved source structure.
2. **Code-established behavior** — reads, writes, control flow, arithmetic,
   and producer/consumer relationships established by the program.
3. **Perceptual interpretation** — listening-based descriptions of extracted
   audio, explicitly not original filenames or code-established identities.
4. **Observed runtime behavior** — behavior retained in the historical emulator
   evidence package.
5. **Unresolved** — storage or access is known, but a narrower gameplay meaning
   is not established.

These levels must not be merged. Matching assembled bytes does not prove every
descriptive name, and a coherent routine does not prove normal-play reachability.

## Final editorial reference

The checked navigation authority is
[navigation-reference.json](navigation-reference.json). It generates:

- [reference-guide.md](reference-guide.md);
- [glossary.md](glossary.md);
- [subsystem-map.md](subsystem-map.md);
- [data-layout-index.md](data-layout-index.md);
- [reading-routes.md](reading-routes.md);
- [landmark-index.tsv](landmark-index.tsv).

The layer contains 17 subsystems, 92 distinct landmarks, 51 glossary terms, 12
curated layouts, all 31 static-table layouts, eight representation summaries,
and eight reading routes. The validator checks 194 local links.

## Native build status

Native assembly is **PASS** in R66. The build used VASM 1.8k and the four
required files from the pinned `amiga-includes` revision. It checked:

- the complete 362,496-byte output identity;
- all 2,685 maintained runtime-address names;
- all 39 local assembly constants;
- all ten selected include constants;
- both old and new VASM listing formats through one strict verifier.

The exact toolchain metadata is in [native-toolchain.json](native-toolchain.json),
and the completed run is in
[native-build-verification.json](native-build-verification.json). The assembler
and include checkout are external dependencies and are not bundled.

The run did not receive an independently supplied retail image, so
`direct_original_comparison` is false. The produced length and SHA-256 match the
established reference exactly. See
[native build and final release validation](native-build-and-final-validation.md)
for that distinction.

## Maintained program model

The source inventory contains 2,685 runtime-address names, 39 local assembly
constants, ten selected include constants, and 1,873 synchronized full-line
comment anchors. No automatic `LAB_*` or `EXT_*` definition remains.

Important distinctions include:

- foreground service, fight pass, VBlank service, animation entry, and video
  frame are different events;
- move ID, animation cursor, pose ID, and contact-shape ID are different values;
- physical framebuffer A/B allocations are not permanent display/drawing roles;
- round points, packed-BCD score, floating award graphics, and stored score
  images are separate representations;
- stored slots, valid selectors, exclusive boundaries, terminators, padding,
  and null entries are not interchangeable.

See the [glossary](glossary.md) and
[data-layout index](data-layout-index.md) for the checked definitions.

## Historical evidence boundary

The unchanged R35 full archive remains the debug/evidence baseline. It contains
raw captures, vAmiga snapshots, observers, and evidence-dependent fixtures. R66
contains compact summaries and selected images but no raw machine snapshot and
adds no gameplay capture. See [evidence-baseline.json](evidence-baseline.json).

The ball/shield listening lab is a second, much smaller external package. R66
records its 27-member ZIP identity in
[ball-shield-audio-evidence.json](ball-shield-audio-evidence.json) and rewrites
its findings into [ball/shield bonus sound design](ball-shield-sound-design.md).
The source archive includes no WAV or HTML listener from that package.
