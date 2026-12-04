# Phase 8 edit source costs Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Established native inline execution, one final fresh reviewer.

**Goal:** Identify and reduce remaining source-changing host refresh CPU/requested-allocation costs, and repair the prior CSV identities.

**Architecture:** Instrument the actual host in a serial windowless mode, keep CPU and allocation builds separate, retain one private baseline and validate complete matched experiments. Feature-only core text counters attribute flatten calls without changing normal APIs.

**Tech Stack:** Rust1.90, existing stats_alloc0.1.10, PowerShell7.3/.NET7+, existing mdedit host and Windows process queries.

**Spec:** docs/superpowers/specs/2026-12-04-edit-source-costs-design.md

## Global Constraints

- Existing checkout, codex/phase-08-edit-source-costs above23a3e2b/PR36; scratch target/phase-08-edit-source-costs; Draft above36/no merge.
- Preserve all1588 prior raw pins and rootCargo.lock A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87; change current-tool pins only.
- No new packages/unsafe/public normal core-parser APIs/defaultSIMD/release/system tracing/power/affinity changes. Feature-only counters compile away normally.
- Separate ordinary-allocator CPU and stats_alloc request builds from one producer. Total has no nested handshakes; stages are diagnostic. No native UI/GPU latency claim.
- Guards90s/1.5GB/5s; separate12process schedules per measurement kind, controls3samples/1warmup and1MB1sample/0warmups. No replacement/censored acceptance/pooling.
- Candidate needs both allocation pairs to improve with equal semantic work, CPU each pair/median increase<=31.25ms. CPU speedup claim additionally needs both savings>31.25ms and median>=10%.
- One final independent review/one major-finding TDD/full-suite pass/no re-review; exact final-head push+PR3OS6jobs/all new steps; external proof without altering tested head.

## Review Focus

- Hidden/linked/unowned roots or wrong action/policy/build must never delete unrelated outputs or certify mixed evidence.
- Source changes, Undo/Redo, multi-chunk Unicode/CRLF and same-length revisions must produce fresh, correct semantics; counters cannot stand in for source identity.
- Allocation instrumentation, nested scopes and reference/reset work must not contaminate ordinary-allocator total CPU or double-count inclusive costs.
- Empty, combining-grapheme/giant-line/fallback/composition inputs must retain exact mapping and bounded capacity; a faster path must not hide memory inflation.
- Guards, partial/torn logs, overflow, stale tool/source pins, reused lifetimes and failed child exits must prevent complete evidence publication.

## Task1 — repair first-refresh CSV identity

**Files:** docs/performance/2026-12-03-first-refresh-selection/audit-evidence.ps1; scripts/tests/phase8-native-first-refresh-audit.ps1; both first-refresh derived CSVs/current-tool validation pins; docs/phase-08-first-refresh.md.

**Interfaces:** Canonical breakdown rows carry cohort metadata action and first_refresh in addition to existing keys; historical raw input/protocol/gates unchanged.

- [x] RED: initial successful synthetic/actual archive asserts every breakdown row has both fields and matches its bound cohort for selection/edit and baseline/optimized.
- [x] Add fields at canonical row creation; GREEN targeted positive tests for both actions. Update only affected tool hashes; regenerate both derived archives and verify all prior raw/root lock bytes.
- [x] Run the first-refresh model/protocol checks and commit the CSV/spec/plan change. Baseline workspace/default/native tests must pass before implementation continues.

## Task2 — baseline attribution in actual host

**Files:** crates/mdedit-core/Cargo.toml,src/lib.rs,document.rs; create src/source_text_profile.rs. crates/mdedit-live/Cargo.toml,src/lib.rs,projection.rs,projection/profile.rs,caret.rs; create src/cost_profile.rs and feature tests. examples/ime-lab/Cargo.toml,src/main.rs,live_preview.rs; create src/edit_costs.rs and private capture/driver modules. Create scripts/profile-phase8-edit-costs.ps1, scripts/phase8-edit-costs.ps1, scripts/tests/phase8-edit-costs.ps1.

**Interfaces:** feature source-text-profiling exports numeric TextStats snapshot/delta/reset for actual rope_text calls. Host feature edit-cost-profiling enables windowless run and fixed per-operation records; edit-cost-allocation-profiling additionally installs existing allocator. Host measure(stage,closure) records source deltas and optional Stats deltas inside the operation. Runner protocol binds run/fixture/policy/role/kind, CPU boundaries, positive control calibration, source revision/digests and independent post-END proofs.

