# Phase 8 Parser Initialization Allocations Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans inline. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Attribute and reduce remaining source flattening and parser initialization requests in the editor path.
**Architecture:** Feature-gated safe stats_alloc snapshots on actual vector allocation operations; exact constructor totals with an exclusive residual. Preserve three matched build modes and the existing streaming path; choose bounded reservation changes from measured before data.
**Tech Stack:** Rust1.90/MSVC, pinned pulldown-cmark0.13.6/stats_alloc0.1.10, PowerShell7.
**Spec:** `docs/superpowers/specs/2026-11-29-phase-08-parser-init-allocations-design.md`.

## Global Constraints

- Base06a4a9ca564099918a243ea10892cd11474eb64b; new codex/phase-08-parser-init-allocations branch, draft above26, no merges.
- Preserve semantics, ranges, revision/snapshot ownership, public const/Debug/clone/Send contracts, scalar scanning and compact syntax storage. No caches, grammar changes, new unsafe code or dependency version changes.
- Keep old evidence immutable, root lock untracked; freeze three matched modes. Separate normal time from instrumented requests; do not equate requests with exact heap or native latency.

## Review Focus

- Huge sparse and near-capacity documents: reservation changes must have explicit request/time tradeoffs, no source-byte blanket reservation that silently inflates plain text (Task2 controls and bounds).
- Empty/Unicode/CRLF and edits crossing rope chunks: flattening preserves bytes and old snapshots (Task2 semantic/resource test).
- Inline-produced nodes after the first pass, deeply nested lists, tables and owned metadata: internal counters must not mutate syntax or become claims about the final owner (Task1 profile interval tests, Task2 upstream oracle).
- Default versus combined diagnostic features: no diagnostic allocations inside measured categories, no records in normal builds, six signed/unsigned counters and totals consistent (Task1 feature matrix).
- Torn/interrupted telemetry and provenance: only confirmed records contribute, malformed/orphan/duplicate identities fail, raw evidence and hashes independently reproduce all comparisons (Task1 collector and Task3 archive audit).

## Task 1 — Constructor allocation attribution and before gate

**Files:** vendor/pulldown-cmark optional allocation module/tree/parse/lib/manifest; markdown allocation feature/emitter; profile example flags; scripts/extract-phase8-init-allocations.ps1 and tests; lock snapshot.
**Interfaces:** `Parser::mdedit_init_allocations()` under optional mdedit-allocation-profiling returns Copy stack data: exclusive tree_nodes,tree_spine,storage_vectors,other,total Stats and source/node/vector capacities. Existing six parse stages unchanged. New init-metric/init-shape/init-end records associate by call ID, emit outside measured totals, and require a complete existing parse attribution. Existing extract-phase8-allocations ignores distinct init-* prefix. New extractor outputs init-allocations.csv,init-shape.csv,init-censored.csv and summary.

- [x] Write collector complete/torn/signed/sum/orphan/duplicate/interval tests, observe missing behavior RED. Add feature-gated vendor tests calibrating actual allocations and matching constructor categories/outer totals without changing capacities.
- [x] Implement fixed-size bookkeeping, emitted after measured scopes; run collector/default/featured tests and workspace suite. Expected: all PASS, no default init records, constructor sums exact.
- [x] Commit instrumentation-only source; freeze normal/allocation/detail and hash all identities; serialize before six-fixture cohorts and intentional interruption. Expected: zero fallbacks, semantic identity across modes, detailed totals equal allocation-only outer values. Record measured gate here before production changes.

## Task 2 — Measured bounded optimization

**Gate, e514a9e:** actual10MB edit constructor243,500,832 requested growth bytes: tree240,000,000 (98.56%), spine32, storage vectors3,155,968, residual344,832. Tree2,758,593 live nodes of48bytes reserves5,000,000 slots; source heuristic starts312,500 and grows four times. Plain Unicode2,666,666byte edit has only3nodes but83,333slots (3,999,984bytes); every fixture reserves128unused links in the constructor. Source flattening10MB edit requests10,485,856bytes with15reallocations; load requests16,777,312bytes with14reallocations. All62 completed detailed constructors partition their outer counters; actual one-second censor has no completed constructor.

