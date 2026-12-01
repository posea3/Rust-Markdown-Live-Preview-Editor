# Phase8 Parse Latency Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans inline. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix deterministic CSV ordering and measure/optimize the cause of1MB parse latency adversity.
**Architecture:** Numeric stable storage frame export; separate normal parse/drop kernel and coarse streaming clocks; controlled storage-policy factorial before a measured production change.
**Tech Stack:** Rust1.90/MSVC, PowerShell7, existing crop/pulldown fixtures/lock.
**Spec:** `docs/superpowers/specs/2026-12-01-phase-08-parse-latency-design.md`.

## Global Constraints

- Base321cd94; codex/phase-08-parse-latency; inline/one fresh final reviewer/draft above30. No merges or machine-wide profiling/power changes.
- No unsafe/dependencies/default SIMD/public API/grammar changes. Preserve metadata/resource contracts,48-byte measured node size and root untracked lock. Old raw logs stay immutable.
- Separate normal wall timings, stage diagnostics and process CPU; counterbalance and retain adverse data.

## Review Focus

- Numeric call IDs beyond9 and multiple fixtures/pending calls retain stable order without promoting incomplete rows.
- Streaming clocks execute the same iterator/fallback and ownership path; all feature combinations have explicit precedence and no normal-build probes.
- Parse/drop intervals exclude digest/output; prepared-snapshot measurements are distinguished from full-pipeline cold setup.
- Counterfactual builds vary only declared syntax policies with one source path; code-layout/process noise cannot be presented as a proven CPU root cause.
- Evidence rejects corrupt/missing/duplicate/torn membership and validates each sample/semantic identity, not just favorable medians.

## Task1 — requested CSV order

**Files:** scripts/extract-phase8-storage.ps1; new scripts/tests/phase8-storage-order.ps1; current archive tool pins/derived frame ordering; CI.
**Interface:** Numeric ascending call IDs per existing fixture/process order; censored identities remain incomplete.

- [x] Write fresh-process numeric/multi-fixture/pending ordering test; old RED then UInt64 order GREEN for12calls/2fixtures/1pending/3processes. Old archive All9 audit passes with current pin and derived ordering refreshed; raw logs unchanged.

## Task2 — latency measurement and reproduction gate

**Files:** mdedit-markdown Cargo/features/pulldown streaming profile; parse_latency example; new guarded runner, parser/validator/tests and portable archive.
**Interfaces:** streaming-stage call record has source_text/parser_init/stream_tree/source_drop/total nanoseconds emitted after frozen intervals. Focused CSV has one semantic header and ordered warmup/sample parse/drop rows. Runner records exact roles/policies/cohorts and process observations.

- [x] Instrumentation/CLI/collector tests RED→GREEN, explicit feature precedence and streaming/fallback equivalence. Freeze normal/stage kernels for four declared policies from a fixed owned source path. Streaming library tests and combined-feature precedence pass; LF/CRLF protocols cover 26 cases each.
- [x] Capture counterbalanced1MB policies, unchanged controls and normal original pipeline ABBA. Validate identities and semantic digests. State which hypothesis the evidence supports and extend Task3 with exact code/tests before production edits. The four-policy experiment does not reproduce a persistent storage-policy penalty; the report preserves the earlier adverse observations and causal limits.

## Task3 — measured optimization

**Gate:** No guessed rewrite. Choose a measured hot path, record its effect on latency/resources and implementation contract, then test RED→GREEN. Rejected hypotheses stay documented.

- [x] Evaluate the selected candidates against matched normal before/after and pipeline controls; retain only a demonstrated improvement. Explicit inline, outlined insertion and package codegen-units1 candidates all failed the predeclared gate, so no production tuning is retained (ledger ruling). Improve the measurement kernel instead: default batch output, explicit between-output comparison and inherited owned-process affinity. Full source/static/vendor/examples and compatibility suites pass.

## Task4 — evidence, review and integration

- [x] Publish favorable/adverse measurements, causal limits and remaining Phase8/9 work; portable positive/adversarial audit and PS EOL checks pass. All 107 accepted cohorts, 1746 kernel samples and one unaccepted affinity trial are retained; 26 archive integrity cases and 16 model cases pass.
- [x] One fresh full-range review; one Important/Critical RED→GREEN/full-suite pass; collect rulings/minors. The reviewer found three Important certification defects: pipeline row/log/observed-guard/summary validation, capture replay/excluded-log binding and stale aggregate completion. All three are fixed; 26 integrity cases and the full final-label suite pass. Two Minor follow-ups are deferred in the ledger.

Integration after the final source commit: draft above30; verify exact-head6jobs/new CI steps; remove only this plan's owned temporary directory. Hosted outcomes are recorded in the PR without another source commit.

Task3 selected hypothesis after gate: common metadata construction is only~0.39ms/1MB, insufficient for the historical adversity. Release assembly contains out-of-line SyntaxNode::push_child calls in the streaming builder. First test only an #[inline] hint on that method in the owned counterfactual source. Retain only with at least3of4paired normal1MB comparisons favorable and median improvement>=3percent, plus both full-pipeline ABBA pairs within3percent of baseline or faster. Otherwise reject/reinvestigate. Semantic/resource tests remain the behavior gate; do not add implementation-mirroring or flaky timing unit assertions for a compiler hint.
