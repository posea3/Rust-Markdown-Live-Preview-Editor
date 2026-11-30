# Phase8 Metadata Ownership Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans inline. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Resolve cross-chunk coverage and reduce measured metadata string allocation requests without semantic changes.
**Architecture:** Explicit feature-gated observer arguments to private builder functions; fixed per-field/representation counters. Preserve unfeatured before behavior and existing diagnostics; choose ownership consumption after the before gate.
**Tech Stack:** Rust1.90/MSVC, crop0.4.3, pulldown-cmark0.13.6, stats_alloc0.1.10, PowerShell7.
**Spec:** `docs/superpowers/specs/2026-11-30-phase-08-metadata-ownership-design.md`.

## Global Constraints

- Base09ec3f05f334687bf3d991c8524a772566e4e804; codex/phase-08-metadata-ownership; draft above27, no merges.
- No unsafe/dependency/version/cache/grammar/layout/vector-policy changes. Preserve text/snapshots, metadata values/ownership/ordering and parser API/traits/fallback semantics. Root lock stays untracked; preserve old archives.
- Separate normal time from allocator-only and detailed request diagnostics; no exact heap, copied-byte or native latency claim.

## Review Focus

- Replacement crosses actual crop chunk boundaries and inverse edits retain both old and edited snapshot text/revisions (Task1).
- Borrowed, inlined and boxed metadata of every string field, including empty/Unicode/escaped/link/image values, remain exact and independently owned after source/parser drop (Tasks2/3).
- Early fallback/nested independent invocations do not mix observers or consume later events; no TLS/global diagnostic observer (Task2).
- Diagnostic output/shape enumeration does not contaminate attributed totals; default before behavior and scalar policy stay intact, capacity changes are explicitly modeled (Tasks2/3).
- Interrupted/torn telemetry, both script EOL styles, provenance and paired confirmation drift remain strict without losing earlier completed calls (Tasks2/4).

## Task1 — Complete cross-chunk replacement coverage

**Files:** core document unit tests; markdown source_flatten_allocations integration test.
**Interfaces:** existing Document/DocumentSnapshot/apply/inverse and rope chunks; no production API changes.

- [x] Add30KB replacement at45000..75000 of a1.5MB Unicode/CRLF document, with30KB replacement. Core unit asserts the edited range spans>=4actual chunks, exact text and snapshots across forward/inverse; feature integration preserves0realloc/+512request-byte budget on old/edited/restored revisions.
- [x] Run focused tests; narrow-range and old generic-flatten mutants must fail, restore and run workspace suite. Expected: all PASS after restoration, deferred coverage resolved. Commit.

## Task2 — Attribute metadata conversion and freeze before gate

**Files:** markdown private ownership module and builder observer hooks; allocation emitter; new ownership extractor/tests/EOL runner; shared fixture helper if needed; lock snapshot and CI.
**Interfaces:** per-parse observer, no TLS. Ordered ownership-begin with declared count,at most39nonzero ownership-metric rows,ownership-end inside the completed alloc call, emitted outside totals. Each row: call,field,representation,calls,input_bytes,output_capacity and six counters. Old alloc/init protocols unchanged. Collector requires confirmed parent completion and checks summed unsigned counters are subsets of syntax residual, with malformed/orphan/torn/unknown-start tests.

- [x] Add focused counter/observer and collector tests; observe missing behavior RED. Implement feature-only probes, maintaining default before conversion expressions and drop order. Expected: field/class counts correct and distinct invocations isolated; default no markers.
- [x] Freeze same-harness normal/allocation/detail before executables at an instrumentation-only commit. Capture guarded six-fixture cohorts; include boxed-heavy control if needed, actual interruption and exact identities. Expected: detailed totals equal allocation-only counts; all semantics/constructor sums and fixture bytes match. Write measured gate here before production changes.

## Task3 — Consume measured owned metadata

**Before gate f90a80c:**10MBedit has43,103boxed display-math strings (560,339bytes) copied again;43,103borrowed fenced infos retain344,824bytes for172,412content bytes. Dense250,001footnote labels retain2,000,008bytes for250,001bytes. All372main before detailed/actual-streaming counters match. Select consuming CowStr::into_string: Boxed pointer reuse across every metadata string field; borrowed/inlined independent owned values. Expect10MB43,103fewer allocations and172,412retained bytes saved; dense1,750,007retained bytes saved. Counts/capacities, not a universal CPU claim, are the optimization gate.

**Interruption observation:** the1s control terminated at2.59s after one fully observed parse, during subsequent untimed metadata work. Retain its completed scopes and zero fabricated parser censors. Main before/after comparisons exclude this interrupted cohort; synthetic partial/torn cases cover interrupted conversion frames.

**Files:** private production metadata conversion; ownership/semantic/resource tests.
**Interfaces:** consume CowStr::into_string where justified; source-independent public String metadata unchanged. Observer remains explicit; no state cache.

- [x] Choose exact resource bound from Task2; test boxed buffer reuse and borrowed/inline owned values across all fields, value ordering/clone/source-drop. Observe old-path RED.
- [x] Implement only selected ownership consumption; restoration/corruption mutants fail independent resource/semantic assertions. Expected: measured allocation/capacity reductions, no grammar/range/fallback changes. Full default/allfeature/static/vendor/public-example checks pass. Commit and freeze after.

## Task4 — Reproducible evidence and integration

**Files:** new performance report/archive/auditor/integrity tests; README/roadmap/CI links.
**Interfaces:** matched before/after source/fixture/protocol and normal ABBA; source/tool canonical identities, exact membership, ownership partition and capacity/request models; old archive checks remain unchanged.

- [x] Capture after and confirmation; derive all comparisons from confirmed raw records. Validate original and adversarial evidence, source/tool pins and confirmation→primary identity. Expected: no fabricated partial data, raw evidence supports all favorable/unfavorable claims.
- [ ] Publish report and portable archive. One fresh whole-branch review; regrade once, one Important/Critical RED→GREEN/full-suite fix pass; defer Minor. Push draft above27 and verify final-head six CI jobs including new suites on eachOS. Preserve rulings/minors, delete only this plan's temporary directory.
