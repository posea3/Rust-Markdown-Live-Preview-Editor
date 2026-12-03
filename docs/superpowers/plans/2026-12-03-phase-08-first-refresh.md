# Phase 8 first-refresh source preparation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox syntax. Established method: native inline, one final fresh whole-branch review.

**Goal:** Measure first-refresh preparation/invalidation and reuse one immutable prepared source for same-revision selection updates.

**Architecture:** Factor the existing full pipeline into owned PreparedSource and projection construction, retain at most one valid source bundle in the host, invalidate before new-revision work and clear all cached state on failure. Protocol6 separates source policy/action and validates20deferred work groups. Two complete matched experiments gate selection improvement and edit non-regression.

**Tech Stack:** Rust1.90, existing mdedit crates/Windows host and query-only observer, PowerShell7.3/.NET7+, existing dependencies.

**Spec:** docs/superpowers/specs/2026-12-03-phase-08-first-refresh-design.md

## Global Constraints

- Existing checkout, codex/phase-08-first-refresh above4e6ec82; own scratch target/phase-08-first-refresh. Draft above35/no merge; one final reviewer/one major-finding TDD/full-suite pass.
- Preserve rootCargo.lock A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87 and all1324historical raw pins.
- No dependencies/unsafe/public normal core-parser API/defaultSIMD/release/global tracing/power/affinity changes; no tree clones or extra basis Arc.
- Protocol6 fixes indexed preparation/optimized anchors/optimized reservation refresh; first_refresh baseline|optimized and action edit|selection are observed identities.
- Original14work rows then source_prepare,source_reuse,source_release,source_snapshot,source_check,refresh_projection;20ordered rows/11columns. Old protocol1..5 readers/graphs remain strict.
- Complete12processes per action, guards90s/1.5GB/5s, sequential capture without tests/builds; no replacement or action/role/producer pooling.
- Selection all12complete/both savings>31.25ms/median reduction>=10% plus matching source-reuse work. Edit all12complete/fresh first preparation and at most31.25ms UI CPU increase perpair/median. Both needed for normal default.
- Safe ownership before invalidation, raw/source/current-tool bindings separate, verbatim positive copies and copy/direct-audit barrier. Preserve caller exit codes; Git -text protects raw bytes.

## Review Focus

- A cached source from a prior revision, Undo/Redo or mismatched scanner configuration must never certify a new frame; verify one existing session owner and fixed scanner factory without adding cross-session sharing.
- Same-source caret/affinity, multi-selection/reveal and composition changes must match fresh parse/projection/mapping/reflow across Unicode, CRLF, empty and fallback inputs.
- Any preparation/projection/overlay failure must expose no partial current frame/source, release obsolete source before replacement and permit a fresh recovery without retaining successive trees.
- Source preparation/release timings must remain inside their actual live/root parents, distinguish projection-only children and exclude fresh-reference work; inclusive helper times cannot cancel across classes.
- Relabeled action/policy/protocol, fabricated unchanged source/caret/reset, omitted preparation/release work, guards, unsafe roots or expected-child exit leakage must not certify evidence or affect unrelated files.

## Task1 — wording, baseline source attribution and protocol6

**Files:** docs/phase-08-refresh-reuse.md; examples/ime-lab/src/live_preview.rs,native_profile.rs; scripts/profile-phase8-native.ps1,phase8-native-observer.cs,extract-phase8-native.ps1,phase8-native-provenance.ps1,phase8-native-anchor-layout.ps1,phase8-native-preparation.ps1; create scripts/phase8-native-first-refresh.ps1 and scripts/tests/phase8-native-first-refresh.ps1; historical validation tool pins only.

**Interfaces:** PreparedSource::build(session,&mut BlockCache)->Result<Self,String>; PreparedSource::matches(session)->bool; LivePreviewFrame::from_source(session,&PreparedSource,reservations,key,policy)->Result<Self,String>. Protocol6 Config action/first_refresh and20WorkKind rows; Read-Phase8NativeFirstRefresh validates rows and source/full/projection-only scope classes. This task retains full preparation for every frame construction.

