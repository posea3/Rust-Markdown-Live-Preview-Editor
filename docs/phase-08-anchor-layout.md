# Phase 8 Slice 15 — source anchors and layout/reservations

The proposed, unmerged stack now includes a matched Windows optimization for the remaining source-anchor, reservation and layout work. One frozen executable with a corrected independent reference serves both policies. All 12 processes complete and the unchanged acceptance gate passes: 1 MB first-edit UI CPU median falls from **4,257.8125 to 492.1875 ms (88.4404%)**. This experiment retains Slice 14's display-line index in both policies; its results are separate from earlier producers and protocols.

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

Owned process lifetimes span 2026-12-03, 03:35:41–03:39:56 Asia/Seoul, on Windows NT 10.0.26200, Intel i5-3570 (4 logical processors), NVIDIA GTX 1060 3GB/DX12/Fifo, Rust 1.90. No builds or tests ran concurrently with capture. The [corrected-reference archive](performance/2026-12-03-anchor-layout-corrected/README.md) preserves all 132 raw files from all 12 fresh processes. There are no censored or replacement processes within this full experiment. The first full experiment is preserved separately below.

The fixed schedule has four 10 KB/100 KB total-role controls (3 samples and 1 edit warmup each), followed by two reversed blocks × total/stages × baseline/optimized at 1 MB (1 sample and no edit warmup). Startup rendering still precedes the first edit. Guards remain 90 seconds, 1.5 GB observed working set and 5 seconds of shutdown grace. All 20 primary samples, 4 edit warmups, 24 reset presents, 60 mapping proofs and 84 context records pass.

| Total-role block | Baseline wall ms | Optimized wall ms | Baseline UI CPU ms | Optimized UI CPU ms | UI CPU saved ms |
|---|---:|---:|---:|---:|---:|
|0|5,635.0967|768.7945|4,359.375|468.750|3,890.625|
|1 (optimized first)|6,006.1054|736.9812|4,156.250|515.625|3,640.625|

The gate requires all 12 processes to finish, both total-role pair savings to exceed 31.25 ms, and median total-role UI CPU reduction of at least 10%. Both pairs pass. Stage-role pairs are reported separately in [pairs.csv](performance/2026-12-03-anchor-layout-corrected/pairs.csv): block 0 records 3,562.500→468.750 ms UI CPU, and block 1 records 3,468.750→562.500 ms. Stage probes add observer and helper overhead; the acceptance decision uses the total role.

Small-control sample medians, excluding edit warmups, follow their declared execution order in the [canonical comparison](performance/2026-12-03-anchor-layout-corrected/comparison.csv):

| Fixture | Policy | Wall ms | Reported UI CPU ms |
|---|---|---:|---:|
|10 KB|baseline|10.0409|15.625|
|10 KB|optimized|8.9553|0|
|100 KB|optimized|47.9693|46.875|
|100 KB|baseline|78.6528|78.125|

Short CPU scopes expose accounting granularity; 100 ns endpoint units do not imply 100 ns accuracy. Zero is not evidence of zero work. These controls do not establish precise small-document relative costs or a general speedup guarantee.

## Located internal costs

Selected inclusive scopes from stage pair 0, with per-frame repetitions aggregated:

| Scope | Baseline UI CPU ms | Optimized UI CPU ms |
|---|---:|---:|
|layout_refresh|1,375.000|406.250|
|live_refresh (inside layout_refresh)|1,328.125|359.375|
|overlay_build (inside live_refresh)|921.875|0|
|overlay_match (inside overlay_build)|765.625|0|
|overlay_splice (inside overlay_build)|156.250|0|
|reservation_collect|812.500|0|
|buffer_update|31.250|46.875|
|layout_shape|0|0|

Parent and child observations overlap and must not be added as exclusive CPU costs. Short child differences, including shaping, are subject to the counter allowance. Root direct-scope CPU plus measured boundary gaps reconciles each stage root exactly.

