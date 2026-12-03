# Phase 8 first-refresh source preparation

Slice 17 continues the proposed, unmerged stack above [Slice 16](phase-08-refresh-reuse.md). The warm-selection 1 MB UI CPU median falls 171.875→125 ms (27.27%). Its speedup gate and the separate source-changing edit non-regression gate both pass, so the normal prepared-source cache is retained. The two action-bound experiments use the same frozen producer `b90ce8f1b97275c7121195159fbc2be452582792` and executable SHA256 `64749C0B8580E030AC5F4BD2C9D470D95883143B99D8FBEE555DEE414484FB70`; their results are never pooled.

## Source preparation and invalidation

A frame-key miss used to acquire a document snapshot, parse syntax, scan extensions, reconcile blocks and resolve delimiters even when only selection/reveal changed. A development diagnostic at producer `b7705a45fda53d0ac9f7ed16b8e889fa4755bdcc` observed 98.5468 ms source preparation and 8.0647 ms release in a 1 MB selection root's first live refresh (218.2526 ms wall, 140.625 ms UI CPU). The edit diagnostic observed 103.1411/7.9571 ms preparation/release. Snapshot acquisition was 0.0002 ms in each. These single, unmatched observations identified the candidate; only the observations are retained here, and their temporary raw task files are removed during cleanup. An initial selection extraction rejected legitimate unchanged text preparation; its original outcome was retained during development and verified after the protocol-6-only graph correction.

The host now owns at most one PreparedSource containing document/syntax/scanners/extension/block/delimiter snapshots. It matches the current revision, byte length and parsed status. Same-revision selection changes reuse this bundle, then rebuild reveal-dependent projection, grapheme caret stops, display and overlays. A stale source is released before its replacement is prepared. Every refresh error clears both frame and source, including in-place composition and reservation failures; raw projection fallback retains no PreparedSource.

The existing WindowState owns one EditorSession; document replacement uses transactions on it. The Obsidian dialect/scanner factory is fixed. This introduces no cross-session/dynamic-registry sharing, AST clone, extra projection-basis Arc, dependency, unsafe code, normal core/parser API, default SIMD, release-recipe, global tracing, power or affinity change. The normal policy is zero-sized; native diagnostics can select baseline/optimized. Fresh post-timing reference frames always prepare independently.

## Separate matched experiments

[Selection archive](performance/2026-12-03-first-refresh-selection/README.md) and [edit archive](performance/2026-12-03-first-refresh-edit/README.md) each retain all 12 fresh processes: four 10 KB/100 KB total controls (3 samples/1 action warmup), then two reversed blocks × total/stages × policies at 1 MB (1 sample/0 warmups). Each action has 20 samples, 4 warmups and 60 startup/frame/reset mapping proofs. Guards remain 90 s, 1.5 GB observed working set and 5 s shutdown grace. Captures run sequentially without tests/builds/source changes. Indexed preparation, optimized anchors and reservation reuse are fixed in both policies.

Selection moves caret 0→1 without editing text and resets to 0 without Undo. Startup/reset establishes a warm source revision. Its original gate requires all 12 complete, each total pair's UI CPU saving greater than 31.25 ms, median reduction at least 10%, and both stage pairs proving matching projection/stops construction with baseline preparation versus optimized source reuse. This is a warm selection workload, not cold parsing or source-changing edit speedup.

Edit inserts `x` at source0 and resets using Undo plus caret0, with reset rendering/proof before another action. It is a separate non-regression control: all 12 complete, first live refresh freshly prepared under both policies, equal projection construction counts and optimized old-source release, and each total pair/medians increasing by at most 31.25 ms. Later same-revision projection refreshes may reuse legitimately. Both gates are required to retain the normal cache.

| Action | Baseline UI CPU median ms | Optimized UI CPU median ms | Change reduction % | Action gate passed |
| --- | --- | --- | --- | --- |
| selection | 171.875 | 125 | 27.2727 | True |
| edit | 281.25 | 273.4375 | 2.7778 | True |

