# Parser relocation and owned text Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:executing-plans inline. No implementer agents; one fresh final strongest-model reviewer.

**Goal:** Fix the two deferred checks and reduce measured parser CPU/owned-text costs without changing syntax or public ownership.
**Architecture:** Reuse actual-host Protocol5 with frozen PR40 allocation budgets; add growth census and counter-free constructor controls, then select a private short-text optimization from evidence.
**Tech Stack:** Rust1.90, vendored pulldown-cmark, stats_alloc0.1.10, PowerShell7.3/.NET7+.
**Spec:** docs/superpowers/specs/2026-12-06-parser-copy-text-costs-design.md

## Global Constraints

- Base22e5104/PR40, codex/phase-08-parser-copy-text-costs, own target/phase-08-parser-copy-text-costs; Draft above40/no merge.
- Preserve3028 raw references/23manifests and untracked root lockA05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87.
- No unsafe/packages/public API/const ownership/default SIMD/release/system changes; no event buffering/per-node handshakes/density guesses/interner.
- Protocol5 keeps V4 field counts/graph; strict1/2/3/4/native6 untouched. Baseline allocation occurrences match PR40; representation adapters cannot establish PR40 CPU speedup.
- Separate12+12primary schedules; controls3/1, reversed1MB1/0,90s/1.5GB/5s. Both allocation totals requests+bytes down; retained budgets nonregress; each/median CPU increase<=31.25ms. Speedup needs both savings>31.25ms/median>=10% AND unadapted ordinary controls.
- Every outcome retained; all regressions disclosed; one final review/major TDD fix pass, new Minors deferred, six CI jobs/all24 steps proof external to final head.

## Review Focus

- UTF8 short-text boundaries0/1/15/16 bytes, NUL, multibyte/escaped/boxed strings preserve ownership, values, Debug/Clone/Eq and layout across representations.
- Growth census includes initial allocation, full-capacity growth, in-place/moved allocation, overflow and parser drop without claiming physical copies or profiled wall as ordinary CPU.
- Baseline adapters, per-occurrence budgets and original source producers cannot inflate saved allocations or support an invalid CPU claim.
- Historical protocol/raw/source/feature/epoch/lifetime authority remains strict; canonical captures reject internally consistent foreign producers/run IDs and missing attempts.
- Non64-bit tests still verify parsing/allocation behavior; diagnostic mode requires one of each marker and rejects duplicate/missing/wrong values in either mode.

## Task1 — deferred checks, attribution and frozen baseline

Files: examples/ime-lab/tests/parser_storage_allocations.rs; scripts/phase8-parser-storage-diagnostics.ps1 and tests; vendor tree/growth diagnostic module; feature-only markdown copy profile; standalone copy example/controller; V5 host/shared PS/tooling/tests.
Interfaces: x64-only layout guard; distinct mode-marker identity; optional growth census and batched constructor controls; Protocol5 PR40 baseline and same V4 graph.
- [ ] Guard layout assertion directly; RED duplicate counter/detail markers in normal/detail, GREEN real23+new cases.
- [ ] RED growth totals/overflow and V5 unsupported version/policy cases; implement opt-in attribution without changing capacities; GREEN targeted Rust and historical PS.
- [ ] Commit instrumentation, freeze ordinary/allocation/normal/detail producers, capture six-fixture baseline ownership and fixed ordinary constructor controls. Expected: every process retained; no baseline algorithm optimization yet.

## Task2 — measured optimization

Files: crates/mdedit-markdown/src/metadata.rs and private text module/tests; pulldown ownership conversion/profile tests; buffered child drain and baseline; cost policy; optional vendor cold growth helper only if supported.
Interfaces: owned private link fields with unchanged public getters/const metadata/Debug/Eq/Clone/layout; P5 allocation baseline uses explicit adapter if needed and cannot substitute for unadapted ordinary CPU controls.
- [ ] Ledger measured selection. RED short borrowed destination/title/reference request bounds plus ownership/UTF8/escape/Clone/Debug/reference fixtures; implement minimum private text storage; GREEN all boundaries and independent suites.
- [ ] Keep growth schedule unless evidence supports a measured bounded change; quantify remaining public String/metadata boxes and physical-move uncertainty.
- [ ] RED repeated inline/spilled/empty child-buffer drain ownership/reuse, implement in-place finish with exact consuming baseline, GREEN all fallback/deep/reference tests and unchanged allocation budgets.
- [ ] Full Rust12checks and affected PS; commit/freeze candidate; six-fixture ordinary/detail and four native6 mapping smokes. Expected: all attempts preserved, no unsupported CPU claim.

## Task3 — matched acceptance and publication

Files: new dated CPU/allocation/diagnostic archives and fixed inventories, V5 auditor/models/tests, report/README/roadmap/.gitattributes/CI.
Interfaces: every original sample/warmup/source producer; canonical frozen producer/run-ID binding; independent growth/metadata partitions and full standalone load/edit/peak tables.
- [ ] Complete serial24process matched schedule; independently validate all12baseline occurrence budgets and every guard/source/feature/work/lifetime/retained proof. Expected: candidate accepted only if fixed gates pass; no dropped/replaced outcomes.
- [ ] RED malformed policy/provenance/occurrence/marker/attempt/derived-table cases; GREEN new and old canonical checks. Publish all before/after values, regressions, adapter limits and remaining work.
- [ ] Add four CI steps: Parser copy text protocol regressions / acceptance models / archive regressions / canonical evidence audit. Full appropriate checks and commit.

## Task4 — final review and delivery

- [ ] One strongest-model fresh read-only whole-branch review vs22e5104 with spec/plan/focus/rulings; grade all findings and declines before edits.
- [ ] One Important/Critical RED→GREEN/full-suite pass; defer new Minors, no re-review. Repeat affected full captures only after runtime/reference changes.
- [ ] Push Draft above40; bind exact final head to push+PR threeOS/six distinct successful jobs and all24 new step results; save proof externally without head edits.
- [ ] Collect exhaustive rulings/costs/minors, then safely remove only owned scratch after absolute/ledger/no-link guards; preserve siblings/root lock.
