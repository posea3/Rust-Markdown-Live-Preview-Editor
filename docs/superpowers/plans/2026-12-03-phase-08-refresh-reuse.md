# Phase8 reservation-only refresh reuse Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox syntax for tracking. Established execution method: native inline; one final fresh whole-branch review.

**Goal:** Measure and eliminate duplicate parse/projection/caret-stop construction when only widget reservations change.

**Architecture:** Keep the current frame's owned projection/stops when its revision, selections and composition are unchanged; capture old reflow before updating overlays. Protocol5 binds a separate refresh policy and records five branch counters/timers inside existing live-refresh scopes. A complete matched12-process experiment gates the normal path.

**Tech Stack:** Rust1.90, existing mdedit native host and Windows query-only observer, PowerShell7.3/.NET7+, existing dependencies only.

**Spec:** docs/superpowers/specs/2026-12-03-phase-08-refresh-reuse-design.md

## Global Constraints

- Preserve untracked root Cargo.lock A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87 and every historical raw byte.
- No dependencies/unsafe/public core or parser API/default SIMD/release/global tracing/power/affinity changes.
- Work in codex/phase-08-refresh-reuse above e383864; own scratch only target/phase-08-refresh-reuse. Native inline, one final fresh review and one major-finding TDD/full-suite pass; Draft above34; no merge.
- preparation=indexed and anchor_layout=optimized in both new policies; protocol5 refresh_reuse=baseline|optimized.
- Ordered14work rows: original nine then refresh_build,reservation_rebuild,reservation_reuse,composition_reuse,refresh_unchanged. Existing11-column preparation.csv shape and scope hierarchy stay fixed.
- Same12-process counterbalanced schedule, guards90s/1.5GB/5s; all12complete, both total-pair savings>31.25ms and total UI median reduction>=10% to retain default.
- Both stage pairs must show matching positive fresh builds and matching positive baseline reservation-rebuild versus candidate reservation-reuse calls, with no opposite branch/composition reuse; otherwise retain no default claim.
- Fresh full-build reference after root end acknowledgement; no concurrent builds/tests during capture, selective replacement or producer/role pooling.
- Raw/source/binary/lock/current-tool bindings remain distinct. Audit safe ownership before invalidation; verbatim positive copies; copy/direct-reanalysis barrier; preserve CI caller exit codes.

## Review Focus

- Reservation-only reuse must not survive changed revision/Undo, selections/reveal or composition keys; unrelated sessions are not a supported shared cache owner.
- Before/After affinity, inserted-line endpoints and reflow before/after must match a full rebuild through add/remove/A→B→A and Unicode/CRLF inputs.
- Overlay reconstruction failure must leave no apparently current partial frame; composition and stale-query behavior must remain correct after failure and retry.
- Deferred refresh timers must stay inside their live-refresh/root parent, correspond exactly to parser/overlay counts, remain zero in total mode and exclude post-timing references.
- Relabeling protocol/policy, omitted rebuild work, stale/forged peers, guard stops, unsafe audit roots or leaked expected-child exit codes must not certify evidence or affect unrelated files.

## Task1 — baseline path attribution and protocol5

**Files:** examples/ime-lab/src/live_preview.rs,native_profile.rs; scripts/profile-phase8-native.ps1,phase8-native-observer.cs,extract-phase8-native.ps1,phase8-native-provenance.ps1,phase8-native-anchor-layout.ps1; create scripts/phase8-native-refresh-reuse.ps1 and scripts/tests/phase8-native-refresh-reuse.ps1; historical current-tool manifests only.

**Interfaces:** Consumes existing protocol4 scope/mapping/reference contract. Produces Config.refresh_reuse, WorkKind five branch names, live-refresh parent eligibility, strict protocol5 Read-Phase8NativeRefreshReuse and shared Read-Phase8NativeAnchorLayoutRows. Initially policy baseline only. Full-build behavior unchanged.

- [x] RED: unknown policy5/work/reader APIs, literal14-row order and missing/duplicate/zero/overflow/parent/downgrade/count/wall negatives; preserve genuine1/2/3/4 positives.
- [x] Add exact reservation-only eligibility classification and branch timers around existing behavior. Extend hello/observer/capture/source-protocol binding to5, with fixed indexed/optimized anchors. Keep strict4 file wrapper and reuse its row checks for nine anchor groups.
- [x] GREEN: baseline/default/native tests and static checks; portable new protocol models and old archives. Commit probes; build clean baseline producer and capture one development-only10KB smoke plus1MBstage diagnostic. Report first/second refresh scopes and build counts from actual observations; no before/after speedup claim yet.