| Action | Block | Role | Baseline wall ms | Optimized wall ms | Baseline UI CPU ms | Optimized UI CPU ms | UI CPU saved ms |
| --- | --- | --- | --- | --- | --- | --- | --- |
| selection | 0 | total | 425.2043 | 128.4047 | 171.875 | 125 | 46.875 |
| selection | 0 | stages | 604.921 | 999.7572 | 171.875 | 187.5 | -15.625 |
| selection | 1 | total | 629.2791 | 132.3982 | 171.875 | 125 | 46.875 |
| selection | 1 | stages | 421.1499 | 314.8747 | 203.125 | 93.75 | 109.375 |
| edit | 0 | total | 304.0781 | 757.784 | 296.875 | 265.625 | 31.25 |
| edit | 0 | stages | 620.7675 | 628.3857 | 296.875 | 328.125 | -31.25 |
| edit | 1 | total | 323.3034 | 305.6821 | 265.625 | 281.25 | -15.625 |
| edit | 1 | stages | 1029.0068 | 654.5914 | 343.75 | 359.375 | -15.625 |

Selection block0 stages UI CPU worsens 171.875→187.5 ms. Both edit stages pairs worsen (296.875→328.125 and 343.75→359.375 ms), and edit block1 total increases 265.625→281.25 ms. Its 15.625 ms increase stays within the declared non-regression margin. Wall regressions also remain: selection block0 stages 604.921→999.7572 ms and edit block0 total 304.0781→757.784 ms. The CPU gates do not certify wall-latency improvement. These outcomes are retained rather than replaced; the 2.78% edit median reduction is not an established edit speedup.

Parent/child measurements are inclusive and cannot be added. Stages-mode probes/IPC change timing; total and stages results remain separate. The 100 ns counter unit is not 100 ns accuracy; short/coarse values and the fixed 31.25 ms allowance limit small relative claims.

## First refresh and retained work

| Action | Cohort | First live wall ms | UI CPU ms | Parse CPU ms | Scan CPU ms | Blocks CPU ms | Delimiters CPU ms | Projection CPU ms | Caret stops CPU ms |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| selection | native-0-stages-baseline | 300.0431 | 125 | 46.875 | 15.625 | 0 | 0 | 46.875 | 15.625 |
| selection | native-0-stages-optimized | 469.1132 | 125 | 0 | 0 | 0 | 0 | 78.125 | 31.25 |
| selection | native-1-stages-optimized | 114.969 | 62.5 | 0 | 0 | 0 | 0 | 46.875 | 15.625 |
| selection | native-1-stages-baseline | 221.9151 | 156.25 | 46.875 | 15.625 | 15.625 | 0 | 46.875 | 15.625 |
| edit | native-0-stages-baseline | 224.4503 | 187.5 | 46.875 | 15.625 | 15.625 | 15.625 | 62.5 | 15.625 |
| edit | native-0-stages-optimized | 220.7816 | 171.875 | 46.875 | 15.625 | 0 | 0 | 62.5 | 31.25 |
| edit | native-1-stages-optimized | 230.5564 | 203.125 | 46.875 | 15.625 | 15.625 | 15.625 | 62.5 | 31.25 |
| edit | native-1-stages-baseline | 306.1849 | 171.875 | 31.25 | 15.625 | 15.625 | 0 | 62.5 | 31.25 |

