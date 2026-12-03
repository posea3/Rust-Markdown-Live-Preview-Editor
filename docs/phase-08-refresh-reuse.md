# Phase 8 reservation-only live refresh reuse (Slice 16)

On one Windows host, the complete matched 1 MB first-edit experiment reduces total-role UI CPU median **468.750→242.1875 ms (48.33%)**. All 12 processes finish, both paired savings exceed 31.25 ms, and both stage pairs demonstrate the intended change: one fresh build plus one reservation rebuild becomes one fresh build plus one reservation reuse. The normal host retains the optimization. This follows [source-anchor/layout work](phase-08-anchor-layout.md); earlier producers and results remain separate.

The [raw archive and reproduction](performance/2026-12-03-refresh-reuse/README.md) bind producer `1ce52ac5fb1e312416548fd6cb5981fe9ce8cf11` and one executable SHA256 `B8A99C2657C1219410F909FC140F7D86CEAAE1FD1E3F645F1DF35BF6E54E7F08`. This is internally driven editing through present return, not OS keyboard/IME, pixel, GPU-execution or physical-presentation acceptance.

## Located duplication and retained change

`refresh_layout_with_widgets` first refreshes the live frame, synchronizes widgets and collects/commits their reservations, then refreshes layout again if reservations changed. Previously, a reservation-only cache miss called the whole frame builder again: parse, extension scan, block reconciliation, delimiters, projection and grapheme caret stops.

A separately preserved development diagnostic at producer `0fc425d` records two builds per 1 MB edit: first live refresh 187.500 ms UI CPU, second 203.125 ms. Each includes parse 46.875 ms, projection 62.500 ms and caret stops 31.250 ms. These inclusive diagnostic observations selected the candidate; they are not the matched experiment below.

The new path requires an existing valid Projected frame with identical document revision, complete SelectionSet and CompositionKey, and changed normalized reservations. It takes that frame by ownership, captures the old same-source reflow/display offset while the old overlay remains available, replaces reservations/key, reconstructs reservation/composition display overlays and computes the new offset. Projection and caret-stop storage remain owned by the same frame. Reconstruction errors leave no cached frame; a later fresh build can recover.

Revision changes, Undo/Redo, changed reveal selections and simultaneous composition changes use the full builder. Existing composition-only reuse remains separate. Equal normalized reservations and A→B→A before refresh retain existing unchanged behavior. The cache belongs to the existing one-session host; it is not transferable between independent sessions. Asset/viewport changes still update reservations, buffers and layout.

No parser tree, shared projection Arc, persistent geometry/source cache, public parser/core API, dependency, unsafe code, default SIMD, release recipe or global tracing/power/affinity setting is added. Display/overlay buffers and the reservation vector can still allocate. Native/test policy selection compiles to a zero-sized normal policy.

## Complete matched first-edit experiment

Owned lifetimes span **2026-12-03 12:19:15–12:22:29 Asia/Seoul** on Windows NT 10.0.26200, Intel i5-3570 (4 logical processors), NVIDIA GTX 1060 3 GB/DX12/Fifo and Rust 1.90. Capture is sequential with no concurrent builds/tests. All policies keep `preparation=indexed` and `anchor_layout=optimized`; only `refresh_reuse` changes.

The fixed schedule contains four 10 KB/100 KB total controls (3 samples/1 edit warmup), then two reversed blocks × total/stages × baseline/optimized at 1 MB (1 sample/0 edit warmups). Startup rendering still precedes the first edit. Guards remain 90 s, 1.5 GB observed working set and 5 s shutdown grace. All 20 primary samples, 4 edit warmups, 24 reset presents, 60 mapping proofs and 84 context records pass. There are no censored or replacement processes.

| Total-role block | Baseline wall ms | Optimized wall ms | Baseline UI CPU ms | Optimized UI CPU ms | UI CPU saved ms |
|---|---:|---:|---:|---:|---:|
|0|721.5235|389.6234|468.750|281.250|187.500|
|1 (optimized first)|490.8190|380.3900|468.750|203.125|265.625|

The fixed acceptance gate requires all 12 complete, both total-role savings > 31.25 ms and median UI CPU reduction ≥ 10%. In addition, each stage pair must have equal positive fresh-build counts and matching positive baseline reservation-rebuild/candidate reservation-reuse counts, with no opposite-policy or composition reuse. Both [path pairs](performance/2026-12-03-refresh-reuse/refresh-pairs.csv) record fresh 1/1 and reservation 1/1; both gates pass. These extra conditions can reject differing natural render activity even when timing improves.

Stage roles remain separate from the acceptance timing. Block 0 UI CPU is 546.875→218.750 ms, while **wall increases 851.5119→1,114.8093 ms**. Block 1 UI CPU is 500.000→328.125 ms and wall 835.9272→694.0695 ms. The optimized block 0 first live refresh records 539.1138 ms wall but 125 ms UI CPU. Counter residuals and probe overhead do not identify exact scheduling/wait causes; this capture does not establish uniformly lower wall latency.

## First and second refresh attribution

[refresh-breakdown.csv](performance/2026-12-03-refresh-reuse/refresh-breakdown.csv) derives each live-refresh ordinal within its measured root from the validated scope graph. Selected primary sample observations:

| Block | Policy | First refresh UI CPU ms | Second refresh wall ms | Second refresh UI CPU ms | Parse / projection / caret-stop scopes in second refresh |
|---|---|---:|---:|---:|---|
|0|baseline|156.250|230.5848|218.750|1 / 1 / 1|
|0|optimized|125.000|42.1420|0|0 / 0 / 0|
|1|optimized|156.250|19.1029|0|0 / 0 / 0|
|1|baseline|156.250|226.2842|171.875|1 / 1 / 1|

The second baseline refresh includes parse 62.500/projection 62.500/caret 31.250 ms UI CPU in block 0, and 46.875/46.875/31.250 ms in block 1. The candidate has no such scopes in the second refresh. Zero short CPU readings expose accounting granularity and do not mean zero overlay work.

Deferred branch helpers in [preparation-comparison.csv](performance/2026-12-03-refresh-reuse/preparation-comparison.csv) record baseline reservation-rebuild wall 230.5804/226.2800 ms versus candidate reservation-reuse wall 42.1388/19.0994 ms for blocks 0/1. Each sample still has one fresh build. Helper wall includes scheduling/probe effects and is inclusive within live refresh; do not add it to enclosing CPU or its children.

Small-control medians, excluding edit warmups, follow their declared order in [comparison.csv](performance/2026-12-03-refresh-reuse/comparison.csv):

| Fixture | Policy | Wall ms | Reported UI CPU ms |
|---|---|---:|---:|
|10 KB|baseline|9.2727|15.625|
|10 KB|optimized|7.2661|15.625|
|100 KB|optimized|30.0484|31.250|
|100 KB|baseline|48.1632|31.250|

100 ns endpoint units do not imply 100 ns accuracy. The 31.25 ms allowance and coarse short-scope readings prevent precise relative CPU claims for these small controls.

Observed optimized 1 MB process peaks are 315,129,856–315,633,664 bytes, versus 312,733,696–315,023,360 for the baseline. This establishes **no peak-memory saving**. Retaining projection/stops removes their second construction in the measured path; native allocation request counts, capacities and isolated retained-byte effects are not measured here.

## Evidence contract and validation

Protocol 5 binds `refresh_reuse=baseline|optimized` in hello/capture/observed metadata while fixing indexed preparation and optimized anchor layout. Fourteen ordered work rows retain the 11-column preparation.csv format: the original nine anchor groups followed by refresh_build, reservation_rebuild, reservation_reuse, composition_reuse and refresh_unchanged. Branch timers operate only within their active live-refresh/root parent. Total mode emits fourteen zero rows; diagnostics and fresh references follow timed end acknowledgement.

Branch call totals equal live-refresh scope count. Full-build calls equal every parser/scan/block/delimiter/projection/caret-stop count; full-build plus reservation/composition-reuse calls equal overlay count. Aggregate branch wall fits the enclosing live wall and encloses its direct child walls with 1 us allowance. The latter false acceptance was observed RED→GREEN. Formal protocol is bound to the hashed frozen-source handshake, including stripped 5→4 rejection. Historical 1/2/3/4 readers and raw evidence remain separate.

After timing, one fresh full-build baseline frame supplies expected display, widget ranges and source offsets throughout the geometry proof. It never uses reservation-only reuse. Observed reservations, production projection/caret rules and the shaped buffer remain shared, as in Slice 15. Cross-policy source/display/widget/context and before/reset checks remain mandatory. Actual process exit FILETIME, thread-creation bounds, observer spans, guards and safe fixed archive ownership retain the earlier contract.

The archive separately pins 338 producer sources, 40 current tools, 132 raw files, binary/recipe and dependency lock. Reanalysis regenerates 560 intervals, 20 refresh-breakdown rows, per-run summaries/work and aggregate comparisons/path pairs/process observations/scope gaps. An executable or bit-identical rebuild is not published. Use PowerShell 7.3/.NET 7+ and complete Git history; the archive README gives exact commands.

Local validation passes 12 Rust checks (default 346/all-feature 378/native 112 tests, 2/2/1 ignored), fmt/check/default+all-feature Clippy, vendor scalar 63/SIMD 72/allocation 1 and examples/docs, plus 34 CI-derived PowerShell checks. New coverage includes 29 portable protocol cases (33 with native smoke), 26 schedule/time/path/breakdown models and 41 synthetic archive integrity cases. Seventeen artifact/protocol models include genuine 1/2/3/4/5 sources. A CI-style in-process invocation passes 8 focused cases and exits 0. Existing historical archive/model suites and the shared numeric gate remain green. All 41 actual-archive adversarial cases also pass. Final review and exact final-head hosted CI are recorded in the PR.

## Remaining work

One fresh live build remains per edit. In optimized stage block 0, live refresh still reports 125 ms UI CPU, including parse 46.875, projection 31.250, caret stops 31.250 and extension scan 15.625 ms. These are inclusive/quantized scopes, not exclusive costs. Widget geometry elsewhere reports 31.250 ms; buffer update, layout shaping and table specs each report 15.625 ms. Their wall values also include non-CPU/probe effects.

Next measure the remaining fresh-build invalidation and source/projection preparation before introducing revision-safe block/incremental/background reuse. Viewport/layout caching, giant-line shaping, larger and different native workloads, Windows/macOS accessibility/Korean IME acceptance and integration of the proposed PR stack remain. Phase 9 library/API hardening is still a separate [roadmap gate](roadmap.md#phase-9---library-hardening--10-gate). The single-host first-edit result is not a universal latency or memory claim.