**Selected candidate:** exact-capacity Document and Snapshot text flattening via byte_len/chunks, leaving slice/inverse paths outside this slice. Start parser tree at128nodes and links with Vec::new(), using ordinary geometric Vec growth thereafter. Expected tradeoff: more node/vector growth calls; power-of-two final tree may be up to roughly5% larger for measured1MB/dense controls (524288/1048576slots versus500000/1000000). Test sparse and empty constructor<=8192requestedbytes (excluding optional legacy timer mode), mixed10MB constructor<=215,000,000bytes; exact text flatten has0reallocations and <=source length+512requestedbytes. Compare after normal timings and all controls before acceptance; do not claim universal improvement or a bound on arbitrary input density. Include pure source-byte boundaries and full upstream event/range oracle.

**Files:** core document text flattening; parser first-pass/tree reservation selected by Task1; resource and semantic integration tests.
**Interfaces:** Document::text()/DocumentSnapshot::text() remain String; Parser constructors/events/ranges unchanged. Resource bounds pin useful work (reallocations/retained request bytes) rather than private source text or wall clock.

- [x] From the before gate set resource bounds for flattening and parser sparse/dense/mixed reservation. Observe RED for current production paths; include empty, chunked Unicode/CRLF old snapshots and capacity boundaries.
- [x] Implement exact-capacity safe flattening and the smallest accepted reservation adjustment. Expected: targeted bounds PASS; upstream event/range and full four-dialect SyntaxSnapshot oracle PASS. Mutation restores old reservation/flattening and fails the corresponding bound.
- [x] Run workspace default/all-feature, vendor scalar/SIMD, fmt/check/clippy/doc/examples and all PowerShell suites. Commit, freeze optimized binaries. Expected: PASS, unchanged source/fixture/policy/lock identities.

## Task 3 — Reproducible evidence and integration

**Measurement refinement:** add confirm10-a1/b1/b2/a2 normal10MB ABBA controls, each no-layout0warmup/1sample/90s/1.5GB. The initial10MB timing differs widely and1MB ABBA has overlapping ranges and an unfavorable B1. Archive all21cohorts/45fixture files; extend exact audit membership and semantic pairing. Allocation reduction is the selected work objective; normal timing inference remains bounded by these observations.

**Final review refinement:**29extractor cases run from LF and CRLF source copies, with effective fixture mutations checked. Audit all26captured source hashes against historical Git blobs and8tool hashes against current files, allowing captured LF/CRLF representation and explicitly requiring historical commits (CI fetch-depth0). Match ABBA metadata to its primary fixture/variant/sample; reject confirmed document begin without required mode. Archive integrity suite: valid+7mutations. Focused snapshot multi-KiB cross-chunk replacement remains a deferred Minor; no production contract bug was found.

**Files:** docs/phase-08-parser-init-allocations.md; docs/performance/2026-11-29-parser-init-allocations raw records, portable audit and identities; roadmap/README/CI steps as needed.
**Interfaces:** same cohorts/guards as spec; independent validation recomputes six-counter partitions, matched three-mode comparisons, semantic digests, exact sample membership and source/binary mapping.

- [x] Serialize after and normal ABBA; retain actual interruption. Expected: raw evidence supports every reported number, no partial timings included as complete.
- [x] Publish report with costs/limits and portable audit; test evidence mutation rejects missing samples, counter partition and provenance mismatch. Expected: all PASS and original evidence hashes unchanged.
- [ ] One fresh whole-branch review; regrade first, one Critical/Important RED→GREEN/full-suite fix pass. Push and create draft above26, verify final-head push and PR three-OS CI; preserve rulings/minors then remove only this plan's temporary workspace. Expected: six CI jobs pass at exact final SHA, no merge.