| Action | Cohort | Helper | Calls | Input bytes | Inclusive wall ms |
| --- | --- | --- | --- | --- | --- |
| selection | native-0-stages-baseline | source_check | 1 | 1000000 | 0.0002 |
| selection | native-0-stages-baseline | source_prepare | 1 | 1000000 | 115.9982 |
| selection | native-0-stages-baseline | source_release | 1 | 1000000 | 7.7895 |
| selection | native-0-stages-baseline | source_reuse | 0 | 0 | 0 |
| selection | native-0-stages-baseline | source_snapshot | 1 | 1000000 | 0.0003 |
| selection | native-0-stages-optimized | source_check | 1 | 1000000 | 0.0014 |
| selection | native-0-stages-optimized | source_prepare | 0 | 0 | 0 |
| selection | native-0-stages-optimized | source_release | 0 | 0 | 0 |
| selection | native-0-stages-optimized | source_reuse | 1 | 1000000 | 0.0003 |
| selection | native-0-stages-optimized | source_snapshot | 0 | 0 | 0 |
| selection | native-1-stages-optimized | source_check | 1 | 1000000 | 0.001 |
| selection | native-1-stages-optimized | source_prepare | 0 | 0 | 0 |
| selection | native-1-stages-optimized | source_release | 0 | 0 | 0 |
| selection | native-1-stages-optimized | source_reuse | 1 | 1000000 | 0.0003 |
| selection | native-1-stages-optimized | source_snapshot | 0 | 0 | 0 |
| selection | native-1-stages-baseline | source_check | 1 | 1000000 | 0.0002 |
| selection | native-1-stages-baseline | source_prepare | 1 | 1000000 | 101.8328 |
| selection | native-1-stages-baseline | source_release | 1 | 1000000 | 7.8698 |
| selection | native-1-stages-baseline | source_reuse | 0 | 0 | 0 |
| selection | native-1-stages-baseline | source_snapshot | 1 | 1000000 | 0.0002 |
| edit | native-0-stages-baseline | source_check | 1 | 1000001 | 0.0001 |
| edit | native-0-stages-baseline | source_prepare | 1 | 1000001 | 103.8074 |
| edit | native-0-stages-baseline | source_release | 1 | 1000001 | 7.8693 |
| edit | native-0-stages-baseline | source_reuse | 0 | 0 | 0 |
| edit | native-0-stages-baseline | source_snapshot | 1 | 1000001 | 0.0002 |
| edit | native-0-stages-optimized | source_check | 1 | 1000001 | 8.0373 |
| edit | native-0-stages-optimized | source_prepare | 1 | 1000001 | 100.0745 |
| edit | native-0-stages-optimized | source_release | 1 | 1000000 | 8.035 |
| edit | native-0-stages-optimized | source_reuse | 0 | 0 | 0 |
| edit | native-0-stages-optimized | source_snapshot | 1 | 1000001 | 0.0003 |
| edit | native-1-stages-optimized | source_check | 1 | 1000001 | 7.7116 |
| edit | native-1-stages-optimized | source_prepare | 1 | 1000001 | 107.0956 |
| edit | native-1-stages-optimized | source_release | 1 | 1000000 | 7.709 |
| edit | native-1-stages-optimized | source_reuse | 0 | 0 | 0 |
| edit | native-1-stages-optimized | source_snapshot | 1 | 1000001 | 0.0003 |
| edit | native-1-stages-baseline | source_check | 1 | 1000001 | 0.0001 |
| edit | native-1-stages-baseline | source_prepare | 1 | 1000001 | 146.3059 |
| edit | native-1-stages-baseline | source_release | 1 | 1000001 | 7.9777 |
| edit | native-1-stages-baseline | source_reuse | 0 | 0 | 0 |
| edit | native-1-stages-baseline | source_snapshot | 1 | 1000001 | 0.0002 |

Source helper times cover all eligible live refreshes in each sample root. `source_prepare` includes snapshot/parse/scan/blocks/delimiters; snapshot is nested, and optimized old-source release/reuse is nested inside `source_check`. Byte units describe document input, not allocator requests or allocated bytes. Individual `source.text()` copies remain within their phases and are not isolated allocation/CPU measurements here.