- [x] Correct the diagnostic wording: only reported observations remain; raw development files were temporary and removed. Verify prose diff/links; no implementation-mirroring document test.
- [x] RED: source preparation/release/snapshot/check work membership/units/root eligibility, actual edit/selection/reset source/caret contracts, strict6row reader negatives, and genuine1..5 compatibility.
- [x] Factor the current full build into source preparation and from_source without caching; keep source release measured and fresh reference independent. Add6action/identity wiring, deferred20rows and strict6graph/reader; old file entrypoints stay strict.
- [x] GREEN default/native/static + old/new portable checks. Commit clean probes and build a frozen baseline; capture bounded10KB and1MB baseline edit/selection diagnostics with no concurrent work. Report actual source preparations and first-refresh costs before candidate.

## Task2 — revision-owned prepared source reuse

**Files:** examples/ime-lab/src/live_preview.rs; create examples/ime-lab/src/first_refresh.rs; examples/ime-lab/src/main.rs,native_profile.rs; owning Rust tests.

**Interfaces:** first_refresh::Policy current/baseline/optimized, zero-sized normal policy; LivePreviewState optional PreparedSource and source policy. Consumes Task1 full/projection-only builders and work contract; outputs same-revision source reuse plus atomic invalidation.

- [x] RED: same-revision selection/reveal keeps nonempty syntax storage and skips semantic source preparation while display/widgets/both affinities/caret/reflow equal literal and fresh-reference expectations. Revision/edit/Undo/Redo prepares afresh.
- [x] RED: unchanged frame/reservations/composition paths stay separate; preedit/commit/cancel, invalid configuration/fallback and injected preparation/projection/overlay failure expose no partial state; old-key return and recovery build correctly. Keep at most one source bundle and drop old revision before replacement.
- [x] Implement take/check/reuse or prepare, rebuild projection/stops/overlays, restore valid bundle only on success; central error invalidation. Keep baseline and fresh-reference builds full. Enable candidate policy provisionally.
- [x] GREEN whole default/all/native/static/vendor/examples/docs and semantic checks. Commit candidate, freeze binary and run both-policy/both-action/both-role10KB3sample smokes before complete experiments.

## Task3 — action-bound acceptance, archives and full measurements

**Files:** create scripts/phase8-native-first-refresh-evidence.ps1, tests/phase8-native-first-refresh-evidence.ps1, tests/phase8-native-first-refresh-audit.ps1, tests/support/native-first-refresh-fixture.ps1, docs/performance/<date>-first-refresh-selection/audit-evidence.ps1; update numeric comparator only if needed, .gitattributes, .github/workflows/ci.yml, README,roadmap; create docs/phase-08-first-refresh.md and two archives.

**Interfaces:** Get-Phase8FirstRefreshSchedule, Get-Phase8FirstRefreshComparison and source breakdown; safe archive auditor parameterized by action and bound to its metadata. Selection uses original10%/31.25ms gate plus cache-path work; edit separate strict non-regression gate/fresh-first work.

- [x] RED→GREEN fixed schedule/gates/counter/first-refresh work models and complete synthetic/archive negatives: action/source/caret/reset/policy/protocol/source/tool/lifetime/omission/guard/replay/rollback/ownership/sibling safety. Positive copies remain verbatim.
- [x] Complete required whole Rust/old+new PS suites, commit tooling, clean frozen oneproducer/binary, then capture all12selection and all12edit sequentially with all outcomes retained. Reanalyze and run both actual archive integrity suites.
- [x] Retain normal cache only if both gates pass; otherwise revert normal default and publish failures. Report source preparation/check/release, first-refresh parse/projection/caret, controls, separate edit/selection results, retained-memory/teardown costs and remaining work; update README/roadmap and commit evidence.

## Task4 — final review and delivery

- [x] One fresh read-only whole-branch reviewer against4e6ec82 with spec/plan, five Review Focus lines and all ledger rulings. Sort all findings/declined judgments before edits.
- [x] One Important/Critical pass with each RED→GREEN/full suite; defer minors/no re-review. Runtime/reference changes preserve complete old outcomes and repeat affected complete schedules.
- [ ] Prepare final validated branch/reports/four CI steps. Commit/push/Draft above35 and verify exact final-head push+PR3OS6jobs/24newsteps; record external proof in PR body without altering tested head.
- [ ] Collect every ruling/minor before deleting only this plan's scratch after absolute ownership/no-link checks; preserve root lock and legacy target siblings. External completion is recorded without another source commit.
