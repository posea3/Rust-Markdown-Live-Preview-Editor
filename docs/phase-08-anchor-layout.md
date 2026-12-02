# Phase 8 Slice 15 — source anchors and layout/reservations

The proposed, unmerged stack now includes a matched Windows optimization for the remaining source-anchor, reservation and layout work. One frozen executable serves both policies. All 12 processes complete and the unchanged acceptance gate passes: 1 MB first-edit UI CPU median falls from **4,406.250 to 453.125 ms (89.7163%)**. This experiment retains Slice 14's display-line index in both policies; its results are separate from earlier producers and protocols.

The two requested [Slice 14 report corrections](phase-08-render-preparation.md) are also complete: the witness covers one geometry-loop visit per widget, and the four small-control medians are shown with their counter-granularity caveat.

## Measured changes and ownership

Baseline internal probes reproduced five costs: repeated reservation-vector freshness checks, linear reservation-offset conversion, reservation-to-widget searches, repeated display-string insertion, and repeated source flattening inside one reservation collection. The retained host changes are:

- An immutable `Arc<()>` reservation identity makes repeated freshness checks constant time. Equal normalized reservations retain their identity; restoring the existing frame's reservation values also restores its identity. Revision, selections and composition remain part of freshness checks.
- Ordered reservation offsets use binary lookup, preserving exact Before/After, inclusive inserted-line endpoints, duplicate-anchor and clamping behavior.
- A temporary widget index retains the original first eligible match for each source range. Selected anchors are validated before mutation, and a forward pass builds the display string once.
- One lazily flattened source string is borrowed by table/callout reservation consumers within their collection. The cache ends with that operation.

The normal policy is zero-sized. Baseline switches exist for tests/native profiling; normal builds use the measured candidate. A changed normalized reservation set can allocate an identity token, and overlay construction uses a temporary hash index and new display buffer. Source reuse retains one string for the collection's lifetime. No persistent source/geometry cache, public parser change, dependency, unsafe code, default SIMD change, release-recipe change or global tracing/tuning is introduced.

Literal and differential tests cover Unicode, empty/invalid anchors, overflow and atomic failure, duplicate ranges/first-match order, exact endpoint affinities, normalized equality and A→B→A reuse, stale revision/selection, preedit/commit, Undo, and source-loader call counts/lifetime.

## Complete matched first-edit experiment

Owned process lifetimes span 2026-12-03, 02:16:27–02:20:55 Asia/Seoul, on Windows 10.0.26200, Intel i5-3570 (4 logical processors), NVIDIA GTX 1060 3GB/DX12/Fifo, Rust 1.90. No builds or tests ran concurrently with capture. The [archive](performance/2026-12-03-anchor-layout/README.md) preserves all 132 raw files from all 12 fresh processes. There are no censored or replacement processes.

The fixed schedule has four 10 KB/100 KB total-role controls (3 samples and 1 edit warmup each), followed by two reversed blocks × total/stages × baseline/optimized at 1 MB (1 sample and no edit warmup). Startup rendering still precedes the first edit. Guards remain 90 seconds, 1.5 GB observed working set and 5 seconds of shutdown grace. All 20 primary samples, 4 edit warmups, 24 reset presents, 60 mapping proofs and 84 context records pass.

| Total-role block | Baseline wall ms | Optimized wall ms | Baseline UI CPU ms | Optimized UI CPU ms | UI CPU saved ms |
|---|---:|---:|---:|---:|---:|
|0|6,479.0023|472.2103|4,515.625|468.750|4,046.875|
|1 (optimized first)|6,117.8806|556.7222|4,296.875|437.500|3,859.375|

The gate requires all 12 processes to finish, both total-role pair savings to exceed 31.25 ms, and median total-role UI CPU reduction of at least 10%. Both pairs pass. Stage-role pairs are reported separately in [pairs.csv](performance/2026-12-03-anchor-layout/pairs.csv): each records 3,640.625→531.250 ms UI CPU. Stage probes add observer and helper overhead; the acceptance decision uses the total role.

Small-control sample medians, excluding edit warmups, follow their declared execution order in the [canonical comparison](performance/2026-12-03-anchor-layout/comparison.csv):

| Fixture | Policy | Wall ms | Reported UI CPU ms |
|---|---|---:|---:|
|10 KB|baseline|9.9915|15.625|
|10 KB|optimized|9.0774|0|
|100 KB|optimized|51.6075|31.250|
|100 KB|baseline|91.4503|78.125|

Short CPU scopes expose accounting granularity; 100 ns endpoint units do not imply 100 ns accuracy. Zero is not evidence of zero work. These controls do not establish precise small-document relative costs or a general speedup guarantee.

## Located internal costs

Selected inclusive scopes from stage pair 0, with per-frame repetitions aggregated:

| Scope | Baseline UI CPU ms | Optimized UI CPU ms |
|---|---:|---:|
|layout_refresh|1,453.125|453.125|
|live_refresh (inside layout_refresh)|1,390.625|390.625|
|overlay_build (inside live_refresh)|1,000.000|15.625|
|overlay_match (inside overlay_build)|812.500|15.625|
|overlay_splice (inside overlay_build)|187.500|0|
|reservation_collect|828.125|0|
|buffer_update|62.500|46.875|
|layout_shape|0|15.625|

Parent and child observations overlap and must not be added as exclusive CPU costs. Short child differences, including shaping, are subject to the counter allowance. Root direct-scope CPU plus measured boundary gaps reconciles each stage root exactly.

Deferred helper wall observations from the same pair are available in [preparation-comparison.csv](performance/2026-12-03-anchor-layout/preparation-comparison.csv):

