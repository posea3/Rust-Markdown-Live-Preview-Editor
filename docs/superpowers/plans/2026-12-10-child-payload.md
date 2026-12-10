# Child Vec and Leaf Payload Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans inline. Track each checkbox in the owned ledger.

**Goal:** Identify native hot rows exactly, measure child backing/transfer and leaf String/metadata costs, and test one evidence-grounded candidate.

**Architecture:** Extend diagnostics with separate labels and disjoint allocation scopes while preserving the old profile API. Reuse strict fresh-build, single-window collection and immutable replay with independent shape counts and unchanged gates.

**Tech Stack:** Rust/Cargo1.90, PowerShell7.3+, stats_alloc, portable VerySleepy0.91, GitHub CI.

**Spec:** docs/superpowers/specs/2026-12-10-child-payload.md

## Global Constraints

- Windows64, untracked lockSHA A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87; exact offline compiler/Cargo recipe and command.
- Native and allocator features separate; default no counters/timers; no unsafe/dependencies or public ownership changes.
- Native mixed1MB16/10MB1/metadata-dense8;3s/100 samples/0.2 tagged/5% unresolved;1s attach/90s/1.5GB/5s cleanup.
-15 intended diagnoses; one prospective122 comparison:48 CPU,14 controls,36 resources,18 requests,6 native. Same CPU and9 resource gates.
- Keep all raw histories/increases and exact runtime restoration on rejection.
- New branch from merged main c1b6f693; no merge; one final review/one fix pass; Draft PR/6 jobs/24 steps/external proof before own-only cleanup.

## Review Focus

- Labelled/control profiles with identical fixture/variant must remain unambiguous after row reordering.
- Nested leaf subscopes must not double-count metadata String releases or hide residual work.
- Empty, inline, spilled/reused and deep/wide child states must bind to independent exact operation counts.
- Native labels must not enable counters, lose residual weight or misattribute frames above the work tag.
- Failed starts, duplicate READY, excluded completions and relocated failures must retain known lifetimes, exact raw errors and reproducible stable identities.

### Task1: Hot-row identity

**Files:** scripts/phase8-builder-assembly-evidence.ps1; scripts/tests/phase8-child-payload-deferred.ps1; derived old native-hot.csv and method note.
**Interfaces:** generated hot rows append kind/sequence from the actual scheduled occurrence, preserving original columns/weights/order and all raw inventory.

- [x] Add real-archive order-independent identity regression; expect RED missing kind/sequence.
- [x] Attach sequence when native result is admitted, export kind/sequence per hot row; regenerate only that derived table. Expect GREEN and canonical133/8/27/all133 increases unchanged; commit.

### Task2: Production detail diagnostics

**Files:** new pulldown/child_payload.rs and example child_requests.rs; Cargo.toml/lib/pulldown/buffered; leaf helper boundaries; tests/child_payload.rs; new scripts/*child-payload*.ps1 and protocol/artifact/native/shape/start models.
**Interfaces:** profile_prepared_child_payload returns an owned tree and fixed16-row exclusive profile: frames,tag_payload,push_inline,spill_alloc,spill_grow,spill_push,deep_push,finish_empty,finish_single,finish_multi,finish_spilled,leaf_string,leaf_metadata,leaf_other,other,total. Child labels are separate from counter feature. CHILD,1 wire binds one build/source/options/event/tree and exact independent counts.

- [ ] Test missing API/scopes first; expect RED. Add disjoint scope accounting and real default tree/ownership/fallback/deep/wide tests; expect GREEN.
- [ ] Extend exact feature/recipe/argument/artifact/PDB/control/metadata-dense batch and nearest-frame checks. Test malformed wire, counters in CPU builds, no-op counts and bucket residuals; expect GREEN.
- [ ] Add independent event/depth/shape and leaf-kind authority, one-window/guard/failure/exclusion replay models. Freeze D; verify portable tool pins; capture15 diagnoses in order with complete records.

### Task3: One candidate, evidence and delivery

**Files:** one diagnosed production hotspot; prospective experiment; docs/performance/2026-12-10-child-payload; independent policy/replay/comparisons/tests; report/method/review/README/roadmap and four CI steps.
**Interfaces:** replay reconstructs all137 intended runs, native partitions/calibration,16-row request deltas and ordinary CPU/resource verdict. Failed/recovered/excluded attempts add to history without disappearing.

- [ ] After diagnosis choose one candidate, record reason and freeze122 schedule before code. Candidate semantic/resource regression RED → minimal implementation → relevant full Rust suite/Clippy GREEN.
- [ ] Freeze E; collect all122 comparison attempts once in order. Apply unchanged gates; restore rejected runtime/tests exactly to D.
- [ ] Archive all raw/source/tool/PDB and exact errors/lifetimes/exclusions; generate all metrics/increases; add corruption models and four named CI steps; full checks GREEN.
- [ ] One fresh strongest final read-only reviewer; grade every finding and declined item before one Important fix pass, retain all rulings/costs and new deferred Minors.
- [ ] Commit/push/Draft PR; six exact-head jobs/24 new steps; external proof; guarded own-only cleanup preserving original siblings/lock/raw. Delivery proof stays external without a post-proof source commit.
