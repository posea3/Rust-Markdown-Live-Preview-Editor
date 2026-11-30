# Phase8 Builder Allocations Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans inline. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Attribute remaining parse builder requests, select a bounded child-vector optimization and explain remaining Phase8 work.
**Architecture:** Fixed explicit optional counters around payload/children/stack; subtract existing metadata-string totals from payload, partition the residual, traverse shapes after timing. Existing protocols stay intact.
**Tech Stack:** Rust1.90/MSVC, PowerShell7, crop0.4.3, pulldown-cmark0.13.6, stats_alloc0.1.10.
**Spec:** `docs/superpowers/specs/2026-11-30-phase-08-builder-allocations-design.md`.

## Global Constraints

- Base68de340; codex/phase-08-builder-allocations; draft above28, no merges. Continue existing checkout inline, one final fresh reviewer.
- No unsafe/dependencies/version/cache/arena/grammar/layout/API changes. Root lock untracked/unchanged; old tools/archives immutable.
- Normal timing, allocator-only and detailed requests separate. Preserve adverse observations and do not claim exact heap/copied bytes/native latency.

## Review Focus

- Empty, one/two-child, wide and Unicode/CRLF nodes retain values/order and const/clone/Debug ownership contracts; no node-size increase.
- Payload/string attribution stays exclusive, observers remain independent under early fallback and iterator/parser teardown is residual work.
- Interrupted final CRLF bytes and malformed confirmed prefixes retain earlier complete calls while rejecting invalid bounds/order/identity.
- Before/after per-frame distributions include warmups and controls; changed capacities explain retained requests without silently changing semantics.
- Rare wide containers and noisy normal timing remain visible; measured hints must not become a two-pass or cached parser.

## Task1 — instrument builder and collect strict records

**Files:** pulldown.rs/allocation.rs/new builder.rs, ownership.rs total accessor; new builder extractor/tests/EOL runner and CI.
**Interfaces:** preserve build_snapshot/node_from_tag/event wrappers; add explicit optional builder counter to private builder. Six ordered builder metrics with6Stats,9shape values and completion, linked to existing numeric syntax residual and parent completion.

- [x] Counter/partition/independent-observer tests RED; implement feature-only payload/children/stack scopes and once-per-parse string subtraction. Default conversion/drop behavior unchanged. Expected: full syntax/reference and early-fallback tests PASS.
- [x] Collector tests RED then strict parsing/partition/prefix bounds/CRLF/torn recovery GREEN under LF/CRLF. Commit instrumentation and freeze three before binaries.

## Task2 — before gate

**Files:** new performance archive/Cargo.lock.snapshot, frozen binaries in owned temporary directory.
**Interfaces:** same fixture/harness/runner/lock across modes/variants; detail totals equal allocator-only; child requests/slots explain retained capacity.

- [x] Capture six before fixtures in all3modes, actual guarded interruption; record exact source/binary identities and measured candidate gate. Expected: semantic and numeric controls agree before production changes.

## Task3 — measured child capacity

**Files:** syntax.rs and resource/semantic tests, selected bounded hint only.
**Interfaces:** retain node layout and push_child/public contracts; no exact per-parent pre-count or extra traversal in normal builds.

- [x] Choose hint from Task2 distribution, write resource bound failing on old policy and empty/wide/clone tests. Observe RED; implement minimal hint, observe GREEN and old-hint mutant failure. Full workspace/default+all features/static/vendor/examples pass; commit and freeze after.

## Task4 — evidence and integration

**Files:** new portable archive/auditor/identity helper/integrity tests/report; README/roadmap/CI.
**Interfaces:** existing main/ABBA protocol; new builder partition and per-frame shapes, retained child-capacity model, provenance/pins/membership. Source fields unchanged except selected implementation; final tools pinned separately.

- [x] Capture after/ABBA; derive/audit all figures including adverse samples and actual interruption. Original+adversarial evidence and prior suites pass.
- [ ] Publish report and remaining-stage roadmap; one fresh full-range review, one Important/Critical test-first fix pass, defer Minor. Draft above28, verify6exact-head CIjobs/new steps, collect rulings/minors, remove only owned temporary directory.
