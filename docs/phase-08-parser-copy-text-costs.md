# Phase 8 parser growth, copies and owned text costs

Slice22 is proposed above the unmerged [PR40 storage slice](phase-08-parser-storage-costs.md).
Private link text now owns up to15 UTF8 bytes inline; longer values remain owned
boxes. Shallow builder child buffers drain in place. Public getters, const
metadata APIs, public String variants and parser capacity policy stay unchanged.

## Matched actual-host result

The separate Windows windowless Protocol5 experiment B completed all12 CPU and
12 allocation processes. Both1MB total pairs reduce allocation+reallocation
requests259,182→254,872 (4,310 /1.6629%) and requested bytes87,858,027→87,840,787
(17,240 /0.0196%). Each ordinary total CPU pair is unchanged; the median is
164.0625ms before and after. **optimization_accepted=true; cpu_speedup_claim=false**.

| 1MB ordinary CPU experiment | Adapted baseline | Candidate |
|---|---:|---:|
| Total pair0 CPU |156.250ms|156.250ms|
| Total pair1 CPU |171.875ms|171.875ms|
| Total pair0 work wall |165.2604ms|168.4154ms|
| Total pair1 work wall |174.2046ms|177.7376ms|
| Staged pair0 CPU |187.500ms|171.875ms|
| Staged pair1 CPU |140.625ms|187.500ms|
| Staged pair0 work wall |621.3228ms|604.9030ms|
| Staged pair1 work wall |611.0259ms|599.1133ms|

The last staged CPU pair increases46.875ms. It is disclosed, not treated as an
ordinary-total acceptance pair. The fixed gate requires both total allocation
pairs to reduce requests AND bytes, each/median ordinary total CPU increase
<=31.25ms, and all declared retained budgets to not increase. Those gates pass.
Speedup additionally requires both savings strictly>31.25ms and median reduction
>=10%, plus unadapted ordinary controls. They do not establish speedup here.
Ordinary in the matched-host experiment means the System allocator; its fixed
edit-cost work accounting remains enabled. The separate counter-free parse
controls below compile it out. Control10KB/100KB processes use3samples/1warmup; the reversed1MB total/stages
blocks use1/0. Every warmup and sample is validated, including all12 PR40
baseline allocation occurrences before aggregation. No inclusive scopes are
summed as exclusive CPU. Process CPU is quantized in15.625ms units on this host.

Protocol5 retains37-field ROW/26-field PROOF/44-column stages.csv and the V4
graph. Both policies retain PR40 grouping/scanning/tree/child allocation policy.
Its baseline converts String to the shared private boxed representation without
extra allocation for these fixtures. That adapter preserves exact PR40 request
budgets but is **not an exact PR40 CPU baseline**. The verdict records
`cpu_baseline_kind=shared-private-text-adapter` and always suppresses a CPU
speedup claim. Protocol1/2/3/4/native6 meanings remain separate.

## Growth and remaining copy CPU

Instrumentation producer`b263f6db7b7f84f200f526e9175b8f9a2e5a2ff3` retains the
original PR40 String representation and builder algorithms. Counter-free
constructor batches run32 iterations after one warmup. PR39 geometric growth
and PR40 midpoint growth use the same original producer.

| Original fixture | PR39 CPU /32 | PR40 CPU /32 | Difference /constructor |
|---|---:|---:|---:|
| Mixed1MB |703.125ms|937.500ms|+7.32421875ms|
| Metadata dense |1171.875ms|1640.625ms|+14.6484375ms|
| Sparse single line |62.500ms|62.500ms|0ms|

| Cold growth census | PR39 | PR40 |
|---|---:|---:|
| Mixed1MB nodes |275,841|275,841|
| Final node capacity |524,288|393,216|
| Growth requests /address changes |12 /9|23 /16|
| Relocated live-byte upper bound |25,116,672|43,868,160|
| Growth-operation wall (construction/reserve/push) |6.9954ms|13.7930ms|
| Dense growth requests /address changes |13 /10|25 /17|
| Dense relocated live-byte upper bound |50,282,496|87,318,528|
| Dense growth-operation wall (construction/reserve/push) |15.6132ms|27.9461ms|

The optional census records capacity changes, live nodes, pointer-address
changes and inclusive growth-operation wall intervals (node construction, reserve,
then push, with diagnostic overhead). Relocated live bytes are an upper bound,
**not physical copied bytes**. Cold profiled growth walls and warmed ordinary
constructor CPU are different experiments; their differences do not isolate
allocator copy CPU. Capacities remain unchanged to retain PR40's bounded memory
savings. The candidate32-constructor CPU observations are812.5ms for1MB,
1281.25ms dense and46.875ms sparse, despite unchanged constructor algorithms;
these binary/run differences are observations, not attribution to text storage.

## Original work-instrumented parse controls

