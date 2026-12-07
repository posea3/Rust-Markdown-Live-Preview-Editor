# Phase 8 reservation-only live refresh reuse (Slice 16)

The corrected complete Windows 1 MB first-edit experiment reduces total-role UI CPU median **492.1875→265.625 ms (46.03%)**. All 12 processes finish, both paired savings exceed 31.25 ms, and both stage pairs replace a second parse/projection/caret-stop build with reservation-only reuse. The normal host retains the optimization. This follows [source-anchor/layout work](phase-08-anchor-layout.md) in the proposed, unmerged PR stack.

The [corrected raw archive](performance/2026-12-03-refresh-reuse-corrected/README.md) binds producer `ec8e0672211188d80aa46cc0a56ef16fce1a37b0` and executable SHA256 `49ED1E8EC952F826C875D3009E81D11D1F52BA3C46D5DD19D5F647B15F45AE68`. It repeats the entire schedule after a composition-error invalidation fix. The [first complete experiment](performance/2026-12-03-refresh-reuse/README.md) remains separate; no process is selectively replaced and no producers or roles are pooled. This is internally driven editing through present return, not OS keyboard/IME, pixel, GPU-execution or physical-presentation acceptance.

## Located duplication and retained change

`refresh_layout_with_widgets` refreshes the live frame, synchronizes widgets, collects/commits their reservations, then refreshes layout again if reservations changed. Previously a reservation-only cache miss rebuilt parse, extension scan, blocks, delimiters, projection and grapheme caret stops.

A development diagnostic at producer `0fc425d` observed two builds per 1 MB edit: first live refresh 187.500 ms UI CPU, second 203.125 ms. Each included parse 46.875 ms, projection 62.500 ms and caret stops 31.250 ms. Only these observations are retained here; its raw files were temporary task artifacts and were removed during cleanup. They selected the candidate and are separate from the tracked matched experiments below.

The new path requires an existing valid Projected frame with identical document revision, complete SelectionSet and CompositionKey, and changed normalized reservations. It takes the frame by ownership, captures the old same-source reflow/display offset while the old overlay remains available, replaces reservations/key, reconstructs reservation/composition overlays and computes the new offset. Projection and caret-stop storage stay owned by that frame. Reconstruction errors leave no cached frame; a fresh build can recover.

Revision changes, Undo/Redo, changed reveal selections and simultaneous composition changes use the full builder. Existing composition-only reuse stays separate. Equal normalized reservations and A→B→A before refresh retain unchanged behavior. The cache belongs to one existing session owner. Asset/viewport changes still update reservations, buffers and layout.

No shared projection Arc, retained parser tree, persistent geometry/source cache, public parser/core API, dependency, unsafe code, default SIMD, release recipe or global tracing/power/affinity change is added. Display/overlay buffers and the reservation vector can still allocate. The normal refresh policy is zero-sized.

## Corrected complete matched experiment

Owned lifetimes span **2026-12-03 13:53:05–13:56:07 Asia/Seoul** on Windows NT 10.0.26200, Intel i5-3570 (4 logical processors), NVIDIA GTX 1060 3 GB/DX12/Fifo and Rust 1.90. Capture is sequential with no concurrent builds/tests. Both policies keep `preparation=indexed` and `anchor_layout=optimized`; only `refresh_reuse` changes.

The fixed schedule has four 10 KB/100 KB total controls (3 samples/1 edit warmup), followed by two reversed blocks × total/stages × baseline/optimized at 1 MB (1 sample/0 edit warmups). Startup rendering precedes the first edit. Guards remain 90 s, 1.5 GB observed working set and 5 s shutdown grace. All 20 primary samples, 4 edit warmups, 24 reset presents, 60 mapping proofs and 84 context records pass. There are no censored or replacement processes.

| Total-role block | Baseline wall ms | Optimized wall ms | Baseline UI CPU ms | Optimized UI CPU ms | UI CPU saved ms |
|---|---:|---:|---:|---:|---:|
| 0 | 790.8823 | 335.7208 | 531.250 | 265.625 | 265.625 |
| 1 (optimized first) | 465.5950 | 372.1968 | 453.125 | 265.625 | 187.500 |