Feature-only mdedit-live cost-profiling supplies a thread-local stage observer and requested String/stop Vec capacities. The host installs the observer only for stages role; private projection stages are children of the real projection parent. Normal library builds contain neither callback lookups nor capacity APIs. RAII scopes preserve existing ?/return control flow; inclusive parents/children must not be added.

- [x] RED core counter tests: exact bytes/chunks/calls/empty/Unicode/CRLF/multi-chunk and immutable old snapshots; default API unchanged. GREEN minimal no-allocation counters.
- [x] RED host/reader tests for nested/total scope membership, counter build identities, source-changing/reset contract, missing/replayed/overflow/torn/failed guards. Implement windowless actual LivePreviewState driver and external query-only process CPU runner. Archive ownership/invalidation follows in Task4.
- [x] GREEN full default/all/native/static and old/new relevant PS checks, commit probes and freeze clean CPU/allocation builds. Capture baseline-only bounded10KB/1MB diagnostics serially with no concurrent build/test/source edits.
- [x] Report actual flatten counts/time/requests, projection/caret/display CPU and allocations before choosing candidate; ledger candidate choice and costs.

## Task3 — measured candidate and semantic equivalence

**Files:** examples/ime-lab/src/live_preview.rs and private policy module if needed; crates/mdedit-live/src/caret.rs/projection.rs only when measurements justify it; owning Rust tests and diagnostic policy wiring.

**Interfaces:** private baseline/optimized policy chooses the measured algorithm with a zero-sized normal policy. Fresh reference remains full and independent. Any caret baseline diagnostic API exists only behind profiling feature.

- [x] RED allocation/capacity regression for measured duplicate work plus literal equivalence for display/widgets/map/both affinities/stops, source edits/UndoRedo, empty/CRLF/Unicode/large multi-chunk, reveal/composition/fallback/errors/recovery.
- [x] Implement smallest measured change; keep current baseline for same-binary comparisons. Record capacity/retention tradeoffs rather than assuming a byte-count speedup.
- [x] GREEN whole Rust/default/all/native/static/vendor/examples/docs, old/new PS compatibility; commit candidate/freeze both builds. Run bounded both-policy/kind/role diagnostics and native protocol6 mapping smokes.

## Task4 — complete experiments, audit and report

**Files:** create scripts/phase8-edit-costs-evidence.ps1, scripts/tests/phase8-edit-costs-evidence.ps1, scripts/tests/phase8-edit-costs-audit.ps1, fixture support, canonical archive auditor and two dated evidence directories; update .gitattributes,.github/workflows/ci.yml,README,docs/roadmap.md; create docs/phase-08-edit-source-costs.md.

**Interfaces:** fixed schedule/cohort identities; strict CPU/non-regression and requested-allocation gates; separate source/tool/raw bindings; atomic whole-success publication. New CI steps: Edit source cost protocol regressions; Edit source cost acceptance models; Edit source cost archive regressions; Edit source cost canonical evidence audit.

- [x] RED→GREEN portable schedule/gate/identity/ownership/numeric/lifetime/guard/rollback/adversarial fixtures and current/old positive compatibility; keep independently expected fixtures literal.
- [x] Finish required suites, commit clean tooling and freeze one producer/two binaries. Capture both complete12process schedules sequentially, retain every outcome, reanalyze canonical evidence and actual integrity negatives.
- [x] Keep normal candidate only if declared gates pass; otherwise restore normal baseline and publish rejection. Report isolated flatten and whole-host measurements without native/allocator pooling; disclose regressions, peaks, scope limits and remaining work. Commit archives/reports.

## Task5 — review and external delivery

- [x] One fresh read-only reviewer vs23a3e2b with spec/plan/five Review Focus lines/all rulings; sort findings/declines before edits.
- [x] One Critical/Important pass with each RED→GREEN and full suite; defer minors/no re-review. Diagnostic-only fixes reanalyze unchanged runtime/reference captures; originals preserved.
- [ ] Commit/push Draft above36, verify exact final-head push+PR3OS6jobs/four new steps=24. Save proof in PR body without changing tested head.
- [ ] Collect every ruling/cost and deferred minor, then delete only owned scratch after absolute/ledger/no-link checks. External completion recorded without another source commit; preserve old targets/root lock.