| Action | Fixture | Policy | Control median wall ms | UI CPU ms |
| --- | --- | --- | --- | --- |
| selection | mixed-10kb | baseline | 3.5584 | 0 |
| selection | mixed-10kb | optimized | 2.8479 | 0 |
| selection | mixed-100kb | optimized | 12.1069 | 15.625 |
| selection | mixed-100kb | baseline | 20.176 | 15.625 |
| edit | mixed-10kb | baseline | 7.0463 | 0 |
| edit | mixed-10kb | optimized | 6.9073 | 0 |
| edit | mixed-100kb | optimized | 29.3985 | 31.25 |
| edit | mixed-100kb | baseline | 28.8049 | 31.25 |

selection/baseline 1 MB observed peaks 308715520–314089472 bytes, whole UI-thread lifetime CPU 5296.875–5406.25 ms; selection/optimized 1 MB observed peaks 319574016–326549504 bytes, whole UI-thread lifetime CPU 5062.5–5359.375 ms; edit/baseline 1 MB observed peaks 308596736–317304832 bytes, whole UI-thread lifetime CPU 5328.125–5531.25 ms; edit/optimized 1 MB observed peaks 319291392–324222976 bytes, whole UI-thread lifetime CPU 5312.5–5515.625 ms. Every optimized 1 MB observed peak is higher than its baseline action range. Observed process peaks/lifetime CPU include assets, native rendering, independent reference work, reset and teardown. Keeping a source tree/scanner/snapshot alive can increase retained memory; these observations do not isolate heap capacity, allocator requests, source lifetime bytes or teardown alone. No universal latency/memory, pixel, GPU-duration or physical-presentation claim follows.

## Evidence contract and verification

Protocol 6 binds observed `first_refresh=baseline|optimized` and `action=selection|edit` in hello/capture/metadata. Twenty ordered 11-column work rows preserve the old 14 and append source_prepare,source_reuse,source_release,source_snapshot,source_check,refresh_projection. Six refresh branch totals match live scopes; parse/scan/blocks/delimiters match full preparation, and projection/stops match full+projection-only builds. Total mode emits 20 zero rows.

Full, projection-only, overlay-only and unchanged classes have separate parent/child/count bounds. Preparation/release plus disjoint non-parser children fit full constructors; source reuse plus projection children fit projection-only constructors. Release/reuse are disjoint within optimized source checks, and aggregate bounds exclude nested double counting. Mixed-class regressions prove that an oversized helper cannot be hidden in another class. Historical protocols/readers retain strict defaults.

After root-end acknowledgement, a known-source full reference remains alive through display and widget source-anchor/cursor/geometry proof. It shares production projection/caret rules, observed reservations and the shaped buffer, rather than being an independent renderer or pixel oracle. Cross-policy scenario/display/widget proofs and before/reset equality, owned process/thread lifetime, counter/observer bounds, guards, frozen source/binary/recipe/lock, current tools, raw bytes, ownership before invalidation and whole-success rollback remain mandatory. Archive-wide Git `-text` rules preserve captured bytes across platforms.

selection pins 344 producer sources, 47 current tools and 132 raw files; 12/12 processes, 60 proofs, 84 contexts, 452 intervals and 16 live-refresh rows; edit pins 344 producer sources, 47 current tools and 132 raw files; 12/12 processes, 60 proofs, 84 contexts, 536 intervals and 20 live-refresh rows. The root untracked Cargo.lock and all 1324 earlier raw pins remain unchanged. A required legacy regression exposed a 4 s synthetic process incorrectly used for a 5 s shutdown deadline; its test now models 6 s, without changing the guard or earlier raw/source/environment pins. Only current validation-tool hashes were updated.