The original String producer and candidate`990c6d87f217169762f51a061abe4400a8ee3942`
each run16 full parses after one warmup. These binaries exclude allocation and
growth counters but enable cost-profiling event/node work accounting. Their
CPU values are work-instrumented, not counter-free ordinary parse evidence.
Root Debug digests agree across the original modes/producers for all six fixtures.
These are single batches, not a statistical CPU speedup claim.

| Fixture | CPU ms before→after /16 | Work wall ms before→after /16 |
|---|---:|---:|
| 10KB |15.625→15.625|13.3557→10.0308|
| 100KB |125→109.375|135.6789→103.6685|
| 1MB |1062.5→1000|1309.4526→1011.0536|
| 10MB |10562.5→9203.125|12799.5886→9541.0815|
| Single line |31.25→46.875|47.6284→38.4383|
| Metadata dense |2546.875→2531.25|3122.9749→2564.5193|

The single-line CPU observation regresses one quantum. The independently
recomputed [48-row kernel table](performance/2026-12-06-parser-copy-text-kernels.csv)
also retains every allocation, constructor, growth and observed-peak result.
The [192-row standalone table](performance/2026-12-06-parser-copy-text-standalone.csv)
includes both normal/detail modes, load/edit stages and all process peaks.
Normal parse-wall regressions are10KB edit0.7934→0.8102ms,1MB edit72.0615→76.2960ms
and10MB load697.9031→840.1879ms. Two normal and five detailed process peaks rise.
Three allocation-kernel peaks also rise. All positive deltas, including small
stage changes, remain in the [78-row positive-delta table](performance/2026-12-06-parser-copy-text-regressions.csv).
The78-row table also includes primary B CPU/allocation observations, cold growth
census/timing/peak changes, the new ordinary controls and rejected A observations.
For example allocation B pair1 CPU156.25→187.5ms and wall172.5892→177.2004ms,
ordinary10KB control wall2.1337→2.3070ms, and100KB growth peak9,003,008→9,822,208bytes
are disclosed. Rejected A rows remain unvalidated observations and never supply
acceptance authority. PR39 constructor comparisons remain separately labeled above.

## Counter-free ordinary parse controls

A separate [12-process archive](performance/2026-12-06-parser-copy-text-ordinary/README.md)
adds the committed c08d960 measurement example to exact b263/990 product source
snapshots. No product/parser/reference algorithm changes are applied. All Cargo
features for the example, core, Markdown and both parser packages are empty,
so event/node work accounting, allocation probes and growth probes compile out.
Each process again measures16 parses after1warmup, with90s/1.5GB/5s guards.

| Fixture | Ordinary CPU ms before→after /16 | Work wall ms before→after /16 |
|---|---:|---:|
| 10KB |15.625→15.625|10.7695→9.8804|
| 100KB |109.375→109.375|107.8729→103.3693|
| 1MB |1062.5→984.375|1071.5470→997.3067|
| 10MB |9906.25→9250|9969.3890→9463.9148|
| Single line |31.25→46.875|40.4421→42.0015|
| Metadata dense |2562.5→2562.5|2580.7907→2580.1434|

The single-line ordinary CPU rises15.625ms and wall rises1.5594ms. Ordinary
process peaks rise307,200bytes on100KB,8,192 on the single line and73,728 on
dense metadata. The [full table](performance/2026-12-06-parser-copy-text-ordinary.csv)
retains all values. These single batches include coarse handshake/END reporting
in the CPU window and do not establish statistical speedup or overall editor
speedup. Primary B's ordinary-total CPU is unchanged.

The new harness hashes full SyntaxSnapshot Debug; the original kernel hashes
root Debug. Each of six normal full-snapshot pairs agrees, and each original
root-scope group agrees. Their numeric hashes are not compared across scopes.
Frozen product/harness sources and the independent parser suites support the
semantic comparison. Semantic hashing occurs after the timed interval.

## Allocation and ownership attribution

Detailed edited1MB parse requests fall120,765→116,455 and requested bytes
34,183,175→34,165,935. Constructor4,360requests/19,302,104bytes, event decoding
4,326/908,254 and source preparation3/1,000,065 remain unchanged. The remaining
syntax/builder/drop interval saves the4,310 borrowed destination conversions
and17,240bytes. Titles already supplied as boxed strings transfer without a
conversion request; inlining their live storage is distinct from request savings.

The ordinary allocator integration case has1024 link/image stanzas:
11,303→9,255 requests, saving exactly2,048requests/9,216bytes. It verifies escaped
values, UTF8/NUL/15/16-byte boundaries, source-drop independence, Clone/Debug/Eq
and the boxed-title representation. Its exact counter test runs separately
without detailed logging; captured detailed harness output can allocate.
On64-bit targets private text remains24bytes, link metadata80, metadata88 and
SyntaxNode48. Layout-only assertions are guarded by pointer width; only x64 was
executed locally, so this is not a32-bit runtime test claim.

