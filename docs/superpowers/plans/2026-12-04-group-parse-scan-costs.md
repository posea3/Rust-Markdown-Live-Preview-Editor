# Phase8 Group, Parse and Scan Costs Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: use superpowers:executing-plans inline task-by-task, with one final fresh reviewer. Standing preference: no repeated design/menu gates.

**Goal:** Document Protocol2 capture and reduce measured group/parse/scan CPU or allocator costs.
**Architecture:** Retain strict old evidence; version PR38 baseline/detail/counters as protocol3. Private one-inline/boxed-many storage preserves layout and semantics; parse/scan remain streaming.
**Tech Stack:** Rust1.90, existing stats_alloc, Windows external process CPU, PowerShell7.3/.NET7+.
**Spec:** docs/superpowers/specs/2026-12-04-group-parse-scan-costs-design.md

## Global Constraints

- Base0b98cc3/PR38; inlinecodex/phase-08-group-parse-scan-costs; ownscratchtarget/phase-08-group-parse-scan-costs; Draftabove38/no merge.
- Preserve2312rawreferences/source/env and rootlockA05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87; current tools/derived may regenerate only.
- No unsafe/new packages/normal core-parser APIs/defaultSIMD/release/system tracing/power changes.
- V3baseline=PR38, V1/V2/native6 retain meanings. Total observer off, inclusive scopes not summed; no event buffering/handshakes.
- Complete12/kind schedule; guards90s/1.5GB/5s; both allocation pairs requests+bytes down, retained budgets nonregress, CPU increase<=31.25ms each/median. Speedup bothsavings>31.25ms andmedian>=10%.
- All outcomes retained; measured runtime/reference fixes require affected full repeats, no pooling/replacement. One final review/major TDD/full-suite pass, no rereview.
- Final6CIjobs/24new results proof external to tested head; collect decisions/minors before safe own cleanup.

## Review Focus

- Frozen40/24/12-byte layout must preserve PR38 baseline allocation meaning and accurate heap/inline accounting across clone/empty/multi groups.
- Debug/Eq/slice/SendSync, nested/duplicate equal-range groups and early fallback remain independent of representation.
- Streaming parse with malformed/deep/Unicode/CRLF input must preserve reference behavior, event/node work and count resets/overflow without adding buffered/logging overhead.
- High-conflict/mostly-rejected scanner input must preserve payload/order/issues and avoid retained-capacity regression despite reservation/compaction.
- Old protocol evidence, partial builds/logs/publication, wrong roots/scratch/policy/version, cross-state capacities and operation-specific counters cannot falsely certify the result.

## Task1 — Protocol2 recipe

Files: docs/phase-08-grapheme-reveal-costs.md.
Interface: explicit -Protocol2 for matching frozen PR38 clean source/build; explain later builders have new protocol.
- [ ] Add runnable CPU/allocation command examples with unique fresh directories and matching manifests; inspect actual CLI parameters/recipe (no artificial tests for prose).
- [ ] Baseline old canonical/read-only raw/rootlock verification; commit docs/spec/plan.

## Task2 — new detail attribution

Files: crates/mdedit-markdown/Cargo.toml,src/lib.rs,new cost_profile.rs,pulldown.rs,extension/profile.rs,extension.rs; live cost_profile.rs; ime-lab Cargo/edit_costs/capture/driver/tests; existing PS runner/provenance/reader/auditor/tests and new group-parse-scan tests.
Interfaces: optional numeric Markdown observer/work, V3 literal parse/scan children, separate PR38 baseline flag, heap/inline and parse/scan work/capacity counters; strict1/2 defaults unchanged.
- [ ] RED→GREEN observer/policy/epoch/graph/wire/old-positive tests; add coarse streaming parse and scanner details, numeric events/nodes/candidates/accepted/output capacity without buffering or normal-build overhead.
- [ ] Full appropriate Rust/PS checks, commit/freeze clean CPU+allocation builds. Serialize bounded10KB/1MB baseline probes, report actual attribution and ledger candidate/tradeoffs before optimization.

## Task3 — measured optimizations

Files: live projection/private delimiter storage and tests; measured Markdown subpaths and reference tests; V3 policy/detail/work/capacity bindings.
Interfaces: one-inline/boxed-many group storage with semantic Debug/Eq and40-byte group; baseline boxed policy exact PR38 layout/cost. Candidate scan output reserve/compact only if probes justify it; parser changes only when measured and safely local.
- [ ] RED single-group no-heap/ABI/equivalence and high-conflict scanner tests; preserve source-visible/conceal/reveal/composition, giant lines, nested duplicates and Undo/Redo.
- [ ] Implement measured candidates; record retained/transient/CPU tradeoffs and rejected alternatives. GREEN full12-command Rust suite and compatible PS; commit/freeze.
- [ ] Bounded candidate probes and separate fresh-parent native6 edit/selection × total/stages smokes; retain every outcome.

## Task4 — matched evidence and report

Files: new V3 tests/audit wrapper/diagnostic inventory; dated group-parse-scan CPU/allocation/diagnostic archives; .gitattributes,CI,README,roadmap,new docs/phase-08-group-parse-scan-costs.md.
Interfaces: complete schedules/atomic authority, explicit V3 baseline and counter graph/capacity proofs; published verdict must match actual result. CI names Group parse scan protocol regressions / acceptance models / archive regressions / canonical evidence audit.
- [ ] RED→GREEN negative version/graph/work/retention/leaf/distribution/source/lifetime/publication/scratch and old-positive cases.
- [ ] Capture both complete12process schedules serially from one frozen producer; preserve all outcomes and original pins; audit all raw/derived artifacts and native proofs.
- [ ] Apply gates, disclose full regressions and actual remaining parse/scan work; commit all data and reports.

## Task5 — final review/delivery

- [ ] One fresh strongest-model read-only whole-branch review vs0b98cc3 using spec/plan/focus/all rulings; grade findings/declines before edits.
- [ ] One Critical/Important RED→GREEN/full-suite fix pass; defer minors, no rereview. Repeat affected full captures on runtime/reference fixes.
- [ ] Push Draft above38; check exact-head push/PR3OS6jobs/all24new named steps; save external proof without editing tested head.
- [ ] Collect exhaustive Rulings/costs/minors; remove only owned scratch after absolute/plan/no-link checks, preserve old target siblings/rootlock.
