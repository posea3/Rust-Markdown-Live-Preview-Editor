# Allocation-free storage and whole-editor implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans inline. Track checkboxes, evidence and every ruling in the owned ledger.

**Goal:** Reduce owned metadata storage without extra requests and verify one candidate through actual editor CPU/process memory.

**Architecture:** Model tag-folded reference storage before integrating it. Extend only the external protocol6 observer with a versioned memory sidecar. Freeze D/E and one152-run comparison, preserve originals and reconstruct all acceptance results.

**Tech Stack:** Rust/Cargo1.90,PowerShell7.3+,stats_alloc,.NET process counters,actual winit/glyphon/wgpu editor.

**Spec:** docs/superpowers/specs/2026-12-13-noalloc-editor.md

## Global Constraints

- Owned public Strings/slices/const metadata/independent clones/ranges/Debug/Send+Sync; no unsafe/dependencies/lazy getters or smaller15-byte inline threshold.
- Windows64/PS7.3+/Rust1.90/lockSHA A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87.
- External memory observation version1; unchanged native producer protocol6 and old tools/raw;90s/1.5GB/5s guards,960x680/top scroll,all production caches optimized.
-17 diagnoses then one prospectively frozen152 comparison; ordinary CPU median<=0 and2/3 nonworse; native UI/process pair/median increase<=31.25ms; lifetime CPU<=max(31.25ms,5%); process memory<=max(4MiB,5%); nine resource budgets nonincreasing. No claim of CPU speedup from a memory-only pass.
- One final reviewer/one fix pass;Draft targets current main after PR51 was merged during execution,with frozen D/E ancestry preserved;6 jobs/24 new steps/external proof before own-root cleanup. No PR merge/post-proof source commit.

## Review Focus

- All11 link kinds and15/16-byte Unicode/NUL/empty references preserve value,ownership,clone and const-kind access across inline/heap inputs.
- Kind-tag packing never silently narrows the inline threshold or adds requests when moving boxed text; metadata layout models include every public variant.
- Memory end bookends cannot include post-end reference validation; frame/reset memory cannot be mislabelled edit-only or summed into exclusive totals.
- Failed/instant-output/native reset/surface-retry records retain exact identities,guards,source/tool provenance and closed lifetimes after relocation.
- A memory-only candidate cannot inherit CPU-speedup claims or pass after a native CPU/memory/resource failure; raw outputs remain immutable during replay.

### Task1: Concrete allocation-free storage model

**Files:** create src/metadata_reference.rs,src/reference_storage_profile.rs and tests/noalloc_reference.rs in mdedit-markdown;modify lib.rs;create nine-fixture model CSV/report.
**Interfaces:** private MetadataReference::new(kind,SyntaxLinkType input MetadataText),const kind(),as_str(),census();feature-only ProfileReferenceInput/ReferenceStorageModel prepare/pack/getters and ReferenceStorageLayout/ReferenceStorageCost. Production SyntaxLinkMetadata remains unchanged in D.

- [x] Missing-model/size/move tests RED. Implement all11 heap-kind variants plus inline15 representation; prove source-drop/UTF8/NUL/empty/clone/const kind and logical Debug/Equality semantics GREEN.
- [x] Serial allocator cases prepare inputs outside Region; packing has0 allocations/reallocations/deallocations and clones match old reference requests. Compile exact legacy/target metadata enums and assert64-bit24/80/88 versus24/72/80;actual sizes elsewhere.
- [x] Walk nine real ASTs,independently check metadata-box/count/byte arithmetic and existing source proofs;emit model CSV,report all costs. Full relevant tests/Clippy/default checks GREEN;commit.

### Task2: Actual editor memory observer and baseline diagnosis

**Files:** create scripts/phase8-editor-memory-observer.cs,profile/build/capture/extract/replay modules and model tests;reuse protocol6 CPU/frame/mapping validation in owned copies.
**Interfaces:** memory.csv version1 root begin/end/frame/reset records with PID,creation,QPC start/end,working/private/peak;exact16-field protocol6 handshake and old raw tables retained;frozen build/source/observer manifests and10 ordered study groups (3 diagnosis,7 comparison).

- [x] Malformed/missing/duplicate memory points,negative/overflow/decreasing peak,QPC/CPU-end/source/PID/stderr/lifetime/guard/case/relocation/provenance tests RED-to-GREEN. Assert old CPU validator reads unchanged raw records in owned scratch only.
- [x] Bind whole-editor result fields to original root UI/process/wall,source/reservation/reference/present/reset proofs and independently measured memory. Build frozen D only after full checks;collect17 diagnoses sequentially,retain every failure;commit baseline conclusions.

### Task3: One storage candidate and delivery

**Files:** SyntaxLinkMetadata fields/getters/Debug and layout assertions;prospective schedules;new study comparison/archive/policy/tests;report/method/review/README/roadmap/four CI steps.
**Interfaces:** E integrates Task1 MetadataReference by moving the existing prepared MetadataText;no new request. D/E feed152 scheduled comparisons;memory acceptance and old speedup flag remain distinct.

- [x] Freeze hypothesis/schedules before code. Missing-packed-layout/production getter tests RED;integrate field/tag storage,all existing contracts/default/all-feature/resource tests GREEN;freeze E.
- [x] Collect all152 in frozen order with clean source and matched recipes. Apply exact prospective gates;restore rejected source/test changes to D. Archive originals and reconstruct every output/increase/verdict;corruption/history/relocation models and full checks GREEN.
- [x] One fresh whole-branch read-only review;grade all issues/declined items before one Important/Critical RED-to-GREEN pass and green suite;preserve all rulings/costs and deferred Minors.
- [ ] Commit/push Draft PR;6 exact-head jobs/24 new steps/external proof/read-back,then guarded cleanup. Final delivery externally attested without post-proof source commit.
