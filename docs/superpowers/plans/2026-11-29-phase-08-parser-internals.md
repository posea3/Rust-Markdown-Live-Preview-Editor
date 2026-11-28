# Phase 8 Parser Internals Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Attribute and reduce measured parser initialization/decoding costs while preserving upstream behavior.
**Architecture:** Same-version licensed vendor copy with a registry test oracle; optional bounded aggregate diagnostics; local changes selected after attribution.
**Tech Stack:** Rust 1.90 MSVC, pulldown-cmark0.13.6, PowerShell7.
**Spec:** `docs/superpowers/specs/2026-11-29-phase-08-parser-internals-design.md`.

## Global Constraints

- Base `1e9cee7712ad8c401c1d6f09dde8a73d13496f11`, branch `feature/phase-08-parser-internals`, draft above #24; no merges.
- Preserve full syntax/event/offset/metadata/fallback/reveal values and normal streaming; no public parser API changes or persistent revision/config cache.
- Pin vendor0.13.6 and keep untouched registry0.13.6 as test oracle; retain license/provenance; root lock untracked, new snapshot alongside new evidence, old archives unchanged.
- No normal clocks/logs or timing assertions; retain existing auto-traits (Send; upstream tree is not Sync). Feature observations have explicit timer/buffering costs and nested inclusive scopes.

## Review Focus

- Unicode/CRLF, empty/huge single lines, deeply nested inline delimiters, rare options and malformed syntax retain complete event ranges/metadata and fallback/early-consumption behavior.
- Reused allocation or delimiter state must be cleared between blocks, preserve original precedence and remain bounded on adversarial distinct delimiters/brace contexts.
- Same-version source vendoring must preserve callback order, iterator exhaustion/drop behavior, public traits and independently test against untouched upstream rather than a shared modified parser.
- Diagnostic aggregate phases must preserve completed observations and conservative censors under early drop, warmups, mixed marker prefixes and torn writes; nested metrics are not additive or normal latency.
- Matching cohorts must retain semantic digests, source/lock/binary identities, limits, small regressions and replacement/instrumentation costs; no native or universal speed claims.

## Task 1 — Attribute vendor work

**Files:** vendor/pulldown-cmark; mdedit-markdown manifest/parser/reference tests; optional profile module; scripts/extract-phase8-parser.ps1 and tests; new dependency snapshot.
**Interfaces:** opt-in `parser-internals-profiling` includes parse-profiling and vendor `mdedit-profiling`. Aggregate metrics `init_total,init_setup,block_scan,line_scan,event_next,inline_pass1,emphasis,emit_event`, each ns/calls. Ordered init/decode begin/metric/end records identify one vendor call within an outer parse invocation; interrupted phases have no invented aggregate durations. Original registry parser is the full-value oracle.

- [ ] Observe missing diagnostics/collector RED; add same-version vendor/provenance and upstream oracle, bounded feature-only inclusive metric scopes and collector interruption tests.
- [ ] Verify normal absence, full-value/iterator/callback equality, marker association and existing Send traits; freeze instrument-only normal/profile binaries and new lock identity.
- [ ] Serialize before/replacement-control cohorts, audit attribution and refine exact optimization/tests before changing algorithms.

## Task 2 — Measured optimization

**Files/interfaces:** refine from Task1 measurements before implementation; restrict changes to measured local parser state/scans/allocation, preserving full upstream semantics.

- [ ] Add full upstream/reference values, adversarial state-reset cases and deterministic work/allocation bounds; observe old/missing behavior RED.
- [ ] Implement selected change; targeted semantic/work mutation must fail, then restore.
- [ ] Run default/all-feature workspace, fmt/check/clippy/rustdoc, examples, vendor tests, collectors and release variants; freeze optimized identity; add relevant CI checks.

## Task 3 — Evidence and integration

**Files:** docs/phase-08-parser-internals.md; docs/performance/2026-11-29-parser-internals raw data/audit/manifests; roadmap/README links.

- [ ] Serialize matching after/control/interrupted runs and audit raw summaries, inclusive metrics, full semantics and phase associations including warmups.
- [ ] Publish complete raw evidence/report, including regressions/limits/remaining work.
- [ ] One fresh whole-branch review; one Important fix pass with RED→GREEN/full suite; draft above #24 and final-head push/PR three-OS CI.

Review and final CI outcomes live in the PR and ignored ledger, avoiding status-only source commits.
