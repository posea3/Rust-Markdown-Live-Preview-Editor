# Build/drop native stack Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close three deferred checks, measure native build/drop stacks and evaluate one data-grounded optimization.

**Architecture:** Shared production builder consumes prepared event batches; AST drop owns complete prebuilt batches. An isolated sampler and pinned fresh builders preserve source/tool/process provenance. Ordinary CPU determines acceptance.

**Tech Stack:** Rust, PowerShell, VerySleepy0.91, GitHub CI.

**Spec:** docs/superpowers/specs/2026-12-09-build-drop-native.md

## Global Constraints

- Windows64; PowerShell>=7.3; pinned untracked Cargo.lock; offline builds.
- Native build16/drop64 at1MB and build1/drop4 at10MB;3-second sampler;100 samples;>=0.2 tagged seconds;<=5% unresolved;1.5GB peak.
- Four diagnosis profiles precede one candidate;106 prospective comparison captures; fixed CPU/resource gates in spec.
- Original raw files never change; only current-tool/derived certificates may be repinned.
- Inline, one fresh final reviewer, one Important/Critical TDD fix pass; defer new Minors.
- Stacked Draft PR; six exact-head jobs and24 new-step successes before external attestation and guarded cleanup.

## Review Focus

- A matching tree proof cannot conceal changed raw events in another group (task1).
- A90/180 guard cannot be transplanted between controller generations (task1).
- Prepared batches cannot exceed memory bounds or destroy built results before END (task2).
- Sampler failure/zero coverage/mismatched PDB cannot certify a native profile (task2).
- Failed/rejected/retried/excluded attempts cannot conceal reordered or overlapping work (task3).

### Task1: Deferred validation

**Files:** phase8-consumer.ps1/evidence.ps1/tests, experiment/method docs and current-tool policies.
**Interfaces:** Get-Phase8ConsumerGuardSeconds(controller,repository), normalized event-proof comparison across all relevant results.

- [x] Add failing cross-group event count/digest and swapped/unknown guard-controller cases; run RED.
- [x] Implement generation binding from pinned Git collector source, normalized proof equality and constructor32 prose.
- [x] Run consumer models and historical audits; expect original158/960 verdict unchanged; commit.

### Task2: Native production phases

**Files:** examples/consumer_native.rs; scripts/*build-drop*.ps1; shared stack route/producer validators and tests.
**Interfaces:** NATIVE,1 framed ready/end/proof protocol with batch/source/event/tree identity; symbol producer consumer_native and tags mdedit_stack_build_work/mdedit_stack_drop_work.

- [x] Add batch-boundary/ownership and protocol/artifact/native tag failure tests; observe RED.
- [x] Implement prepared batches, exact source/build/PDB/tool verification, deadlines/memory/cleanup, preflight rejection and sampler guards.
- [x] Freeze diagnostic source; restore pinned portable sampler; collect four profiles; preserve failed calibrations if any.
- [x] Identify one measured path, record source-level hypothesis and prospective comparison before changing runtime code; commit.

### Task3: Candidate and delivery

**Files:** one actual hotspot; docs/performance/2026-12-09-build-drop-native, reader/models, report/review and CI.
**Interfaces:** canonical replay reconstructs all comparisons and verdict from independently pinned raw records.

- [x] Add candidate semantic regression and observe RED; implement minimally; run relevant Rust suite/Clippy.
- [x] Freeze source and execute106 comparison captures once. Accept only all gates, otherwise restore runtime exactly.
- [x] Archive every attempt and all deltas/increases; add corruption/recovery models and four named CI steps.
- [x] Run full checks; obtain one fresh strongest read-only review; grade every finding/declined item before one Important fix pass; record Minors and rulings.
- [ ] Commit/push/Draft PR; verify six exact-head CI jobs and24 new-step successes; attest externally; guard own-only cleanup and preserve lock/siblings/raw files.

Delivery proof is recorded in the PR body after final-head CI, without a post-proof source commit.
