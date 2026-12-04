# Phase8 source-changing edit allocation costs

This proposed, unmerged slice follows [first-refresh source reuse](phase-08-first-refresh.md).
The earlier first-refresh breakdown CSV now carries `action` and `first_refresh`
from its bound cohort. Historical raw/source/environment pins are unchanged.

The Windows experiment accepts an allocation reduction with unchanged observed
total CPU; it establishes no CPU speedup or native presentation-latency gain.

## Measured change

The actual `LivePreviewState::refresh` runs serially in an opt-in windowless mode
of the existing IME lab. It inserts `x` at source0, refreshes, then verifies a
separate fresh clone-based frame after root END. Undo, caret reset and reference
work stay outside the measured root. Display, projected structure/widgets,
logical block ranges, all caret stops and both source-edge affinities must agree.
This shares rendering rules and is not an independent renderer or pixel oracle.

Frozen baseline attribution at `e96355d699de079e38077e53d8ad4dd6f3affc01`
found five source copies per1MB edit:5,000,005 input bytes and4,900 rope chunks.
Their combined copy wall time is about1ms. An isolated original1MB flatten
requests3 allocations/1,000,064 bytes: the exact output String plus rope iterator
storage. Byte counters alone do not imply allocation counts or CPU time.

The measured candidate keeps those five source copies and normal core/parser
APIs. It consumes projection widget payloads, compacts nested spare capacity,
and allocates an exactly sized inactive-widget Vec; it pre-counts graphemes to
reserve exact caret-stop storage; and it removes the frame text copy immediately
overwritten by composition-overlay initialization. Normal builds contain no
diagnostic policy lookup. A feature-only thread-local RAII baseline retains the
clone/growing-Vec/duplicate-copy path for comparisons and fresh reference work.

## Matched1MB results

One clean producer, `ee849d91b9a9b0e65071fd3e3a135a02dffdea74`, supplies two
release builds: ordinary allocator CPU and existing `stats_alloc` request counts.
The recorded machine is an Intel i5-3570 with4 logical processors, Windows NT
10.0.26200.0 and Rust1.90.0 x86_64-pc-windows-msvc, using the existing locked
offline release recipe.
Each has twelve fresh serial processes: four10KB/100KB controls with3 samples
and1 warmup, then reversed baseline/optimized × total/stages1MB blocks with
1 sample and0 warmups. All24 attempts complete; none is replaced or censored.
Allocator-instrumented CPU is never pooled with ordinary-allocator CPU.

| Ordinary allocator, total role | Baseline CPU ms | Optimized CPU ms | Baseline wall ms | Optimized wall ms |
| --- | ---: | ---: | ---: | ---: |
| block0, baseline first |171.875|171.875|187.6863|326.4406|
| block1, optimized first |156.25|156.25|274.2445|240.5828|
| CPU median |164.0625|164.0625|—|—|

Both allocation total pairs give the same counts:

| Counter | Baseline | Optimized | Reduction |
| --- | ---: | ---: | ---: |
| allocations + reallocations |328,871|290,050|38,821 (11.8043%)|
| `bytes_allocated` |100,371,840|96,980,499|3,391,341 (3.3788%)|
| retained caret-stop capacity |524,288|456,944|67,344 stops|
| widget Vec + nested payload requested capacity |4,608,830|3,262,670|1,346,160 bytes|

`bytes_allocated` includes reallocation growth in `stats_alloc`; do not add
`bytes_reallocated` again. These are allocator request/capacity values, not
physical heap residency or traffic. Projection/display String capacities remain
560,383 bytes. Payload compaction keeps the same nested payload capacity as a
deep clone; the retained widget saving is unused output Vec slots.

The block0 allocation-stage attribution explains all3,391,341 removed bytes:

| Stage | Baseline allocations / reallocations | Optimized allocations / reallocations | Baseline bytes | Optimized bytes |
| --- | ---: | ---: | ---: | ---: |
| projection widget construction |51,721 /13|1 /12,930|4,608,830|2,586,000|
| caret stops |1 /17|1 /0|6,291,456|5,483,328|
| initial frame copy |1 /0|0 /0|560,383|0|
| final display copy |1 /0|1 /0|560,383|560,383|

Moving payloads removes deep clones but compaction adds shrink requests.
The private widget stage now owns candidate disposal; initial baseline stage
attribution and this constructor's stage timing are not identical work units.
Projection and whole-root totals include the disposal in both policies.

## Regressions and limits

The extra grapheme pass costs CPU. Ordinary staged caret CPU goes15.625→46.875ms
in block0 and0→46.875ms in block1; its wall time goes29.7895→43.1849ms and
25.4204→40.6829ms. Whole staged CPU worsens156.25→203.125ms and109.375→203.125ms.
Stage handshakes include observer/IPC work, so these do not replace total-role
CPU, but they remain visible regressions. The first total wall pair also worsens
by138.7543ms; no wall-latency improvement is claimed.

All optimized1MB process peaks are higher. Ordinary-allocator baseline peaks
span106,541,056–106,876,928 bytes, optimized107,347,968–107,524,096; allocator
baseline106,246,144–106,811,392, optimized107,020,288–107,626,496. Peaks include
startup, independent references, Undo/reset and teardown, and do not isolate the
retained editor heap. Lower requested capacity does not establish lower process
peak memory.

The predeclared gate requires both allocation total pairs to reduce requests
and bytes, matching source/semantic work, no retained-capacity increase, and
ordinary total CPU increases no greater than31.25ms for each pair and medians.
It passes. A CPU speedup additionally needs both savings strictly above31.25ms
and median reduction at least10%; it fails. Small controls remain separate:

