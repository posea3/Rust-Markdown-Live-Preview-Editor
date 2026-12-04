# Phase8 Canonical Metadata Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans inline. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fix requested documentation and measure/reduce metadata boxing and remaining child-vector capacity without increasing node size.
**Architecture:** Post-interval fixed storage profiles join existing request partitions; canonical immutable values plus a private padding tag and a measured math-first paragraph hint.
**Tech Stack:** Rust1.90/MSVC, PowerShell7, crop0.4.3, pulldown-cmark0.13.6, stats_alloc0.1.10.
**Spec:** `docs/superpowers/specs/2026-11-30-phase-08-canonical-metadata-design.md`.

## Global Constraints

- Base443a6cb; codex/phase-08-canonical-metadata; draft above29, no merges. Reuse checkout inline and one final fresh reviewer.
- No unsafe/dependencies/version/public-API/grammar/cache/default-SIMD changes. Node size stays within old target budget. Root lock unchanged/untracked, old tools/raw evidence immutable except requested README wording.
- Separate normal time, allocator-only and detailed requests; retain adverse data and scope claims to System requests/capacity.

## Review Focus

- Canonical values remain distinct from default None even for mismatched kinds; const access, equality, clone, Debug and source-independent ownership survive transitions.
- Empty heading vectors with spare capacity and noncanonical Unicode/typed quote/ordered list metadata do not lose values or retain stale tags.
- Math-first paragraphs with zero/one/many children preserve order and bounded geometric growth; ordinary paragraphs retain their previous policy and node size does not grow.
- Storage records require numeric parent/shape and completed builder at the current position; single-byte/CRLF cuts retain earlier calls and duplicate ended frames are rejected.
- Per-frame categories/box counts/slots explain whole deltas, including warmups and unchanged controls; invalid evidence cannot hide behind cancelling totals/medians.

## Task1 — requested README

- [x] Correct six-exclusive wording to five components plus total, diffcheck and commit. Expected: raw/tool pins untouched. Commit757e500.

## Task2 — storage attribution and before gate

**Files:** new pulldown/storage.rs/tests, allocation.rs emission hook; new storage extractor/pipeline/tests/EOL; archive lock/identity capture.
**Interfaces:** storage-begin call/meta-row-count/child-row-count; ordered storage-meta(call,category,nodes,boxes,bytes), storage-children(call,category,nodes,elements,slots,one,wide), storage-end. At most16meta+4child rows. Fixed post-timing profile, no normal traversal. Join existing allocation shape, numeric residual, builder completion and enclosing completion.

- [x] Profile/classification tests RED→GREEN; strict collector tests RED→GREEN under LF/CRLF including parent-position/duplicate/torn/pending controls. Full syntax/static tests pass. Commit/freeze three before binaries.
- [x] Capture six before fixtures, interruption and exact hashes; verify actual-streaming agreement and record boxed/common and math-first one/wide distributions before selecting production changes. Seven before cohorts;62parse frames/372Stats fields agree;10MB edit129308selected boxes,43103single-child math paragraphs, no wide math paragraphs.

## Task3 — measured canonical values and child hint

**Files:** syntax.rs/new syntax/metadata_storage.rs/resource/semantic tests.
**Interfaces:** private tag uses padding; metadata() returns immutable canonical references for exactly the selected empty values. Public enum/types and None semantics unchanged. push_child hint1only for measured math-first Paragraph; all other policies stay.

- [x] Resource/layout/const/transition/ownership/wide tests fail on old implementation; implement canonical3values and selected hint only after Task2. Three unit/two public resource tests pass; old-box/old-hint mutants each fail both unit and public budgets; node budget stays48bytes on MSVC64.
- [x] Run full default/allfeature/static/vendor/examples/PS checks, commit/freeze after.329default/346allfeature (one ignored each), vendor63/72/1, examples4each/3public, docs/static and compatibility PS checks pass; after binaries freeze at the following production commit.

## Task4 — evidence and integration

**Files:** new archive/auditor/models/integrity/identity/report; README/roadmap/CI.
**Interfaces:** matched21cohort protocol, per-frame category and box/child delta model, old protocols/tools preserved.

- [x] Capture after/ABBA, audit original+adversarial evidence and pins/membership; publish favorable/adverse results and limits.21cohorts/45fixturefiles/124complete storage calls/62retention models/490category pairs/744counter fields/49source+18tool pins;44LF/CRLF extraction,12pipeline,32pure model and9archive-integrity cases pass. Both adverse1MBABBA pairs and all process data remain published.
- [ ] One fresh full-branch review; one Important/Critical RED→GREEN/full-suite fix pass, defer unrequested Minor. Draft above29; verify6final-head CIjobs/new steps; collect rulings/minors and remove only owned temporary directory.

Final review and hosted integration outcomes are recorded in the PR after the last source commit; this plan is the implementation-time snapshot, not a source commit carrying CI status.

Final review at2a22579: zeroCritical; all3Important fixed in one RED→GREEN/full-suite pass. Regeneration call ordering is one deferred cosmetic Minor. Full default329/all-feature346 plus vendor/static/examples/docs/extraction checks pass. Original/partition/metadata integrity cases and remaining6segmented cases pass; hosted CI runs the unsegmented All suite. Draft/final-head CI outcomes follow in the PR.
