# R29 verification-only incomplete trace

`first-replay-reject-up-source-before/trace.jsonl` is an unchanged copy of the
incomplete log found in the initial independent verification run. It is **not
a canonical gameplay capture**, and no counters from this directory are added
to any gameplay coverage union.

The initial replay reported success during its immediate checks. A later
comparison found this file to contain 34 complete JSON records, ending in a
`state_sample` instead of the required stop/summary suffix. Its final newline
is present. The reason for the discrepancy is not established.

- Bytes: 26,078.
- SHA-256: `2e2153627617345c814a48fc520acf70efd855da329f855527eabf0eb5ff33d3`.
- The accompanying `separate-summary.json` is the original separate summary
  file from that verification directory. It was **not** appended to the trace.
- All 31 canonical R29 traces remain complete and unchanged.

The root case and its twelve dependent verification captures were executed
again in a separate output directory. The final
[comparison record](../highscore/replay-verification.json) identifies that
13-capture dependency-closed retry and compares it against the intact canonical
evidence. No missing trace records were reconstructed.

Only this diagnostic trace and its separate summary are retained here. The
other temporary verification build outputs are not distributed. The smaller
source-and-tools download includes this explanation but omits the two raw
diagnostic files along with the rest of the raw runtime corpus.