The [owned-field census](performance/2026-12-06-parser-copy-text-owned-fields.csv)
shows4,310 inline nonempty link fields /17,240value bytes in1MB, with zero
nonempty heap link fields. Legacy ownership `output_capacity` correctly reports
15fixed bytes per inline field (64,650here); it **does not mean heap bytes**.
The new census separates inline value bytes from heap field/value bytes.
Public fenced-info Strings still allocate4,310requests/17,240bytes here;
metadata-dense public labels retain250,001 String requests. Boxed metadata and
deep child vectors remain. Draining shallow child buffers preserves allocation
counts/capacities; source-level buffer moves alone do not establish copied CPU.

## Preserved attempts and reproducibility

Primary attempt A completed all24 processes; one allocation10KB candidate
calibration had46.875ms CPU/182.5875ms wall and failed the unchanged62.5ms busy
floor. All24 are retained as a rejected experiment, including its23 otherwise
valid transcripts and [all root observations](performance/2026-12-06-parser-copy-text-rejected-a.csv).
No A observations supply B authority. A150ms stimulus was increased to500ms
outside work intervals in producer`9d6726ae70ba6f619bcfa97b3aea5861d73caf7c`.
That producer's pinned source set differs from990 only in the host driver;
parser/reference code is identical. All numeric validation/acceptance floors
remain unchanged. B repeats the complete24 schedule; no pooling or replacement.

The [diagnostic archive](performance/2026-12-06-parser-copy-text-diagnostics/README.md)
pins773 files and102 measured diagnostic attempts:48 kernels,24 standalone,
2 original-host probes,4 native mapping smokes and24 rejected A processes.
Together with B24 and the separate12 ordinary controls this is138 measured processes.
The new ordinary archive independently pins107files. Two additional build setup
failures are preserved there: an invalid profile request and a completed compile
rejected by the initial vendor/reference artifact checker. Neither started a
measured parser child. A separate native observer
preflight failed because its Add-Type fixture was already loaded; it created no
native child. Its partial directory/error log are retained separately. Four
fresh-observer native6 edit/selection ×total/stages smokes each pass3mapping
proofs. They do not replace full native/IME/accessibility acceptance.

All original3028 raw references/23manifests, captured source/environment and
untracked root lock are preserved. New primary archives contain81 raw files
each. The auditor binds fixed inventories, Git source/recipe/lock/features,
ordered B run IDs, two independently fixed B raw-manifest hashes and frozen
producer files before issuing pair authority. Kernel readers bind process/run
identity, elapsed/lifetime/observer bounds and quantized CPU plausibility. Growth
relocation must be48-byte aligned and equal a subset of actual live capacities
with exactly the recorded move count; zero moves implies zero relocated bytes. It
re-extracts all original detailed counters with the unchanged captured extractors
and compares every value/duplicate, without rewriting captured row order.
Normal/detail mode markers require exactly one counter and one detail marker.

```powershell
pwsh -NoProfile -File docs/performance/2026-12-06-parser-copy-text-cpu/audit-evidence.ps1
```

For fresh experiments, use PowerShell7.3/.NET7+ and fresh owned output directories:

```powershell
$runRoot = Join-Path target ('parser-copy-' + [guid]::NewGuid().ToString('N'))
./scripts/build-phase8-edit-costs.ps1 -Directory (Join-Path $runRoot builds)
./scripts/profile-phase8-edit-costs.ps1 -Binary (Join-Path $runRoot builds/cpu.exe) -BuildManifest (Join-Path $runRoot builds/cpu-build.json) -Directory (Join-Path $runRoot cpu-probe) -Fixture mixed-1mb -Role total -Policy optimized -Measurement cpu -Samples 1 -Warmups 0 -Protocol 5
./scripts/build-phase8-parser-copy-kernels.ps1 -Directory (Join-Path $runRoot kernels)
./scripts/profile-phase8-parser-copy-kernels.ps1 -Binary (Join-Path $runRoot kernels/cpu.exe) -BuildManifest (Join-Path $runRoot kernels/cpu-build.json) -Directory (Join-Path $runRoot parse-probe) -Fixture mixed-1mb -Route parse -Policy optimized -Iterations 16
```

The builders require a committed clean source tree. Fresh captures use their own
producer/run identities; they cannot substitute into this canonical historical
pair. Executables are hashed and excluded from Git; no bit-identical rebuild is
claimed. The four new CI steps cover protocol regressions, acceptance models,
archive regressions and the canonical audit. Final-head job proof belongs in
the PR body so recording it does not change the tested commit.

## Remaining work

Remaining Phase8 work includes allocator-internal growth/copy CPU attribution
with a bounded memory policy, public metadata Strings/boxes and deep child Vecs,
normal1MB edit and10MB load regressions, scanner strings/final-sort buffers,
incremental/background preparation, viewport/layout caches, giant-line and full
native/IME/accessibility acceptance, then stack integration and the Phase9
library gate. This slice completes owned private short-text savings and the
requested checks; it does not declare Phase8 complete.
