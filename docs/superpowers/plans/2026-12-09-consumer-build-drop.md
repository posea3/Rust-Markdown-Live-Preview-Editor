# Consumer/build/drop CPU Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** Repair the two deferred validators, isolate real tree-build/drop CPU, and evaluate one optimization.

**Architecture:** Feature-only prepared events enter the same production builder. A controlled child retains each result through a CPU END handshake; a separate route destroys a uniquely owned tree. Ordinary full parse remains independently measured.

**Tech Stack:** Rust, native PowerShell, GitHub CI.

**Spec:** docs/superpowers/specs/2026-12-09-consumer-build-drop.md

## Global Constraints

- Windows64, PowerShell >=7.3, pinned Cargo.lock, offline builds.
- Historical raw files are immutable; current-tool certificates may be repinned.
- One candidate, prospective ABBA, >=3% parse improvement both sizes and >=2/3 wins; constructor nonregression, nine resource nonincrease fixtures.
- No cross-batch CPU subtraction; no clocks/counters in the default parser.
- Stacked Draft PR, six exact-head CI jobs, external attestation before owned scratch cleanup.

## Review Focus

- Empty/malformed IDs fail before registering a failed-start identity (task 1).
- A reduction cannot hide another capacity increase or a semantic count change (task 1).
- Unicode ranges and unbalanced events use the exact production fallback (task 2).
- Reordered/duplicated CPU windows or early destruction invalidate evidence (task 2).
- Excluded/failed attempts, source mismatches and candidate rollback remain visible (task 3).

### Task 1: Deferred validators

**Files:** scripts/phase8-growth-copy.ps1, scripts/phase8-stack-evidence.ps1, their scripts/tests cases, transitive inventory certificates.
**Interfaces:** Register-Phase8GrowthCopyAttemptIdentity and Get-Phase8StackAllocationComparison retain signatures.

- [x] Write malformed/empty-ID and independent retained-capacity regression cases.
- [x] Run both scripts; expect current implementation to fail new assertions.
- [x] Require canonical lowercase 32-hex IDs before HashSet mutation; distinguish semantic equality from per-field retained nonincrease.
- [x] Run regression and historical canonical audits; expect unchanged archived verdicts.
- [x] Commit validated changes without Cargo.lock.

### Task 2: Direct CPU protocol and diagnosis

**Files:** crates/mdedit-markdown/{Cargo.toml,src/lib.rs,src/pulldown.rs,examples/consumer_cpu.rs}, scripts/*consumer*.ps1, scripts/tests/*consumer*.ps1.
**Interfaces:** build_prepared(revision, source, events) -> SyntaxSnapshot behind consumer-kernel; Read-Phase8ConsumerWorkload validates ordered per-iteration windows.

- [x] Add parity/fallback tests and protocol fault models; run to observe failure.
- [x] Implement the shared-builder adapter, distinct build/drop tags, and outside-window preparation/proofs.
- [x] Implement fresh build/capture provenance, deadlines, identity, bounded memory and disjoint CPU aggregation; test missing/reordered windows and altered source/proofs.
- [x] Freeze diagnostic source and collect baseline build/drop CPU at both sizes before selecting a candidate.
- [x] Commit diagnosis and a prospective schedule with the selected candidate rationale.

### Task 3: One optimization and complete evidence

**Files:** one measured hotspot, docs/performance/2026-12-09-consumer-build-drop, new evidence reader/tests, .github/workflows/ci.yml.
**Interfaces:** Canonical archive replay reconstructs CPU, resource and candidate verdicts from pinned raw inputs.

- [x] Add the candidate's semantic regression, run it, implement the smallest diagnosed change and run relevant Rust suites.
- [x] Freeze candidate source and run the prospective CPU/resource/stage comparison once; retain failures and explicit recovery.
- [x] Accept only all gates, otherwise restore runtime changes exactly; preserve diagnosis and candidate source IDs.
- [x] Archive immutable raw inputs, implement canonical replay and corruption models; add four named CI steps.
- [x] Run full relevant Rust/PowerShell checks, request one fresh final review, grade all findings before one Important/Critical fix pass, record deferred minors and rulings.
- [ ] Commit/push, open stacked Draft PR, verify six exact-head jobs and four new steps (24 successes), attest in PR body, then guarded own-only scratch cleanup.

The delivery checkbox is attested externally in the Draft PR body after exact final-head CI and guarded cleanup, preserving the rule against a post-proof source commit.
