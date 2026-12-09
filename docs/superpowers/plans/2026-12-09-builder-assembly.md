# Builder Assembly Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement inline. Steps use checkbox syntax for tracking.

**Goal:** Close two deferred model/collector findings; measure builder internals and evaluate one evidence-grounded optimization.

**Architecture:** Opt-in symbol boundaries and separate request scopes instrument production assembly. Existing bounded native, ordinary CPU and resource collectors retain provenance and strict gates; new replay reconstructs detail attribution.

**Tech Stack:** Rust1.90, PowerShell7.3+, stats_alloc, portable VerySleepy0.91, GitHub CI.

**Spec:** docs/superpowers/specs/2026-12-09-builder-assembly.md

## Global Constraints

- Windows64; pinned untracked lock; offline explicit compiler/Cargo recipe.
- Default builds have no new diagnostic work; native and allocation features stay separate.
- Native build16/1 at1MB/10MB;3seconds/100 samples/0.2 tagged/5% unresolved;90seconds/1.5GB/5seconds cleanup.
-13 diagnosis before candidate selection;120 prospectively frozen comparison captures; CPU and nine resource gates unchanged.
- Immutable raw archives and all increases; exact runtime restoration on rejection.
- Inline work; one fresh final reviewer and one Important/Critical TDD fix pass; new Minors deferred.
- Draft stacked on PR48;6 exact-head jobs/24 new steps before external proof and own-only cleanup.

## Review Focus

- Source model cleanup must not weaken exact native source/options proof validation.
- Symbol labels must not silently enable allocation counters or ship in ordinary CPU/default builds.
- Nested allocator scopes cannot double-count or hide input ownership releases and missing operations.
- Nearest-frame native buckets must partition the tagged weight, preserve unknown/other weight and disclose label perturbation.
- Failed/rejected/excluded/no-child attempts must retain exact errors, pending sequence, UTC catalog admission and closed known lifetimes.

### Task1: Deferred model/collector cleanup

**Files:** scripts/phase8-build-drop-evidence.ps1, profile-phase8-build-drop.ps1, tests/phase8-build-drop-comparison.ps1 and new deferred regression; current-tool policy and method/review notes.

**Interfaces:** native model proof properties are a subset of real wire results; fixture source identity remains Read-Phase8BuildDropProtocol's responsibility. Ordinary collector supports one READY/END/PROOF window only.

- [x] Compare model proof fields to real native result shape; observe RED for invented source_digest.
- [x] Remove redundant comparison/model field and unreachable staged framing; run native protocol/source rejection, comparison and syntax checks; expect GREEN.
- [x] Repin only derived current-tool certificate; canonical PR48 replay remains110/12/132 with925 raw bytes unchanged; commit.

### Task2: Production assembly diagnostics

**Files:** Cargo.toml, src/pulldown.rs, pulldown/buffered.rs, new pulldown/assembly.rs, syntax.rs, lib.rs, examples/builder_requests.rs; new scripts/*builder-assembly*.ps1 and tests.

**Interfaces:** profile_prepared_builder(revision,source,events) returns owned SyntaxSnapshot and fixed assembly stats; builder-stack-labels changes only cfg_attr inline boundaries. Request wire ASSEMBLY,1 binds source/options/events/tree and8 named stat rows. Native buckets use original consumer_native module and build tag.

- [x] Add failing scope reconciliation/real-tree parity/early-fallback cases and protocol/artifact/bucket models; observe RED.
- [x] Implement fixed disjoint frames/tag/leaf/shallow/deep/finish scopes, request producer and opt-in symbol boundaries. Validate all-feature/default compilation and ownership proof.
- [x] Extend isolated fresh build/capture/replay pipeline for native control/labels and builder requests; preserve deadlines, lease, preflight failures and source/tool/PDB identities.
- [x] Freeze D, verify portable tools, collect4 native+9 request diagnosis captures. Record one source-level hypothesis after the evidence and commit prospective comparison before candidate code.

### Task3: One candidate and delivery

**Files:** one measured hotspot; docs/performance/2026-12-09-builder-assembly, new independent policy/replay/models, report/method/review, README/roadmap, four CI steps.

**Interfaces:** canonical replay reconstructs request scope tables/native partitions/ordinary CPU/resource verdict and all positive deltas from independently pinned raw inputs.

- [x] Add meaningful semantic/allocation regression for the selected hotspot; observe RED; implement minimally; relevant Rust tests/Clippy pass.
- [x] Freeze E and collect120 comparison captures once in fixed order. Accept only all gates; otherwise restore candidate runtime/tests exactly to D.
- [x] Archive all attempts/source/tool certificates and all deltas/increases; add corruption/recovery models and four named CI steps; full verification passes.
- [ ] Obtain one fresh strongest read-only review; grade all findings/declined items before one Important/Critical fix pass; retain all rulings/costs and new deferred Minors.
- [ ] Commit/push/Draft PR;6 final-head jobs/24 new-step successes; external proof; guard own-only cleanup preserving original siblings, lock and raw files.

Delivery proof is attached externally after final-head CI without a post-proof source commit.
