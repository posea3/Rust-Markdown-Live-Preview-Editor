# Owned storage and leaf String implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans inline. Track task checkboxes and rulings in the owned ledger.

**Goal:** Establish a compatible storage cost design, separate leaf conversion CPU from metadata CPU, and verify one measured optimization candidate.

**Architecture:** Keep production ownership and old diagnostics. Add opt-in non-tail input-kind labels, production-operation CPU kernels and strict immutable replay based on the existing child-payload collection infrastructure.

**Tech Stack:** Rust/Cargo1.90, PowerShell7.3+, stats_alloc, portable VerySleepy0.91, three-host CI.

**Spec:** docs/superpowers/specs/2026-12-12-leaf-string.md

## Global Constraints

- Existing public slices/metadata/owned String/clone/range/Debug/fallback contracts; no unsafe/dependencies/shared nonempty storage.
- Windows64/PS7.3+/Rust1.90/lockSHA A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87.
- Separate labels/counters/CPU kernels; default no added instrumentation.
- Native16/1/8 batches,3s/100 samples/0.2s/5%,1s attach,90s/1.5GB/5s; direct String1024/128/16 and metadata512/64/8, with preparation/proofs/destruction excluded and per-leaf CPU reported.
-21 intended diagnosis then one frozen194 comparison; unchanged ordinary CPU and9 resource gates; all failures/increases retained; rejected source/tests restored D.
- PR50 unmerged: stack without merge; one final reviewer/one fix pass;6 jobs/24 steps/external proof before own-only cleanup.

## Review Focus

- Boxed short CowStr copies retain their representation and ownership; Unicode, empty/reserved and large values stay exact after source/input drop.
- Dedicated kernels perform the same production operations and prove leaf outputs without counting preparation, output reservation, fingerprints or destruction.
- Non-tail String labels remain visible without enabling allocator counters, claiming exclusive CPU or discarding unknown/residual weight.
- Box-slice storage models cover slack/exact/empty/deep/wide groups and report all added shrink requests alongside header savings.
- Raw failed/excluded/resumed histories retain exact original reasons, mode/count identity and closed target/sampler lifetimes after relocation and Unix case checks.

### Task1: Compatible storage cost and production kernels

**Files:** syntax/storage_design.rs; pulldown/leaf_string.rs; pulldown.rs/lib.rs/Cargo.toml; examples/leaf_cpu.rs; tests/leaf_string.rs and storage ownership design.
**Interfaces:** feature-only production conversion/metadata entry points; independent input-kind/shape census; exact representation-preserving preparation; existing production paths/APIs unchanged without the new label feature.

- [x] Write missing API/ownership/kernel/shape assertions; observe RED. Implement minimal hidden kernel entry points and label boundaries; verify borrowed/boxed/inlined Unicode/empty inputs, all4 metadata variants, clone/range/source independence and old16 scopes GREEN.
- [x] Independently measure Vec-to-Box-slice layout, shrink calls and backing on all9 fixtures with one serial allocator test. Document budget violations; keep production storage when requests increase. Run workspace/default/all-feature/separate-feature tests and Clippy; commit.

### Task2: Bounded diagnosis and one candidate

**Files:** examples/leaf_requests.rs/leaf_string_native.rs; scripts/*leaf-string*.ps1; scripts/tests/*leaf-string*.ps1; leaf representation authority; prospective experiment.
**Interfaces:** strict leaf CPU wire with actual source/event/default-tree/leaf proof;16 old request scopes;12 native buckets (3 input-kind String labels plus residual);9 ordered groups and D/E builds.

- [x] RED-to-GREEN malformed protocol/artifact/feature/command/batch/shape/guard/failure models. Freeze D; verify portable tools; collect21 diagnoses once in order, retain every failure.
- [x] Select one candidate only after diagnosis; freeze194 schedules and hypothesis before code. Observe candidate semantic/resource RED-to-GREEN; full relevant checks GREEN; freeze E.
- [x] Collect194 comparisons in frozen order with clean source/controller. Apply unchanged CPU/resource gates; restore rejected runtime/tests exactly to D. No further candidate.

### Task3: Evidence and delivery

**Files:** docs/performance/2026-12-12-leaf-string; policy/reader/comparison/archive/model scripts; report/method/review/README/roadmap; four CI steps.
**Interfaces:** independent raw membership, exact source/tool/artifact/proof/lifetime history, CPU/kernel/scope/native/calibration comparisons and all increases; public hash/GUID certificates retain the established offline-reconstruction limit.

- [x] Archive immutable originals and reconstruct all215 intended valid runs, every output table/increase/verdict and exact rejection restoration. Run corruption/history/relocation models and full checks GREEN.
- [x] One fresh whole-branch read-only review; grade every finding/declined item before one Important/Critical RED-to-GREEN fix pass and green suite. Preserve every ruling/cost and deferred Minor.
- [ ] Commit/push Draft PR; verify6 exact-head jobs/24 new steps; external proof/read-back; guarded own-only cleanup preserving recorded siblings, lock and every raw archive. Keep final delivery checkbox externally attested without post-proof commit.
