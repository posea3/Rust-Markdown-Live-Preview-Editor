# Metadata CPU separation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox syntax for tracking.

**Goal:** Separate metadata assembly/transfer/clone/drop CPU and allocator costs, evaluate one evidence-led optimization, and deliver reproducible evidence plus a Draft PR with CI.
**Architecture:** Opt-in entry points call actual tag/leaf constructors; a shared kernel owns preparation and proofs. Dedicated CPU and allocator examples use separate builds. PowerShell collectors freeze artifacts, source authority and guarded CPU windows; replay validates originals and published decisions.
**Tech Stack:** Rust1.90, existing stats_alloc, Windows64, PowerShell7.3+, GitHub Actions.
**Spec:** docs/superpowers/specs/2026-12-14-metadata-cpu.md

## Global Constraints

- Public owned String/slice/const getters/Debug/Eq/independent clones and all Unicode/NUL/link kinds remain; no unsafe/dependency/shared nonempty payload/smaller inline threshold.
- Windows64/PS7.3+/Rust1.90/lockSHA A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87; offline/locked pinned release recipe and clean frozen source.
- Consumer-kernel CPU, separate metadata-profiling allocator build;90s/1.5GB/5s guards and complete original PID/creation/exit/failure history.
-29 diagnoses then one fixed164 comparison. Parse16/constructor32,3 ABBA cycles, >=3% parse reduction BOTH sizes and2/3 favorable; constructor nonregression and2/3 favorable; all nine resource budgets nonincreasing. No gate retuning/second candidate.
- Source preparation/proofs/reservation/warmup/destruction outside assembly/transfer/clone CPU; drop inside its own window, outer buffer retained. No additive component or full-parser clone/physical-copy claim.
- Existing checkout,new codex branch,stacked Draft while PR52 open,one final reviewer/one fix pass,no merge. Exact-head six CI jobs/all new steps before owned scratch cleanup; no post-proof source commit. Preserve all original data and user lock.

## Review Focus

- Short Boxed CowStr must not become Inlined during duplication; source-drop/clone ownership and Unicode/NUL remain valid.
- Mixed nested tag/end ranges, repeated source metadata and empty/common variants retain preorder and independent field proof, not a mirror digest.
- Drop and transfer must retain outer capacity and destroy/move exactly the intended payloads; invalid/zero routes must not publish successful CPU.
- Failed start/instant output/timeout/late stderr/cleanup failure keeps a closed accurate lifetime and original error; relocation does not invent an identity.
- Committed CSV bytes and replay tool/source/feature/order authority must match real captures on fresh Windows/Unix checkouts; all increases stay published.

### Task1: Production operation kernels and independent metadata authority

**Files:** create crates/mdedit-markdown/src/pulldown/metadata_cpu.rs,examples/support/metadata_kernel.rs,examples/support/metadata_reference.rs,examples/metadata_cpu.rs,examples/metadata_requests.rs,tests/metadata_cpu.rs,tests/metadata_cpu_allocations.rs,tests/metadata_authority.rs,tests/metadata_commands.rs;modify lib.rs,pulldown.rs,syntax.rs,Cargo.toml;create scripts/phase8-metadata-shapes.csv.
**Interfaces:** hidden ProfileMetadataInput with duplicate_preserving_input(),input_census(),assemble(); profile_metadata_inputs(source:&str)->Vec<ProfileMetadataInput>;profile_metadata_heap_bytes(&SyntaxNode)->usize. Shared Route(Assemble,Transfer,Clone,Drop),Work::new(&[ProfileMetadataInput],usize,Route)->Result<Work,&str>,perform()->usize,check()->Result<(),&str>,state()->[usize;4]. METACPU,1 and METAREQUESTS,1 bind source/events/default-tree/metadata/batch proofs, capacities and operations.

- [x] Write behavior tests first: detached ownership, each metadata/link field, short Boxed representation, full nested ranges, independent reference-parser authority, transfer0 allocations/reallocations/deallocations, clone independent backing, drop exact deallocations/retained capacity. Observe RED, then implement minimal production-backed entry points and shared kernel; GREEN.
- [x] Add example protocol/model tests for invalid route/batch, zero metadata, expected outputs and lifetime. Generate all nine census rows using independent reference events and verify producer/default tree against them. Run relevant default/feature Rust tests, Clippy and fmt; commit.

### Task2: Guarded Windows capture, baseline diagnosis and hypothesis

**Files:** create scripts/phase8-metadata-cpu.ps1,phase8-metadata-protocol.ps1,phase8-metadata-run.ps1,phase8-metadata-io.cs,build/profile/capture-phase8-metadata-cpu.ps1,tests/phase8-metadata-{protocol,build,runner,schedule,source}.ps1,tests/support/phase8-metadata-model.ps1;spec/report/method.
**Interfaces:** Get-Phase8MetadataSchedule(group), build manifest schema2 with full source/compiler/Cargo/lock/feature/binary authority; canonical CPU wire reader and four scope request reader. Reuse immutable existing ordinary/resource validators, bounded lifecycle and lease helpers unchanged.

- [x] Add real-wire/malformed numeric/route/mode/policy/ID/source/event/default-tree/capacity/order/CPU/lifetime/cleanup/guard/build command/feature tests first; RED→GREEN. Run a controlled real child to prove timeout, instant output and stderr handling rather than source-text assertions.
- [x] Freeze D; build baseline-only artifacts and collect all29 diagnosis slots in order under the global lease. Read every failure/history and CPU/allocator result. Record one measured hypothesis and the exact164 comparison CSV schedules BEFORE E; commit.

### Task3: One production candidate, immutable replay and delivery

**Files:** one focused production change plus its behavioral regression;scripts/phase8-metadata-comparison.ps1,phase8-metadata-evidence.ps1,archive-phase8-metadata-cpu.ps1,phase8-metadata-inventory.json,tests/phase8-metadata-{comparison,audit,committed}.ps1;docs/phase-08-metadata-cpu{,-method,-experiment,-review}.md;docs/performance/2026-12-14-metadata-cpu/**;.gitattributes;README/roadmap/CI.
**Interfaces:** candidate E from the frozen measured hypothesis;164 ordered comparisons; strict original-byte inventory, committed-blob test, replay tables and verdict with all increases/history.

- [x] Write the candidate regression first and observe RED; implement one minimal change preserving all contracts/resources, verify default/combined-feature suite/Clippy/fmt GREEN and commit E. Build D/E from exact Git sources; collect all164 slots without hidden retries, retaining every failure and increase.
- [x] Apply fixed ordinary CPU/nine resource gates. Restore rejected production and candidate-only assertions exactly to D. Archive raw bytes with pre-existing -text rule; reconstruction/tamper/relocation/history/order/certificate tests RED→GREEN; verify all published tables and previous original hashes; full suite GREEN; commit.
- [x] One fresh whole-branch read-only review. Grade all findings and declined behaviors first; one Important/Critical TDD fix pass/full green suite, no rereview. Preserve rulings/costs/deferred minors in review record.
- [ ] Final source commit and push Draft PR. Verify six exact-head push/PR CI jobs and all new steps, save/read back original responses. Preserve local logs/owner/cleanup receipts inside project delivery folder. Guard cleanup against exact owned root, siblings/lock and all original raw hashes. Attest final delivery outside source; no post-proof source commit.

The final delivery checkbox is attested in the project delivery receipt after
the last source commit. The committed plan remains pending at that boundary;
no source-only bookkeeping commit is made after exact-head CI proof.