| Helper | Calls baseline / optimized | Baseline wall ms | Optimized wall ms |
|---|---:|---:|---:|
|anchor_map|51,720 / 51,720|2,585.6678|41.5144|
|map_check (inside anchor_map)|51,720 / 51,720|1,594.9198|2.3689|
|map_endpoint (inside anchor_map)|51,720 / 51,720|40.8843|17.0169|
|map_reservation (inside anchor_map)|51,720 / 51,720|924.2395|5.0886|
|map_composition (inside anchor_map)|51,720 / 51,720|2.9982|2.0773|
|reservation_source|8,620 / 1|1,356.1618|0.2060|
|overlay_lookup|2 / 2|1,180.0234|2.6711|

Map-check and offset units remain 668,739,600 reservation entries **presented to the operations** in both policies; they are not measured element comparisons. Both policies retain 51,720 display-cursor conversions and 930,960 line-start comparisons. Baseline overlay lookup visits 417,968,715 widget candidates; optimized lookup records 68,960 index visits/lookups. Those overlay unit labels deliberately describe different operations.

Source flattening processes 8,620,008,620 logical text bytes in the baseline versus 1,000,001 in the optimized collection. This measures calls and text payload. Allocator request counts, capacities and retained-byte savings are not measured by these native probes. Optimized 1 MB observed process peaks are 309,166,080–316,645,376 bytes, compared with 303,828,992–304,885,760 for the baseline; this capture establishes no peak-memory saving or isolated attribution of the difference.

Helper wall includes scheduling effects and probe overhead. It is separate from enclosing UI CPU and cannot be added to it; map children are also inclusive within their map parent. Total mode emits zero work counters and disables these timers.

## Evidence contract and reproduction

Protocol 4 adds `anchor_layout=baseline|optimized` and requires `preparation=indexed`. Nested probes separate live refresh, overlay matching/splicing, display/buffer updates, caret/layout work and reservation collection/commit. Nine work groups are emitted after root end acknowledgement, with no per-widget pipe traffic. Map sub-timers run only inside their map parent. Graph, call/unit relationships and enclosing-wall bounds are checked.

The profiling witness captures actual source range/cursor/geometry once per widget in `widget_rectangles`. The other shared lookup consumers do not emit separate witness entries. After timed end acknowledgement, its reference uses legacy reservation freshness/offset mapping and a streaming LF cursor, while fresh expected display uses baseline overlay construction. Projection/caret rules and the shaped buffer remain shared. Source/display, caret/selections, viewport/scroll, reservation context and the final restored present are also checked.

The observer records the owned process's actual exit FILETIME after exit and rechecks creation identity. Audits preserve fractional capture timestamps and use actual creation/exit endpoints for lifetime CPU limits and non-overlap. Historical protocols 1/2/3 remain strict separate readers; their missing historical exit timestamps are not reconstructed.

Producer `0ea092b0f3d4c5be5a1bb53024facd495597f718` and binary SHA256 `DFD49D07A2B488ACC04C339F89B13E22AF7D03C97657CA950A3FA8AC426AAA5B` are bound by the frozen manifest, dependency lock and 332 producer-source pins. Validation separately pins 33 current tools and 132 raw files. Reanalysis regenerates 584 intervals, per-run summaries/work and aggregate comparisons, pairs, process observations and scope gaps. An executable or bit-identical rebuild is not published.

Use PowerShell 7.3/.NET 7+ and a complete Git history:

```powershell
& docs/performance/2026-12-03-anchor-layout/audit-evidence.ps1
& scripts/tests/phase8-native-anchor-layout.ps1
& scripts/tests/phase8-native-anchor-layout-evidence.ps1
& scripts/tests/phase8-native-anchor-layout-audit.ps1 -Evidence ./docs/performance/2026-12-03-anchor-layout
```

For a read-only source archive, copy the data and pass `-Directory <copy> -Repository <repo>`. The audit requires its own `.native-anchor-layout-archive` marker and safe fixed schedule destinations before invalidating any output. Strict source/tool/raw/lock/build/run/policy/graph/CPU/peer/guard checks precede publication; any late failure removes all derived successes. Guard-stopped processes remain ineligible for the gate. Recapture instructions are in the archive README.

## Validation and remaining work

Local producer validation passes 45 checks, including 342 default / 372 all-feature / 106 native tests (2/2/1 ignored), fmt/check/default and all-feature Clippy, vendor scalar 63 / SIMD 72 / allocation 1, public examples/docs and existing PowerShell compatibility/archive suites. New coverage has 37 portable protocol cases (40 with the actual native smoke), 12 acceptance models and 30 archive integrity cases. Both the synthetic and actual-archive 30-case runs pass. Four actual 10 KB development smokes cover both policies and both roles with 3 edits/restores and 7 proofs each. Final-head hosted CI is recorded in the PR.

Remaining measured work is concentrated in live refresh. In optimized stage pair 0, it still reports 390.625 ms UI CPU; projection is 109.375 ms, parse 93.750 ms, caret stops 46.875 ms, and buffer update elsewhere is 46.875 ms. These observations motivate separating rebuild frequency, invalidation and remaining parent/boundary costs before introducing further reuse. They do not establish a benefit from a new persistent cache.

Next Phase 8 work includes revision-safe background/incremental processing, block/projection reuse, viewport/layout caches, giant-line shaping and larger native workloads. Windows/macOS native, accessibility and Korean IME acceptance plus integration of the proposed PR stack remain. Internally driven insertion through `queue.present` return certifies neither OS keyboard/IME input, pixels, physical presentation, GPU execution nor exact scheduler/wait causes. This is one host/scenario's first-edit experiment, not a universal latency result. Phase 9 library/API hardening remains in the [roadmap](roadmap.md#phase-9---library-hardening--10-gate).
