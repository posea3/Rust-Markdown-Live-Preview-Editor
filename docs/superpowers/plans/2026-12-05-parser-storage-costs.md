# Parser storage costs Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans inline, task-by-task. One final fresh reviewer; no implementer agents.

**Goal:** Fix ExpectedSpeedup text and reduce measured parser initialization/tree storage allocations while preserving public syntax behavior.
**Architecture:** Reuse constructor/builder/ownership diagnostics and windowless actual-host acceptance. Protocol4 preserves PR39 group/scan algorithms in both policies and selects an exact legacy parser-storage baseline.
**Tech Stack:** Rust1.90, vendored pulldown-cmark, stats_alloc0.1.10, PowerShell7.3/.NET7+.
**Spec:** docs/superpowers/specs/2026-12-05-parser-storage-costs-design.md

## Global Constraints

- Base5015832/PR39, inline codex/phase-08-parser-storage-costs, owned target/phase-08-parser-storage-costs; Draft above39/no merge.
- Preserve2605 old raw references/source/environment and lock A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87.
- No unsafe/packages/normal core-parser APIs/defaultSIMD/release/system setting changes; no event buffering/handshakes.
- Protocol4=PR39 baseline; strict1/2/3/native6 unchanged. V4 wire/graph equals V3; group/scan optimized in both policies.
- Complete12CPU+12allocation schedules, guards90s/1.5GB/5s, controls3/1 and reversed1MB1/0. Requests+bytes down in both allocation total pairs; retained budgets nonregress; each/median CPU increase<=31.25ms. Speedup needs both savings>31.25ms and median>=10%.
- Keep every outcome; runtime/reference fixes repeat complete affected captures. One final review/major RED→GREEN/full-suite pass, defer minors/no re-review.
- Final six CI jobs/all24 new results proof external to tested head; exhaustive decisions/minors before safe own cleanup.

## Review Focus

- Power-of-two/midpoint/overflow boundaries and empty/sparse/dense/huge inputs preserve valid indices, capacity bounds and baseline allocation meaning.
- Buffered children spill/pop/fallback/deep nesting preserve order, ownership, Clone/Debug/Eq, node layout and exact legacy request budgets without hidden frame inflation.
- Metadata strings/entities/escapes/tables/math/fenced code and malformed Unicode/CRLF preserve source ranges, every public metadata value and independent parser references.
- All four historical protocols reject cross-version/source/feature/work/retention corruption; single samples and warmups cannot disappear behind medians.
- Detailed constructor/builder/string partitions and diagnostic inventory bind every real attempt/outcome and cannot substitute profiled timings for ordinary CPU evidence.

## Task1 — diagnostic correction and baseline protocol

Files: scripts/phase8-edit-costs-evidence.ps1; edit-cost host driver/capture/tests; vendor optional storage policy; shared PS provenance/reader/auditor; new parser-storage protocol/model tests.
Interfaces: dynamic ExpectedSpeedup message; protocol4 handshake with V3 field counts/graph, PR39 baseline, parser-only policy scope; old versions untouched.
- [x] Correct the diagnostic directly; exercise both expected values through existing verdict behavior (no artificial prose unit test).
- [x] RED→GREEN V4 wire/graph/baseline/storage-policy tests and old-positive checks. Commit instrumentation only after full appropriate checks.
- [x] Freeze ordinary/allocation host and existing detailed parser binaries; capture baseline attribution across six parser fixtures and bounded host probes. Ledger measured selection before optimization.

## Task2 — measured parser storage changes

Files: vendor/pulldown-cmark/src/tree.rs and private growth tests; crates/mdedit-markdown/src/pulldown.rs/new private buffered builder and tests; profiling adapters.
Interfaces: legacy midpoint switch and builder switch, identical node/event APIs, original allocation-only instrumentation intervals.
- [x] RED midpoint capacity/request bounds at growth/overflow and sparse/dense boundaries; implement measured growth and GREEN vendor/reference suites.
- [x] RED small-child buffering allocation-call bound; test0/1/2/3/4/5/257 children, deep/malformed/Unicode/CRLF/metadata/fallback and independent references. Implement with legacy unchanged; GREEN full12 Rust checks and compatible PS.
- [x] Commit/freeze candidate; six-fixture detailed allocation profiles and ordinary controls plus bounded native6 edit/selection total/stages smokes. Retain every attempt.

## Task3 — actual-host matched evidence

Files: new dated parser-storage CPU/allocation/diagnostic archives, inventory/audit/model tests, report/README/roadmap/.gitattributes/CI.
Interfaces: strict V4 source/build/feature/work/capacity proofs, exact PR39 baseline budgets; fixed diagnostic inventories and constructor/builder/string partitions; four CI step names Parser storage protocol regressions / acceptance models / archive regressions / canonical evidence audit.
- [x] RED→GREEN malformed version/policy/feature/occurrence/heap/source/lifetime/prefix/inventory cases and all old positives.
- [x] Complete serial24process schedule from matched clean producer; compare against fixed gates, preserve all data and current tools without altering originals.
- [x] Publish all measured regressions and remaining metadata/string limitations, independent diagnostic membership/partitions and actual verdict; commit.

## Task4 — final review and delivery

- [ ] Fresh strongest-model read-only whole branch review vs5015832 with focus/spec/plan/rulings. Grade all findings/declines before edits.
- [ ] One Critical/Important RED→GREEN/full-suite pass; defer minors, no re-review; repeat affected full captures after runtime/reference fixes.
- [ ] Push Draft above39; verify exact-head push+PR threeOS sixjobs/all24 named steps. Save external proof without head changes.
- [ ] Collect every Ruling/cost and deferred minor; remove only owned scratch after absolute/plan/no-link guards; preserve siblings/rootlock.
