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

- [x] Observe missing diagnostics/collector RED; add same-version vendor/provenance and upstream oracle, bounded feature-only inclusive metric scopes and collector interruption tests.
- [x] Verify normal absence, full-value/iterator/callback equality, marker association and existing Send traits; freeze instrument-only normal/profile binaries and new lock identity.
- [x] Serialize before/replacement-control cohorts, audit attribution and refine exact optimization/tests before changing algorithms.

## Task 2 — Measured optimization

**Attribution gate:** instrument-only `470ac5e0c24f5f65c395095ae3a9274c0923beeb`: diagnostic10MB edit init_total386.8958ms, block_scan323.9232ms/732752calls, nested line_scan141.4946ms/603442calls; event_next645.1921ms/2931005calls, nested emit_event158.0518ms/2844798calls, inline_pass143.1793ms/129309calls and emphasis16.7881ms/129309calls. These include instrumentation overhead and cannot be added or read as normal streaming costs. Registry/vendor1MB normal no-layout parse medians54.4103/53.2595ms with overlapping ranges, equal semantic metadata.

**Files/interfaces:** activate the existing upstream `simd` feature for the pinned production dependency (runtime SSSE3 dispatch on x86_64, scalar fallback elsewhere; no new unsafe implementation). Add private `Parser::current_event(cur_ix:TreeIndex)->(Event<'input>,Range<usize>)` borrowing the current item and moving metadata through existing item_to_event, before tree advancement. Both iterator forms use it instead of cloning Item. Add helper range/owned table metadata tests before implementation; scalar/dispatch callback traces over byte/option/start/skip/break boundaries; all untouched-upstream semantic oracles remain active. No delimiter-state caching or new scan grammar.

- [x] Add full upstream/reference values, helper range/owned metadata and strict callback-advance bounds; observe missing helper RED.
- [x] Implement selected change; targeted semantic/work mutation must fail, then restore.
- [x] Run default/all-feature workspace, fmt/check/clippy/rustdoc, examples, vendor tests, collectors and release variants; freeze optimized identity; add relevant CI checks.

**Refinement from paired kernel data:** c515 candidate initializes mixed1MB in25.41885ms versus registry23.3646ms, while single-line initialization improves1.58325→1.0871ms and mixed1MB decoding34.9675→33.3715ms. Inspecting the x86 dispatcher shows every short line entering the backend. A test-only thread-local counter observed640backend entries for128short tables, failing the zero-entry bound. Add at most8safe scalar byte probes before existing SIMD dispatch, preserving callback skip/break semantics and the upstream runtime fallback. No new unsafe code. Keep c515 candidate/ABBA/kernel data; final variants receive fresh names/identities.

- [x] Verify bounded-prefix work RED640→GREEN0, short-tail/all-byte scalar oracles and mutations; run full final checks and freeze final normal/profile/kernel binaries.

**Second measured refinement:** prefix25f kernels still show mixed10MB initialization293.6087ms versus registry258.8836ms(n2), while long-line initialization1.6539→1.1110ms. A13-byte/line corpus enters the backend128times despite the eight-byte bypass. Sample at most4KiB once per parser; choose scalar when sample bytes/(CR+LF bytes+1)<32, vector-preferred otherwise. This is a bounded performance heuristic, not a parsing decision. Record optional parser-mode diagnostics outside init_setup. Keep25f and c515 cohorts, separate new adaptive identities, and test128→0short-line dispatch while retaining long Unicode dispatch plus an independent direct-prefix work test.

Adaptive cohorts use `normal/profile/kernel-adaptive-*` and `confirm-adaptive-{a1,b1,b2,a2}`. Earlier `*-after-*` names identify c515 and `*-final-*` identify25f; they remain immutable trial evidence. The manifest and report disambiguate all source/binary identities.

**Default-selection gate:** c084 counterbalanced kernels retain6–10%mixed initialization cost despite long-line gains (paired ratio0.62057). Default scalar scanning keeps borrowed event materialization; `parser-vector-scans` is optional. The c084 vector-enabled datasets are retained as opt-in-equivalent historical builds. Add `*-default-*`/`confirm-default-*` normal/profile/kernel cohorts with fresh identities and kernel `vector_feature=0`. No further algorithm tuning; report default and optional scope separately, including unfavorable observations.

## Task 3 — Evidence and integration

**Files:** docs/phase-08-parser-internals.md; docs/performance/2026-11-29-parser-internals raw data/audit/manifests; roadmap/README links.

**Refinement after observed variance:** preserve initial21fixture files and ABBA1MB no-layout confirmations; add `mdedit-markdown/examples/parser_profile.rs` using a shared byte-identical fixture. Unfeatured same-process reference/vendor init/decode calls alternate first-position each sample; require even2..50 samples, same edited string and Obsidian mask0x8D9E, compare complete event diagnostics. Kernel cohorts:10KB/100KB/1MB and single-line,2warmups/10samples;10MB0warmups/2samples. Keep kernel costs separate from DocumentSnapshot/syntax/layout/native measurements. Record c515 engine/pipeline binaries separately from kernel source/binary and the shared-generator refactor.

- [x] Serialize matching after/control/interrupted runs and audit raw summaries, inclusive metrics, full semantics and phase associations including warmups.
- [x] Publish complete raw evidence/report, including regressions/limits/remaining work.
- [ ] One fresh whole-branch review; one Important fix pass with RED→GREEN/full suite; draft above #24 and final-head push/PR three-OS CI.

Review and final CI outcomes live in the PR and ignored ledger, avoiding status-only source commits.