The fixed gate requires all 12 complete, both total-role savings > 31.25 ms and median UI CPU reduction ≥ 10%. Each stage pair must additionally show equal positive fresh-build counts and matching positive baseline reservation-rebuild/candidate reservation-reuse counts, with no opposite-policy or composition reuse. Both [path pairs](performance/2026-12-03-refresh-reuse-corrected/refresh-pairs.csv) record fresh 1/1 and reservation 1/1. Differing natural render activity can reject a timing improvement under this stricter path gate.

Stage roles remain separate from acceptance timing. Block 0 UI CPU is 468.750→343.750 ms and wall 832.4061→762.4955 ms. Block 1 UI CPU is 421.875→234.375 ms, while **wall increases 980.6811→1,206.4156 ms**. Its optimized first live refresh records 376.1249 ms wall and 125 ms UI CPU. Counter residuals and probe overhead do not establish exact scheduling/wait causes. The result does not establish uniformly lower wall latency.

## First and second refresh attribution

[refresh-breakdown.csv](performance/2026-12-03-refresh-reuse-corrected/refresh-breakdown.csv) derives live-refresh ordinals within each measured root from the validated scope graph. Primary sample observations:

| Block | Policy | First refresh UI CPU ms | Second refresh wall ms | Second refresh UI CPU ms | Parse / projection / caret-stop scopes in second refresh |
|---|---|---:|---:|---:|---|
| 0 | baseline | 156.250 | 230.4044 | 140.625 | 1 / 1 / 1 |
| 0 | optimized | 187.500 | 20.3848 | 0 | 0 / 0 / 0 |
| 1 | optimized | 125.000 | 32.2379 | 0 | 0 / 0 / 0 |
| 1 | baseline | 140.625 | 250.3959 | 156.250 | 1 / 1 / 1 |

Each second baseline refresh includes parse 46.875/projection 46.875/caret-stop 15.625 ms UI CPU. The optimized second refresh has no such scopes. Zero short CPU readings expose accounting granularity and do not mean zero overlay work.

Deferred helpers in [preparation-comparison.csv](performance/2026-12-03-refresh-reuse-corrected/preparation-comparison.csv) record baseline reservation-rebuild wall 230.3995/250.3915 ms versus optimized reservation-reuse 20.3809/32.2344 ms for blocks 0/1. Every sample still has one fresh build. Helper wall includes scheduling/probe effects and is inclusive within live refresh; do not add it to enclosing CPU or children.

Small-control medians, excluding edit warmups, follow their declared order in [comparison.csv](performance/2026-12-03-refresh-reuse-corrected/comparison.csv):

| Fixture | Policy | Wall ms | Reported UI CPU ms |
|---|---|---:|---:|
| 10 KB | baseline | 9.3051 | 15.625 |
| 10 KB | optimized | 6.4485 | 15.625 |
| 100 KB | optimized | 31.0962 | 31.250 |
| 100 KB | baseline | 54.5130 | 46.875 |

100 ns endpoint units do not imply 100 ns accuracy. The 31.25 ms allowance and coarse short-scope readings prevent precise relative CPU claims for these controls.

Observed optimized 1 MB process peaks are 309,813,248–314,724,352 bytes, versus 310,300,672–317,677,568 for baseline. One total-role pair has a higher optimized peak. These observations do not establish a general peak-memory saving or isolate allocator requests, capacities or retained-byte effects.

## Review fixes and separately retained first experiment

One fresh whole-branch review identified three Important issues, all addressed in one test-first fix pass:

- Git text conversion changed captured bytes. Archive-wide `-text` rules and restaging of the original bytes preserve both archives. Raw/source/environment pins were retained. Forced Git conversion tests and actual committed-byte checks cover both `core.autocrlf=false` and `true`.
- Summing all five branch walls could let an impossible reuse duration cancel a short build in a different parent. A regression first demonstrated acceptance of swapped timers from the actual first experiment. The reader now bounds full-build, overlay-only and childless classes separately by their parent and direct-child walls/call counts, while retaining aggregate checks and retry/startup positives.
- A composition-only reconstruction error could leave a partial display with the old key. The cache is now cleared on error. A regression covers failure, stale queries, return to the old preedit key, a fresh full-build result and subsequent unchanged reuse under both refresh policies.