Validation covers default 352/all-feature 385/native 119 Rust tests (2/2/1 ignored), fmt/default+all-feature Clippy, vendor scalar 63/SIMD 72/allocation 1 and examples/docs; 34 CI-derived legacy PowerShell checks; 51 portable protocol/source/graph/timer/ownership cases; 82 action/schedule/time/source-path/combined-lifetime models; 8 actual 10 KB policy/action/role smokes with 56 proofs; and 55 selection / 56 edit adversarial integrity cases against the actual archives. No production preparation-failure hook was added: real registry/projection/reservation/composition faults exercise the common error boundary, with partial preparation cleanup covered by ownership/RAII and review. Final exact-head push+PR Windows/macOS/Ubuntu CI is recorded in the PR.

Reanalysis requires PowerShell 7.3/.NET 7+, full Git history and the pinned dependency lock:

```powershell
pwsh -NoProfile -File docs/performance/2026-12-03-first-refresh-selection/audit-evidence.ps1
pwsh -NoProfile -File docs/performance/2026-12-03-first-refresh-selection/audit-evidence.ps1 -Directory docs/performance/2026-12-03-first-refresh-edit -Action edit
```

For a fresh capture, build committed clean tooling with `scripts/build-phase8-native.ps1`, iterate `Get-Phase8FirstRefreshSchedule -Action selection|edit`, and invoke `scripts/profile-phase8-native.ps1` with its explicit role/policy/action/sample/warmup settings and the one frozen manifest. Preserve every outcome and analyze each complete schedule separately. No executable or bit-identical rebuild claim is published.

## Final independent review

One fresh read-only whole-branch review found no runtime correctness defect. Its one Critical and five Important findings were addressed in one test-first fix pass:

- Direct extraction establishes run-directory/marker/capture ownership and checks every output is a regular, unlinked file before deleting any previous certification. An unrelated-results sentinel regression first reproduced file deletion.
- Archive action ownership is checked before invalidating any aggregate or per-run result. Selecting the other action now preserves all 56 successful output files.
- Projection-only eligibility and unchanged-text eligibility are independent. Startup and source-changing edit roots require their first text-preparation group; the observed unchanged-selection path remains valid. Regressions remove actual CSV stages and renumber scopes consistently.
- Matched pairs compare reservation-overlay/composition/unchanged branch counts as well as projection/source work. Unequal unaffected frame work cannot pass.
- Protocol 6 direct extraction requires the same 5 s shutdown grace as the archive auditor, including rejection of a missing field.
- Combined delivery verifies all 24 fresh run IDs, owned process lifetimes and capture starts across the action boundary, plus one identical frozen environment. Per-action sequential schedules alone are insufficient.

These are diagnostic/validation/CI fixes. The runtime and fresh reference did not change, so the original two complete experiments remain the evidence; current tool pins were updated separately from immutable raw/source/environment pins. The review deferred explicit action and first_refresh columns in first-refresh-breakdown.csv. The [source-cost follow-up](superpowers/plans/2026-12-04-edit-source-costs.md) adds both identities from bound cohort metadata and regenerates only derived output, so standalone rows retain their experiment identity. Physical native acceptance and separate allocation/teardown attribution remain outside these captures.

The first delivery CI exposed a macOS portability defect in ownership inspection: `Get-Item` without `-Force` omitted the dot-prefixed run marker. A Windows Hidden-attribute regression reproduced the same issue for the directory, marker, capture and existing outputs. Ownership lookups now include hidden entries while retaining the regular-file/reparse guards; all 37 native protocol cases pass locally. The follow-up diagnostic commit requires fresh exact-head CI; no runtime/reference or captured bytes changed.
## Remaining work

Source-changing edits still require a fresh semantic preparation. Selection-only work still builds projection/caret stops and may copy/prepare text and geometry. Separate root scheduling/IPC/surface-wait variability before making wall-latency claims. Next isolate the remaining CPU/allocation costs, including individual source flattening, before revision-safe block/projection, incremental or background reuse. Viewport/layout caching, giant-line shaping, larger/different native workloads, physical Korean IME/accessibility acceptance on Windows/macOS and PR-stack integration remain. Phase 9 library/API hardening is a separate [roadmap gate](roadmap.md#phase-9---library-hardening--10-gate).