Deferred helper wall observations from the same pair are available in [preparation-comparison.csv](performance/2026-12-03-anchor-layout-corrected/preparation-comparison.csv):

| Helper | Calls baseline / optimized | Baseline wall ms | Optimized wall ms |
|---|---:|---:|---:|
|anchor_map|51,720 / 51,720|1,877.4199|40.7622|
|map_check (inside anchor_map)|51,720 / 51,720|1,114.8936|2.5166|
|map_endpoint (inside anchor_map)|51,720 / 51,720|32.6814|16.4925|
|map_reservation (inside anchor_map)|51,720 / 51,720|707.2163|5.0754|
|map_composition (inside anchor_map)|51,720 / 51,720|2.4337|2.0640|
|reservation_source|8,620 / 1|817.2249|0.1818|
|overlay_lookup|2 / 2|926.5163|2.5035|

Map-check and offset units remain 668,739,600 reservation entries **presented to the operations** in both policies; they are not measured element comparisons. Both policies retain 51,720 display-cursor conversions and 930,960 line-start comparisons. Baseline overlay lookup visits 417,968,715 widget candidates; optimized lookup records 68,960 index visits/lookups. Those overlay unit labels deliberately describe different operations.

Source flattening processes 8,620,008,620 logical text bytes in the baseline versus 1,000,001 in the optimized collection. This measures calls and text payload. Allocator request counts, capacities and retained-byte savings are not measured by these native probes. Optimized 1 MB observed process peaks are 316,788,736–317,730,816 bytes, compared with 300,519,424–304,865,280 for the baseline; this capture establishes no peak-memory saving or isolated attribution of the difference.

Helper wall includes scheduling effects and probe overhead. It is separate from enclosing UI CPU and cannot be added to it; map children are also inclusive within their map parent. Total mode emits zero work counters and disables these timers.

## Evidence contract and reproduction

Protocol 4 adds `anchor_layout=baseline|optimized` and requires `preparation=indexed`. Nested probes separate live refresh, overlay matching/splicing, display/buffer updates, caret/layout work and reservation collection/commit. Nine work groups are emitted after root end acknowledgement, with no per-widget pipe traffic. Map sub-timers run only inside their map parent. Graph, call/unit relationships and enclosing-wall bounds are checked.

The profiling witness captures actual source range/cursor/geometry once per widget in `widget_rectangles`. The other shared lookup consumers do not emit separate witness entries. After timed end acknowledgement, one fresh baseline frame remains alive for expected display, widget ranges and legacy source-offset mapping; a streaming LF cursor supplies reference cursors. It never reads the candidate overlay. Observed reservation values, production projection/caret rules and the shaped buffer remain shared. Cross-policy reservation context, source/display, caret/selections, viewport/scroll and the final restored present are also checked.

The observer records the owned process's actual exit FILETIME after exit and rechecks creation identity. Audits preserve fractional capture timestamps and check UI-thread creation before that exit. The first-to-last observer span must fit observer elapsed time and both process/thread-creation-to-process-exit envelopes with a documented 31.25 ms cross-clock allowance. The UI-thread envelope uses process exit conservatively; its own exit timestamp is not recorded. Formal protocol compatibility is bound to the hashed frozen-source handshake, so stripping protocol-4-only fields cannot obtain formal protocol 3 certification. Historical protocols 1/2/3 remain separate; their missing historical exit timestamps are not reconstructed.

Producer `2a31359e8a0ed84f75f9081c5ef020d73a60d22a` and binary SHA256 `C4F7D3FB38DC58C608561D4367BEAA615A9F29BA4643D544F0D9A5133212DF7E` are bound by the frozen manifest, dependency lock and 332 producer-source pins. Validation separately pins 33 current tools and 132 raw files. Reanalysis regenerates 584 intervals, per-run summaries/work and aggregate comparisons, pairs, process observations and scope gaps. An executable or bit-identical rebuild is not published.

Use PowerShell 7.3/.NET 7+ and a complete Git history:

```powershell
& docs/performance/2026-12-03-anchor-layout/audit-evidence.ps1 -Directory ./docs/performance/2026-12-03-anchor-layout-corrected
& scripts/tests/phase8-native-anchor-layout.ps1
& scripts/tests/phase8-native-anchor-layout-evidence.ps1
& scripts/tests/phase8-native-anchor-layout-audit.ps1 -Evidence ./docs/performance/2026-12-03-anchor-layout
```

For a read-only source archive, copy the data and pass `-Directory <copy> -Repository <repo>` to the common auditor in the first experiment's directory. The audit requires its own `.native-anchor-layout-archive` marker and safe fixed schedule destinations before invalidating any output. Strict source/tool/raw/lock/build/run/policy/graph/CPU/peer/guard checks precede publication; any late failure removes all derived successes. Guard-stopped processes remain ineligible for the gate. The first positive archive regression consumes a verbatim copy, including original tool pins and ownership, so invalid input cannot be silently repaired. Recapture instructions are in the archive README.

## Preserved first experiment and review fixes

The [first full experiment](performance/2026-12-03-anchor-layout/README.md) remains intact at producer `0ea092b`: all 12 processes complete, and its numerical gate records 4,406.250→453.125 ms UI CPU (89.7163%). Its fresh expected-display frame was dropped before legacy geometry-offset lookup, which then shared the candidate overlay. Equal display bytes can conceal different anchor mappings. Cross-policy widget hashes are independently equal for the captured fixtures, supporting those observed results, but that per-run overlay reference is weaker. The new producer keeps the fresh frame through display and geometry proof and repeats every cohort. No selective replacement, guard extension or producer/role pooling occurs; all 264 raw files remain across the two experiments.

One fresh final review found five Important certification/reference issues and no Critical, Minor or declined judgments. Each was reproduced RED→GREEN: impossible thread/observer lifetimes, omitted successful mapping work, stripped protocol downgrade, equal-display/different-anchor reference coupling, and a CI helper repairing stale tool pins/missing ownership. The normal optimization algorithms remain the measured candidates; the fixes strengthen their evidence. The corrected full experiment above supplies the primary result.

## Validation and remaining work

Local final-fix validation passes 47 named checks, including 342 default / 373 all-feature / 107 native tests (2/2/1 ignored), fmt/check/default and all-feature Clippy, vendor scalar 63 / SIMD 72 / allocation 1, public examples/docs and existing PowerShell compatibility/archive suites. Shared-source regression copies and direct reanalysis run with a barrier. New coverage has 45 portable protocol cases (48 with native smoke), 12 acceptance models, 12 source/protocol provenance models, 36 older wire-model cases and 37 archive integrity cases. Both first and corrected full archives pass all 37 hardened integrity cases. Four earlier actual 10 KB smokes cover both policies/roles; the corrected producer's 3-edit baseline stage smoke and all 48 protocol cases also pass. Final-head hosted CI is recorded in the PR.

Remaining measured work is concentrated in live refresh. In optimized stage pair 0, it still reports 359.375 ms UI CPU; projection is 125.000 ms, parse 93.750 ms, caret stops 46.875 ms, and buffer update elsewhere is 46.875 ms. One edited root still contains two parse/projection/caret-stop rebuilds. Next measure whether reservation-only refresh can reuse the same source/projection work while preserving revision, selection, composition and asset invalidation. These observations do not establish a benefit from a new persistent cache.

Next Phase 8 work includes revision-safe background/incremental processing, block/projection reuse, viewport/layout caches, giant-line shaping and larger native workloads. Windows/macOS native, accessibility and Korean IME acceptance plus integration of the proposed PR stack remain. Internally driven insertion through `queue.present` return certifies neither OS keyboard/IME input, pixels, physical presentation, GPU execution nor exact scheduler/wait causes. This is one host/scenario's first-edit experiment, not a universal latency result. Phase 9 library/API hardening remains in the [roadmap](roadmap.md#phase-9---library-hardening--10-gate).