| Fixture / policy | Median ordinary CPU ms | Median total wall ms |
| --- | ---: | ---: |
|10KB baseline|0|1.8736|
|10KB optimized|0|2.1747|
|100KB optimized|15.625|17.1087|
|100KB baseline|15.625|17.6093|

Process CPU comes from external Windows user/kernel counters at acknowledged
boundaries. Total mode has no nested handshakes. Empty/busy/heap/isolated-flatten
controls,90s/1.5GB/5s guards, monotonic counters and observed DONE-to-exit ticks
are checked. Quantization, scheduling and the serial/windowless workload limit
generalization. There is no native UI-thread, GPU, pixel, IME or accessibility
performance acceptance from this experiment.

## Evidence and validation

[CPU](performance/2026-12-04-edit-source-cpu) and
[allocation](performance/2026-12-04-edit-source-allocation) archives bind one
environment,326 producer sources,24 current tools and81 raw files each.
Readers require complete ordered scopes, source revisions/digests, fresh output
proofs (120 overall), all24 distinct non-overlapping process lifetimes, correct build features,
terminal successful Cargo artifact recipe, binary/lock/source/raw hashes and strict schedule identity.
Ownership and exact repository ancestry are checked before invalidation. The CPU
archive's `pair-complete.json` is the only authoritative completion record; it
binds both archives' raw inputs, validation metadata and derived outputs. It is
invalidated first and published with one final atomic move. Per-side verification
files explicitly remain non-authoritative prepared records. Caught failures roll
back both sides; a real process interruption after the first prepared record
leaves no pair authority.
Archive-wide Git `-text` rules preserve captured bytes across platforms.

The [diagnostic archive](performance/2026-12-04-edit-source-diagnostics/README.md)
retains all33 development/baseline/candidate/native-smoke attempts and their267
raw/artifact files, including the original rejected flatten calibration and
intentional wrong-kind failure. They are not pooled with the matched experiment.
All1,588 previous raw pins and the untracked root lock remain preserved.

Local verification includes full default/all-feature/native Rust tests,
default/all-feature Clippy, vendor SIMD/allocation tests, allocator example,
docs/fmt;38 portable protocol cases,42 complete-record cases,38 genuine-producer
and artifact cases,28 acceptance models and24 ownership/actual-archive cases.
Additional checks cover10 logical proof-state cases,6 actual nested allocation
counter cases,2 Windows process framing cases, exact repository ancestry,
publication failure/real process interruption and7 fixed diagnostic inventory
cases. The 33 diagnostic attempts, their outcomes and all267 file identities are
required independently of the supplied manifest.
Four native protocol6 edit/selection × total/stages10KB smokes pass12 mapping
proofs separately. Earlier first-refresh51 protocol and82 model cases still pass.
Exact final-head push and PR three-OS CI passed on commit
`4b5727bf0cd8a2ec388a8a37cc1a3e2d3b3154d0`: six distinct jobs and all24 new
step results succeeded. The verified run/job identities were attached to
[Draft PR37](https://github.com/posea3/Rust-Markdown-Live-Preview-Editor/pull/37).

PowerShell7.3/.NET7+, full Git history and the pinned lock are required:

```powershell
pwsh -NoProfile -File docs/performance/2026-12-04-edit-source-cpu/audit-evidence.ps1
```

For a new experiment, commit clean sources, freeze both builds with
`scripts/build-phase8-edit-costs.ps1`, then iterate `Get-Phase8EditCostSchedule`
separately for CPU and allocation using `scripts/profile-phase8-edit-costs.ps1`
and the matching frozen manifest. Keep every outcome and analyze complete
schedules. No executable or bit-identical rebuild claim is published.

## Final independent review

One fresh whole-branch review found no rendering/caret-mapping regression.
One Critical and seven Important evidence findings were handled in one
test-first fix pass: exact repository ancestry; preserving received bytes and
rejecting unterminated DONE; terminal successful Cargo builds; owned-copy
allocation minima and inclusive child bounds; all-fixture/all-logical-state
semantic agreement; single atomic pair authority; fixed diagnostic inventories
and outcomes; and lifetime bounds on final process CPU.

The malformed runner case was reproduced with an actual synthetic Windows
process, and publication interruption with an owned PowerShell process killed
after its first prepared record. The timed editor implementation and independent
reference did not change. The frozen producer emits complete newline-terminated
records with checked flushing and successful exit. Original captures remain
verbatim and pass the stricter reanalysis; only current validation-tool bindings
and derived outputs change.

The grapheme/reveal follow-up fixed the deferred `stages.csv` output order with
an explicit28-column contract and updated this historical CI wording. Reanalysis
changed current tool bindings and derived outputs; captured bytes were preserved.

The first remote delivery exposed a native-only non-Windows Clippy error: the
shared fixture module was enabled where the Windows native driver could not
consume it. Its module/import cfg now follows the actual native-Windows or
cross-platform edit-cost consumers. Windows measured code and reference behavior
remain unchanged. Fresh exact-head push/PR CI passed after this portability fix;
the original failed/cancelled delivery runs remain in GitHub history.

## Remaining work

The exact grapheme pre-count is an observed CPU cost; revision-safe caret reuse
or a single-pass allocation strategy needs a separate matched experiment across
giant lines and Unicode. Projection reveal grouping still requests35,195
allocations at1MB; parsing, scanning and metadata construction remain larger
allocation sources. Five source copies remain, with about1ms measured copy wall
time here; eliminating them would require separately justified shared-source API
work. Incremental/background preparation, viewport/layout caches, larger and
different native workloads, Windows/macOS physical IME/accessibility acceptance
and PR-stack integration remain. Phase9 is a separate roadmap gate.