## Task2 — owned-frame reservation refresh reuse

**Files:** examples/ime-lab/src/live_preview.rs; create examples/ime-lab/src/refresh_reuse.rs if useful for the ZST normal/native test policy; native_profile.rs policy support; Rust tests in their owning modules.

**Interfaces:** Consumes Task1 guard/classification/work and reference APIs. Produces optimized policy and an owned-frame refresh_reservations operation with before/after reflow and atomic frame invalidation. Normal optimized path remains provisional until the native gate.

- [x] RED: reservation-only refresh keeps nonempty projection text storage/caret-stop basis while fresh reference display/widgets/source offsets/reflow remain identical. Add literal endpoint/reflow and differential add/change/remove/equal/A→B→A/Unicode/CRLF cases.
- [x] RED: changed revision/Undo/selection/reveal/preedit/commit/cancel falls back or follows the existing composition path; invalid overlay clears the frame and recovery succeeds. Test asset-like reservations and unchanged frame behavior.
- [x] Implement taking the eligible current frame, computing old reflow, replacing reservations/key and rebuilding overlays, then restoring on success. Add optimized native policy; normal policy is zero-sized. No cloned projection/tree or extra persistent source/geometry cache.
- [x] GREEN: whole default/native tests, fmt/check/Clippy, actual10KB3-edit/reset smokes in both roles/policies with independent proofs. Commit the candidate.

## Task3 — complete matched experiment and report

**Files:** create scripts/phase8-native-refresh-reuse-evidence.ps1, scripts/tests/phase8-native-refresh-reuse-evidence.ps1, scripts/tests/phase8-native-refresh-reuse-audit.ps1, scripts/tests/support/native-refresh-reuse-fixture.ps1, docs/performance/<capture-date>-refresh-reuse/*, docs/phase-08-refresh-reuse.md; modify scripts/phase8-native-anchor-layout-evidence.ps1 to share only the numeric comparator, plus README,roadmap,CI and current tool pins.

**Interfaces:** Consumes committed5producer, strict14row reader and fixed policies. Produces Get-Phase8RefreshReuseSchedule, Get-Phase8RefreshReuseComparison, safe self-contained archive audit, all raw outcomes and regenerated per-run/aggregate CPU/work/first-second observations.

- [x] RED→GREEN: exact12schedule and10%/31.25ms gate models; complete synthetic archive plus missing/reordered/source/tool/policy/protocol/peer/lifetime/omitted-build/guard/replay/rollback/ownership/sibling negatives. Actual positive is verbatim, never repinned by test copying.
- [x] Run whole default/all/native/static/vendor/public/docs/old/new PS suites. Freeze committed clean producer and one binary, then capture all12sequentially without concurrent work. Preserve every outcome and reanalyze the whole archive; test actual archive integrity.
- [x] Retain optimized normal policy only after gate passes; otherwise revert the default change and publish failure. Report paired total CPU, separate stage/helper wall, first/second counts/costs, controls, memory and remaining work. Commit evidence/docs/CI.

## Task4 — one fresh review and delivery

- [x] Dispatch one fresh read-only whole-branch reviewer against e383864 with spec/plan, five Review Focus lines and all ledger rulings. Sort Critical/Important/Minor/declined before edits.
- [x] One Important/Critical fix pass: all three reproducers RED→GREEN, whole Rust12/PowerShell34 green, and one complete corrected12process experiment after the composition-error runtime fix. Both actual archives pass41integrity cases. Defer one minor and record all declined judgments; no re-review.
- [x] Prepare final validated branch, separate corrected evidence, reports and four new CI steps for Draft delivery above34. Publication and exact final-head push+PR Windows/macOS/Ubuntu six-job/24step evidence are recorded in the PR body after delivery; preserve34unmerged and leave the tested head unchanged.
- [x] Collect all eight Rulings and one deferred minor with costs for final reporting. After hosted CI, delete only this plan's scratch after checking absolute boundaries/ledger ownership/no links; preserve root lock, tracked work and other plans' target siblings. Record completed cleanup externally without changing the tested head.
