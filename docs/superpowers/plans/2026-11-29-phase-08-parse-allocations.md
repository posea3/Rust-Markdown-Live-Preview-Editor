# Phase 8 Editor Parse Allocations Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan inline. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Measure and reduce the actual editor streaming parse allocation cost, preserving semantics and public contracts.
**Architecture:** Optional outer System-allocation counters plus private streaming attribution; select a bounded storage/copy optimization from before data. Default release remains the latency control.
**Tech Stack:** Rust1.90/MSVC, stats_alloc0.1.10, PowerShell7.
**Spec:** `docs/superpowers/specs/2026-11-29-phase-08-parse-allocations-design.md`.

## Global Constraints

- Base `cbdd8e586274d5e248e536dc8f79820abc40ec7f`, branch `codex/phase-08-parse-allocations`; draft above PR25, no merges.
- Preserve full syntax/projection/Debug/const/clone/equality/Send/fallback contracts and existing scalar default; no persistent cache/API/grammar redesign or new unsafe client code.
- Pin optional stats_alloc0.1.10, preserve all existing dependency versions and old archives; root lock untracked, new snapshot and exact hashes.
- Distinguish normal latency, process-wide allocation-only counters, and per-next streaming attribution. Counters do not establish exact heap, bytes copied, foreign allocations or native latency.

## Review Focus

- Empty, Unicode/CRLF, large source chunks and old snapshots after edits retain exact text, ranges and revision ownership.
- Rare/owned metadata and all dialects retain full values, public const behavior, Debug format and independent clone ownership after compact storage changes.
- Malformed events preserve the first fallback and stop consumption; deep/wide trees retain order and bounded growth without state leaking across blocks/revisions.
- Counter scope boundaries preserve streaming and teardown costs; concurrent/process-global sampling, reallocation growth/shrink semantics and instrumentation overhead remain explicit.
- Completed counts survive interrupted/torn later records, warmups and mixed prefixes; partial/dropped calls never bias completed summaries and raw evidence reproduces every reported comparison.

## Task 1 — Attribute editor allocation work

**Files:** markdown manifest/private allocation diagnostic; ime-lab manifest/example counters; new allocation extractor/tests; new lock snapshot; CI.
**Interfaces:** ime-lab `allocation-profiling` installs stats_alloc System wrapper and emits outer records with six counters; `parse-allocation-profiling` also enables markdown streaming attribution. Inner ordered stages `source_text,parser_init,decode_events,syntax_and_parser_drop,source_drop,total`, six counters each. No per-event output; iterator-next uses fixed stack/Cell accumulators. Structural counts accompany completed calls outside attributed totals. Final aggregate end confirms completed records. Partial counters remain raw/censored, not completed summaries.

- [x] Write and observe RED for opt-in counters/streaming attribution and collector complete/torn/drop/warmup/negative cases; implement safe optional probes with calibrated allocator checks.
- [x] Verify full workspace and normal absence; freeze normal/allocation/detail binaries with source/lock/harness hashes and preserve before snapshot.
- [x] Serialize before cohorts and real interruption; audit counters/semantics and record exact optimization gate in this plan before changing production storage/copy behavior.

## Task 2 — Optimize the measured allocation bottleneck

**Attribution gate, b99abc7:**10MBedit real streaming parse1,077,589allocations/129,384reallocations;605,399,354allocation/growth bytes and261,008,507deallocation/shrink bytes. Detailed totals match all300counter values across the five actual outer fixtures. Syntax/parser teardown accounts for991,371allocations and344,046,567allocation/growth bytes.1,982,739nodes have2,679,441child slots and301,720nonempty metadata values; each node128bytes, metadata88bytes. Child slots alone account for342,968,448bytes. Source preparation10,485,856bytes/15reallocations is smaller and remains measured future work.

**Selected candidate:** private absent metadata uses no allocation; nonempty metadata owns a Box. Preserve existing public const accessor and exact Debug representation, canonical None equality and independent owned clones. Candidate48-byte nodes would save214,355,280child-slot bytes while adding26,551,360metadata bytes and301,720allocation calls on this fixture. Confirm actual results; do not present byte savings as fewer calls or universal speed gains. Add a real128plain-paragraph AST retained-request budget<=48,000bytes with a calibrated allocator (current storage predicts81,920), plus const/None/owned-clone/Debug contracts; mutate storage and metadata to demonstrate failure.

**Control refinement:** original b99abc7 cohorts remain immutable. Add metadata-dense1,000,010byte source (250,000references+definition), no-layout1/5 in normal/allocation/detail before/after. Its before binaries receive a separate source identity; unchanged old fixture source bodies retain their content. Add normal10MB no-layout1sample controls to match instrumentation layout and use added-control before binary for ABBA. Keep any dense/small regressions and assess their tradeoff before final acceptance.

**Files:** only the production storage/source path selected by Task1, focused work/semantic tests, any frozen oracle needed to preserve the public representation.
**Interfaces:** existing `MarkdownParser::parse` and public SyntaxNode/DocumentSnapshot contracts remain unchanged. Before values and request counts choose the exact work bound; no wall-clock CI assertion.

- [x] Refine with measured category/size/call counts, then write a failing consumer-visible storage/work bound and complete const/Debug/owned-value tests.
- [x] Implement the smallest selected change; targeted mutations must break semantic/work assertions, then restore.
- [ ] Run default/all-feature fmt/check/clippy/doc/examples/workspace/vendor/extractor checks; freeze optimized normal/allocation/detail identity. Report saved bytes and any added calls/small regressions.

## Task 3 — Evidence and stacked integration

**Files:** docs/phase-08-parse-allocations.md; docs/performance/2026-11-29-parse-allocations raw data/audit/identities; README/roadmap links.
**Interfaces:** unchanged fixture/generator/policy/options and bounded protocol. Preserve normal vs allocation vs internal scopes; pair immutable before/after cohorts and normal ABBA controls.

- [ ] Serialize after/ABBA cohorts; independently recompute completed summaries/counter sums, compare all semantic digests and validate actual guards/warmups/censors.
- [ ] Publish portable raw evidence, report and limits, including unfavorable observations and added instrumentation/dependency/storage costs.
- [ ] One fresh read-only whole-branch review; one Critical/Important RED→GREEN/full-suite fix pass. Push stacked draft above #25; verify final-head push/PR three-OS CI. Final review/CI status lives in PR and ignored ledger, without status-only source commits.
