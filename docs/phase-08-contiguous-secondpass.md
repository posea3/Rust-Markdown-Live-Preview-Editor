# Phase 8 — contiguous nodes and second-pass CPU

This slice follows the reviewed Obsidian integration [PR45](https://github.com/posea3/Rust-Markdown-Live-Preview-Editor/pull/45)
at main `51437a285c77dbcb9a8f33f7a57cbb1684417b51`. The correctness PR passed
six exact-head push/PR jobs. All three integrated-main jobs in
[run870](https://github.com/posea3/Rust-Markdown-Live-Preview-Editor/actions/runs/48034252121)
also passed. The original external commit is preserved in main's ancestry.

## Capture admission and failed-start identity

`capture-phase8-growth-copy.ps1` now validates StartSequence against the selected
group's1..count before inspecting build/output/profiler paths or taking a lease.
Zero, negative and count+1 indices reject for all four groups; first/last valid
indices retain the full exported schedule. The20-case regression exercises the
actual entrypoint and bounded helper.

Run IDs remain unique for every attempt. A positive PID and creation time acquire
a process-lifetime identity; multiple uncreated0/0 failed starts and incomplete
failed-start provenance remain separate attempts. Successful unknown and negative
process identities, duplicate run IDs and duplicate real lifetimes still reject;
reused PIDs with different creation times remain valid. Eight identity cases pass.

All137 growth/copy models and the prior1576-raw-file canonical audit pass. No raw
source/environment/process/profile bytes or numeric comparisons changed; only
current-tool certificates were repinned. Root lockA05 is preserved.

## Result

The single end-node borrowing candidate was rejected. Complete parse misses the
prospective3% CPU reduction gate at both sizes, and1MB constructor regresses.
Ordinary end handling and its candidate-only budget test are restored exactly to
diagnostic baseline D. Opt-in counters, CPU/native controllers, regression tests
and all data remain. There is no accepted CPU or whole-editor speedup claim.

| Route | Input | Median paired CPU reduction | Favorable cycles | Fixed gate |
|---|---|---:|---:|---|
| Complete parse |1MB|1.503759%|2/3|fail; needs>=3%|
| Complete parse |10MB|1.406121%|3/3|fail; needs>=3%|
| Constructor/drop |1MB|-1.834862%|1/3|fail; regression and insufficient wins|
| Constructor/drop |10MB|0.207900%|2/3|pass|

Negative reduction means an increase in CPU. Raw events batch CPU worsens2.67%
at1MB and improves0.14% at10MB (median of three paired cycles); it is informative,
not an acceptance gate. That batch includes constructor and parser drop. The
native events tag excludes those two operations, but includes event-object
drop/counting. Separate batches are not subtracted to invent exclusive CPU.
Source/document/snapshot preparation and one warmup are outside ordinary work;
these are repeated parses of a prepared snapshot, not cold source-changing edits.

All nine allocation/retained-backing pairs pass, including public String capacity,
metadata boxes, child vectors and private parser storage. Syntax and raw
event/range FNV fingerprints, event counts and known source fingerprints agree
across kinds/variants. Fingerprints are consistency checks, not collision-free
equality proofs; exact event/range regressions also cover Unicode and structure.

## What the access counts establish

`node-access-diagnostics` counts logical shared/mutable TreeIndex operator
requests. It does not count all memory operations. Cell writes can prevent
compiler coalescing, and extra Tree fields can perturb layout. Default builds
contain no counter fields/calls; counter timings never enter ordinary CPU gates.

| Input | Baseline event shared requests | Candidate | Saved | Emitted ends |
|---|---:|---:|---:|---:|
|1MB|1926570|1667970|258600|86200|
|10MB|19267041|16680861|2586180|862060|

The candidate removes exactly three logical shared requests per emitted end over
all nine fixtures. Constructor/mutable counts remain unchanged. A RED5vs2→GREEN2
budget test and exact event/range tests passed before the candidate was frozen.
This source-level reduction does not establish fewer physical loads or a useful
CPU improvement. The ordinary iterator body was restored after rejection.

## Native evidence and provenance

The15-process diagnosis cohort (nine access/six native) precedes candidate
selection. The separate152-process comparison contains48 parse/constructor CPU,
24 events CPU,14 small/adversarial controls,36 allocation/growth,18 access and12
native workloads. Diagnosis baseline observations are never pooled into the
comparison. All interpreted process lifetimes are serial; builders/collectors
share an exclusive lease. The first short access run completed but failed
verification because peak memory was not observed before exit. It remains a
separate failed attempt. READY/END live memory observation was repaired with a
real waiting-child regression, and the complete nine-run access diagnosis was
restarted in a fresh directory.

All18 native profiles meet the fixed3-second/100-sample/0.2-tagged-second coverage
and5% unresolved-tagged-app-weight limits. Observed unresolved tagged application
weight is zero. OffsetIter::next is the largest tagged leaf group in the baseline
event profiles; inline handling and item-to-event conversion also remain visible.
Complete parse/constructor profiles retain tree append, allocator and copy-named
stacks. Weights are QPC stack residence, not exclusive CPU. Copy/growth classes
are stack-name heuristics; inlining and sampling limit causal attribution.

The [method](phase-08-secondpass-method.md) froze the gate and complete comparison
before ordinary observations. Main M is the ordinary baseline; D is used only
for baseline access diagnostics; E is the rejected candidate:

- M: `51437a285c77dbcb9a8f33f7a57cbb1684417b51`
- D: `da06f955b86aaf58a8f60a693604e58fea5cf5e0`
- E: `738a8b7a00c3dd9ea02b276474797c42a633cb3f`

Builds pin Git source bytes, explicit example overlays, lockA05, exact Cargo
features, Rust/Cargo1.90 x64 Windows release settings, executable hashes and
original-basename PE/PDB GUID+age certificates. Comparison variants share a
physical source/cache path. The host snapshot is labeled with its observation
time; it is not per-attempt machine telemetry. Executables/PDBs are not published;
their source/build/hash certificates and loaded-module bounds are retained.

The [archive](performance/2026-12-08-secondpass/README.md) retains1457 raw files,
168 captured attempts/167 valid workloads/one failed verification. Tables contain
516 deltas and all199 positive deltas. Current-tool/derived certificates may
repin; historical raw/source/environment/process/profile bytes remain unchanged.
Export briefly stopped on its own open assembly log;1431 already copied files
were verified unchanged before completing metadata export. No measurement was
rerun or selected because of that file-copy issue.

## Reproduction

Use a full-history checkout, PowerShell7.3+, pinned Rust1.90 Windows64, normal
compiler flags and no ambient Cargo config. A new clone needs lock/cache
preparation; preserve an existing lock and verify it instead of overwriting it:

```powershell
if (-not (Test-Path -LiteralPath Cargo.lock)) {
    Copy-Item -LiteralPath docs/performance/2026-12-08-secondpass/Cargo.lock.snapshot -Destination Cargo.lock
}
if ((Get-FileHash -LiteralPath Cargo.lock).Hash -cne 'A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87') { throw 'Pinned lock differs' }
cargo fetch --locked
$diagnostic = 'da06f955b86aaf58a8f60a693604e58fea5cf5e0'
$candidate = '738a8b7a00c3dd9ea02b276474797c42a633cb3f'
$builds = Join-Path (Get-Location) target/phase-08-contiguous-secondpass/replay-builds
./scripts/build-phase8-secondpass.ps1 -Directory $builds -DiagnosticBaseline $diagnostic -CandidateCommit $candidate
./scripts/capture-phase8-secondpass.ps1 -BuildDirectory $builds -Directory (Join-Path (Get-Location) target/phase-08-contiguous-secondpass/replay-cpu) -DiagnosticBaseline $diagnostic -CandidateCommit $candidate -Group cpu
./docs/performance/2026-12-08-secondpass/audit-evidence.ps1
```

The replay CPU command targets frozen rejected E, rather than silently measuring
the restored current runtime. Other comparison groups are `events`, `controls`,
`diagnostics`, `access` and `native`; outputs must be fresh. Native also requires
`-Profiler <verified x64 sleepy.exe>` from the pinned
[tool manifest](performance/2026-12-07-stack-cpu/native-tools.json). Replay data is
separate; the canonical audit checks the original archive, not new run IDs.

## Remaining work

Physical instruction/address-level attribution in OffsetIter::next, inline
handling and item-to-event conversion is next: logical operator counts alone
were insufficient. Separate consumer/build/drop costs with direct tagged work,
without subtracting unrelated batches. Preserve allocation/ownership bounds while
investigating remaining constructor append/growth and public metadata/string work.
Cold source-changing edits, real editor preparation/rendering, incremental or
background parsing and native editor acceptance remain separate Phase8 gates.
This performance branch stays Draft; only the reviewed correctness PR is merged.

The diagnosis is partial with respect to the original full decomposition spec.
No separate consumer/build/drop CPU measurement was completed in this slice.
Baseline full-parse profiles contain SyntaxNode drop-named leaf residence of
0.1249529 seconds at1MB and0.1846764 seconds at10MB. Those sampled leaf weights
are within the full-parse tag; they neither isolate total destruction nor bound
exclusive consumer/build/drop CPU. The event tag isolates raw-event consumption
from constructor/parser drop only. The plan leaves direct consumer/build/drop
attribution unchecked; this is remaining work, not a measured optimization.

The final review also repaired archive handling of pre-verification collector
failures and legal suffix resumes. Catalog rows bind to frozen sequence numbers;
successful prefixes retain their actual status, optional exclusions require an
explicit reason, and interpreted coverage/order must be complete and unique.
Original producer target/package/executable identity is checked before artifact
normalization. No workload was rerun and all1457 raw files/516 deltas remain.
