# Phase8 parser initialization and owned-tree storage costs

This proposed, unmerged Slice21 follows [PR39's group/parse/scan work](phase-08-group-parse-scan-costs.md).
Both matched1MB allocation total pairs reduce allocation+reallocation requests
by4.7482% and requested bytes by7.2937%. Ordinary total CPU median remains
171.875ms. CPU speedup is unestablished; the second CPU pair increases31.25ms,
exactly the declared non-regression limit. Five of six separate normal parse-wall
observations also increase. These costs are retained alongside the savings.

## Actual-host matched result

| 1MB edit | PR39 baseline | Candidate |
|---|---:|---:|
| Allocation requests, either total pair |272,102|259,182|
| Requested bytes, either total pair |94,770,267|87,858,027|
| Ordinary total CPU pair0 |187.500ms|156.250ms|
| Ordinary total CPU pair1 |156.250ms|187.500ms|
| Ordinary total CPU median |171.875ms|171.875ms|
| Ordinary total wall pair0 |175.1545ms|176.3550ms|
| Ordinary total wall pair1 |171.9146ms|174.9963ms|
| Ordinary total observed peak pair0 |92,004,352bytes|90,353,664bytes|
| Ordinary total observed peak pair1 |92,033,024bytes|90,656,768bytes|

The fixed acceptance rule requires requests AND bytes to decrease in both
allocation total pairs, all declared retained budgets to not increase, and each
and median ordinary total CPU increase<=31.25ms. Speedup additionally requires
both savings strictly>31.25ms and median reduction>=10%. The measured verdict is
**optimization_accepted=true /cpu_speedup_claim=false**. Allocation-counter CPU
and wall values belong to their own featured experiments. Windows process CPU
is quantized; CPU can exceed a short measured work-wall interval. Inclusive
scopes are not summed as exclusive work.

## Selection from measured allocation sources

Instrumentation-only producer`6f24fc822fe169fb592043058bd9951e0ab0b279`
keeps the PR39 parser algorithm. Four actual-host staged probes and six-fixture
normal/detail runs were frozen before implementation. Edited1MB initialization
has275,841 first-pass nodes, including the dummy root, in524,288slots of48bytes.
These are distinct from198,261 final builder nodes /284,460 events.

| Edited1MB detailed allocation category | Before requests | After requests | Requested bytes before→after |
|---|---:|---:|---:|
| Constructor tree nodes |13|24|25,165,824→18,874,368|
| Whole constructor |4,349|4,360|25,593,560→19,302,104|
| Builder child vectors |99,145|86,214|12,041,712→11,420,928|
| Builder metadata payload |17,240|17,240|1,517,120→1,517,120|
| Metadata strings |8,620|8,620|34,480→34,480|
| Builder stack |2|2|224→224|

The constructor adds a midpoint between each pair of power-of-two capacities.
At this fixture its capacity becomes393,216slots, reducing requested tree bytes by25%.
Every growth target is bounded by the old power-of-two ceiling; the initial128
reservation remains unchanged. This adds11constructor reallocations and can add
copy work. Requested bytes do not measure bytes copied or physical allocator
bucket sizes.

The builder holds up to four pending children in fixed scratch for the first
eight open depths. Small finished lists allocate their exact length once;
spilled lists use the existing geometric Vec growth. Deep frames use the
original child path. The existing56-byte OpenNode Vec and48-byte SyntaxNode
remain unchanged; tests bound added stack scratch to4KiB. Child-vector allocation
calls remain86,201, while reallocations fall12,944→13. Constructor growth adds11
requests, giving the net12,920-request reduction. Constructor6,291,456bytes plus
child-vector620,784bytes explain the entire6,912,240-byte total saving.

Owned metadata remains the existing public representation with const access,
value/Debug/Clone behavior and independent parser references. The17,240 payload
boxes occupy88requested bytes each. Fenced info and link destinations each need
4,310 owned String conversions; boxed display math transfers with zero conversion
allocations. Sharing/interning would require a broader API/layout study. Those
allocations remain explicitly open rather than being attributed to child storage.

## Separate standalone load/edit and process observations

Each entry is one sample, zero warmups, from frozen normal standalone binaries
with no layout. Detailed per-operation allocation snapshots are separate builds
and are not timing evidence for these rows.

| Normal fixture | Load parse ms before→after | Edit parse ms before→after | Process peak bytes before→after |
|---|---:|---:|---:|
| Mixed10KB |0.8836→0.9599|0.7164→0.7641|6,103,040→6,123,520|
| Mixed100KB |5.4356→6.9291|5.3418→6.4860|9,699,328→10,166,272|
| Mixed1MB |54.8451→78.3664|53.5059→61.5714|44,412,928→43,868,160|
| Mixed10MB |574.7585→574.9274|544.4749→565.5148|376,152,064→369,684,480|
| Unicode single line |2.7647→2.6016|2.6982→2.5013|25,968,640→25,985,024|
| Metadata dense |143.6517→144.8627|134.5878→141.7628|90,456,064→90,480,640|

Five normal load observations also worsen, including1MB+23.5213ms. Four normal
process peaks rise:10KB+20,480bytes,100KB+466,944bytes, single-line+16,384bytes
and metadata-dense+24,576bytes. These process peaks cover the whole standalone
process, not just parsing or an individual phase.

The following detailed builds enable per-operation allocation snapshots. Their
timings and peaks are retained for disclosure; their timings cannot establish
ordinary CPU performance. All six detailed edit parse walls rise.

| Profiled fixture | Load parse ms before→after | Edit parse ms before→after | Process peak bytes before→after |
|---|---:|---:|---:|
| Mixed10KB |458.6334→526.9761|144.8251→175.0631|6,103,040→6,156,288|
| Mixed100KB |532.4403→525.8836|171.2946→184.0958|9,719,808→10,199,040|
| Mixed1MB |618.6428→592.3219|237.4523→244.9316|44,425,216→43,778,048|
| Mixed10MB |1118.4154→1072.8280|862.1024→902.8383|376,135,680→369,700,864|
| Unicode single line |337.1660→374.4546|108.3189→113.5863|25,989,120→25,972,736|
| Metadata dense |431.3723→432.8713|294.7905→298.1693|90,669,056→90,546,176|

The [192-row standalone comparison](performance/2026-12-06-parser-storage-standalone.csv)
pairs every archived load/edit stage wall and all12 process peaks, separately
for normal and detailed builds;101 deltas are positive. Its values and complete
membership are checked against the original collector tables by the canonical
audit. It complements the matched-host table rather than combining experiments.

Five normal edit observations worsen, including1MB+8.0655ms and10MB+21.0399ms. These single
observations do not estimate uncertainty or establish a kernel speedup. Actual
host CPU pair1 also worsens31.25ms, while both total walls worsen. The
[159-row positive-delta table](performance/2026-12-06-parser-storage-regressions.csv)
retains every increase in matched control and1MB sample/warmup stage CPU/wall,
requests/bytes and root peaks/retained capacities. Original tables retain all
values. The improvement is allocation requests/capacity, with measured timing
tradeoffs and bounded extra stack scratch.

## Evidence and reproduction

Matched producer`8e7f0f8e41d099925bdba2b75d135c9a0bf1ec76` contains an exact
legacy parser-storage path. Protocol4 keeps PR39 inline groups and compact scan
output in both policies; only parser storage differs. Its37-field ROW,
26-field PROOF and44-column stage export preserve the V3 graph. Protocol1/2/3
and native6 retain their meanings. The auditor requires the exact PR39 baseline
request/byte budgets in all12 individual allocation baseline edit occurrences,
including both distinct warmups, before aggregation and publishing
one atomic pair authority. Group/scan work and retained proofs must agree across
the two parser policies. Every sample and warmup is checked before aggregation.

Two complete12-process CPU/allocation schedules use10KB/100KB3sample/1warmup
controls and reversed1MB total/stages1sample/0warmup blocks. Guards remain
90s/1.5GB/5s; no process was dropped or replaced. The primary archives retain162
raw files. The [diagnostic archive](performance/2026-12-06-parser-storage-diagnostics)
retains36 attempts /261 pinned files: eight windowless probes,24 standalone
normal/detail processes across six fixtures, and four native edit/selection ×
total/stages smokes with12 mapping proofs. All60 measured processes completed.
Frozen executable hashes identify the actual binaries; executable payloads are
not committed and no bit-identical independent rebuild is claimed.

Raw bytes, source/build/recipe/lock pins and every original collector output are
preserved. Existing source/trace references remain unchanged. The diagnostics
auditor recomputes constructor/builder/ownership/storage tables from raw logs,
validates capacity/request models and checks syntax/scan/projection/caret
semantics across all six fixtures, both producers and both build modes.
Legacy ownership frame enumeration can reorder rows; headers, every complete
row and duplicate counts are compared while original byte order is preserved.

PowerShell7.3/.NET7+ and full Git history are required:

```powershell
pwsh -NoProfile -File docs/performance/2026-12-06-parser-storage-cpu/audit-evidence.ps1
```

Fresh current-producer captures require a clean committed checkout and matching
frozen manifests. Explicitly select Protocol4:

```powershell
$ErrorActionPreference = 'Stop'
$runRoot = Join-Path target ('parser-storage-' + [guid]::NewGuid().ToString('N'))
./scripts/build-phase8-edit-costs.ps1 -Directory (Join-Path $runRoot frozen)
. ./scripts/phase8-edit-costs-evidence.ps1
foreach ($kind in 'cpu', 'allocation') {
    foreach ($s in @(Get-Phase8EditCostSchedule)) {
        ./scripts/profile-phase8-edit-costs.ps1 `
            -Binary (Join-Path $runRoot "frozen/$kind.exe") `
            -BuildManifest (Join-Path $runRoot "frozen/$kind-build.json") `
            -Directory (Join-Path $runRoot "$kind/$($s.cohort)") `
            -Fixture $s.fixture -Role $s.role -Policy $s.policy -Measurement $kind `
            -Samples $s.samples -Warmups $s.warmups -Protocol 4
    }
}
```

The canonical audit additionally binds both matched sides to the eight frozen
candidate build/environment files and all24 ordered cohort/run IDs in the
independently pinned primary capture log. General Protocol4 comparisons remain
available for fresh captures. The diagnostic builder binds Cargo's working
directory and explicit manifest to its own repository and restores the caller's
location on success or failure.

The original two source revisions, diagnostic build recipes, capture commands,
logs and inventories are retained in the archive. Use their pinned lock and
separate normal/detail binaries when reproducing that exact historical study.
The deferred ExpectedSpeedup diagnostic now prints its actual expected boolean;
both true/false cases were exercised through the existing verdict behavior.

## Remaining work

Constructor reallocations/copy cost and the observed normal parse-wall increases
need a separate CPU-focused slice. Metadata payload boxes, required owned
strings, deeper-frame child vectors and other parser storage still allocate.
Incremental/background preparation, revision/block reuse, viewport/layout caches,
giant-line shaping, native presentation/physical IME/accessibility acceptance,
stack integration and the Phase9 gate remain open. This slice establishes
allocation savings for the declared workload and preserves all timing costs.