The runtime error fix changed the executable, so the corrected experiment repeats all 12 processes under a new committed producer. The first experiment remains at producer `1ce52ac5fb1e312416548fd6cb5981fe9ce8cf11`, binary `B8A99C2657C1219410F909FC140F7D86CEAAE1FD1E3F645F1DF35BF6E54E7F08`, with UI CPU median 468.750→242.1875 ms (48.33%). Its block-0 stage wall regression 851.5119→1,114.8093 ms and higher observed optimized peaks remain reported in its archive. The stronger reader accepts its unmodified raw records; the two experiments are never pooled.

## Evidence contract and validation

Protocol 5 binds `refresh_reuse=baseline|optimized` in hello/capture/observed metadata while fixing indexed preparation and optimized anchors. Fourteen ordered rows retain the 11-column preparation.csv format: the original nine anchor groups followed by refresh_build, reservation_rebuild, reservation_reuse, composition_reuse and refresh_unchanged. Timers stay within their active live-refresh/root parent. Total mode emits fourteen zero rows; fresh references and diagnostics follow root-end acknowledgement.

Branch call totals equal live-refresh counts. Full-build calls equal each parser/scan/block/delimiter/projection/caret-stop count; full-build plus reservation/composition-reuse calls equal overlay count. Aggregate and separate structural-class helper walls fit their parents and enclose direct children with 1 µs allowance. Formal protocol is bound to the frozen-source handshake, including stripped 5→4 rejection. Historical 1/2/3/4 readers and raw evidence stay distinct.

After timing, one fresh full-build baseline frame remains alive through expected display, widget-range and source-offset proof. It never invokes reservation reuse. Observed reservations, production projection/caret rules and the shaped buffer are shared, as in Slice 15. Cross-policy source/display/widget/context and before/reset checks remain mandatory. Actual exit FILETIME, thread-creation bounds, observer spans, guards and safe fixed archive ownership retain the earlier contract.

Each archive separately pins 338 producer sources, 40 current tools, 132 raw files, binary/recipe and dependency lock. Reanalysis regenerates 560 intervals and 20 refresh-breakdown rows, plus summaries/work, comparisons, path pairs, process observations and scope gaps. No executable or bit-identical rebuild claim is published. Reproduction requires PowerShell 7.3/.NET 7+ and complete Git history.

The post-review whole suite passes 12 Rust checks (default 347/all-feature 379/native 113 tests, 2/2/1 ignored), fmt/check/default+all-feature Clippy, vendor scalar 63/SIMD 72/allocation 1 and examples/docs, plus 34 CI-derived PowerShell checks. New coverage includes 37 portable protocol/checkout cases (41 with actual smoke), 26 schedule/time/path/breakdown models, 41 synthetic archive cases and 17 artifact/protocol models using genuine 1/2/3/4/5 sources. A CI-style in-process invocation passes 8 focused cases with exit code 0. Both actual archives pass all 41 adversarial integrity cases. Final exact-head hosted CI is recorded in the PR.

## Remaining work

One fresh build remains per edit. The optimized first refresh reports 187.500/125.000 ms UI CPU in blocks 0/1, including parse 62.500/46.875, projection 62.500/46.875, caret stops 15.625/15.625 and extension scan 15.625/15.625 ms. These are inclusive, quantized observations. Elsewhere buffer-update medians are 46.875/31.250 ms and widget geometry 31.250/31.250 ms; short layout-shaping/table-spec CPU readings are zero at this granularity. Parent and child values cannot be added.

Next measure remaining fresh-build invalidation and source/projection preparation before revision-safe block/incremental/background reuse. Viewport/layout caching, giant-line shaping, larger/different native workloads, Windows/macOS accessibility/Korean IME acceptance and PR-stack integration remain. Phase 9 library/API hardening is a separate [roadmap gate](roadmap.md#phase-9---library-hardening--10-gate). These single-host first-edit results do not establish universal latency or memory gains.
