# Native build and final release validation

R65 closes the planned editorial sequence by assembling the maintained source
with an independently supplied native toolchain and checking the complete
binary, symbol table, source package, and release boundary.

## Result

The native build produced exactly 362,496 bytes at origin `$00000600` with
SHA-256:

```text
009e1389283b19e22da364879da6c739ece9c4dd126eb17e2f8c671cc0a12e8d
```

This is the established identity of the unpacked IK+ retail program. The
assembler listing also reproduced all 2,685 maintained runtime-address names,
all 39 local assembly constants, and all ten selected hardware include
constants at their expected values.

No independently supplied retail binary was passed to this R65 run. The result
therefore establishes an exact length-and-hash identity match. It is not a
second direct byte comparison against a separate original file. The verifier
supports that stronger local check through `--original` when the user supplies
the unpacked retail image.

## Native toolchain

The build used the Linux `vasmm68k_mot` binary from the VS Code Amiga Assembly
1.9.0 extension artifact. The binary reports VASM 1.8k with the M68k backend
2.3o and Motorola syntax module 3.15a. Its exact provenance and hashes are in
[native-toolchain.json](native-toolchain.json).

The four required include files came from
`meithecatte/amiga-includes` commit
`899280c5bf164b439f0c025fb9fd5886bc83ccb5`. Each local file was checked against
its Git blob identity before assembly. The source archive records these
identities but does not redistribute the assembler or include checkout.

## Listing compatibility

The historical verifier requested VASM's `-Lall` listing option. VASM 1.8k
predates that option, but its ordinary `-L` listing still contains the complete
symbol table. R65 makes the verifier strict and version-aware:

1. It first assembles with `-Lall`.
2. It retries without `-Lall` only when VASM explicitly reports that the option
   is unknown.
3. It accepts both the newer `name A:hex` / `name E:hex` symbol syntax and the
   older `name EXPR(decimal=0xhex) ABS/EQU` syntax.
4. It normalizes signed decimal renderings of high 32-bit absolute addresses
   before comparing them with configured hexadecimal values.

The R65 run used this documented fallback. Its listing contained 3,053 symbols
and all maintained labels and constants matched.

## Preservation boundary

R65 changes release documentation, validation tools, tests, package metadata,
and the source-edition line in the generated front matter. It does not change
an instruction, operand, maintained label value, stored game byte, inline
address comment, code/data boundary, or any of the 1,873 maintained body-comment
anchors.

The maintained source, upstream listing, and configuration non-comment
identities remain unchanged. Exact R64 front matter, navigation authority, and
release reports are preserved under [research-history](research-history/).

## What was not run

R65 adds no emulator capture and does not rerun the historical evidence corpus.
The separate R35 full archive remains the debug/evidence baseline. Original
disk-check execution also remains a separate deferred research task; the retail
call is preserved in the source.
