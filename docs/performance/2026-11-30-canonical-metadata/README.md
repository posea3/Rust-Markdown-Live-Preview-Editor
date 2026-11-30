# Slice11 Windows canonical metadata evidence

Captured2026-11-30 through2026-12-01 Asia/Seoul. [Report and remaining Phase8 work](../../phase-08-canonical-metadata.md). environment.json records instrumentation-only before3c9a071 and optimized after73937ee,24before/25after source hashes, three separately frozen executable hashes per variant, lock snapshot and host/toolchain. cohorts.csv maps21serialized guarded runs. Fixture/harness/runner/lock bytes stay matched. The production changes are three immutable canonical metadata values and initial child capacity1for math-first paragraphs; node size stays48bytes on this target.

Raw fixture CSV/stage logs and process outcomes remain captured evidence. Existing allocation/constructor/ownership/builder protocols stay unchanged. New storage-meta.csv counts values, actual boxes and box bytes by metadata category. storage-children.csv counts nodes/elements/slots/one-child/wide containers by child category. storage-frames.csv carries parent-confirmed completion; missing counts in pending frames remain blank. storage-censored.csv preserves known incomplete identities. These fixed, sparse shapes are collected after the attributed intervals and never enter normal-build traversal. They are per-frame census rows, not timing or allocation counters and have no median summary.

The main runs use NoLayout, Obsidian/ConcealInactive, the existing ASCII insertion at zero,1warmup/5samples for small/control fixtures and0/1for10MB. Normal1MB/10MB ABBA controls retain those respective settings. Guard90s/1.5GB observed working set, settle200ms. The actual1s control ended at1152.9ms during load/parse call1after alloc-begin, before any numeric parse or storage row. Its earlier document/snapshot records survive, and parse/ownership/builder/storage identities remain censored. The transcript does not identify the internal computation at termination; synthetic cuts exercise storage-prefix recovery. Main comparisons exclude this control.

Use PowerShell7 in a full Git checkout containing both measured commits:

```powershell
& docs/performance/2026-11-30-canonical-metadata/audit-evidence.ps1
& scripts/tests/phase8-storage-eol.ps1
& scripts/tests/phase8-storage-pipeline.ps1
& scripts/tests/phase8-storage-models.ps1
& scripts/tests/phase8-storage-audit.ps1
```

The auditor regenerates derived outputs. For read-only review, copy this directory and pass `-Directory <copy> -Repository <repo>`. It checks exact provenance/cohort/sample/guard membership,49historical source pins and18current tools (LF/CRLF representations), semantic digests and confirmation→primary pairs, all six actual-streaming counter fields and constructor/ownership/builder partitions. Every paired frame, including warmups, must preserve input categories. Only heading_empty/quote_plain/list_unordered may lose boxes; only paragraph_math may change slots, with the observed one-child gate. Child requests equal slots×node size; payload request changes equal eliminated boxes×metadata size; whole request/retention deltas reconcile both savings. Strings and other categories/components remain equal per frame, preventing cancelling drift from hiding in totals or medians. Each completed frame also matches absolute paragraph/list-item counts, one/wide distributions and slots with the independent builder census. Interrupted fields must still admit a bounded numeric completion; impossible child ownership distributions are rejected. Original and corrupted category/partition/pin evidence are tested. CI fetches full history.

To recapture, use separate checkouts of the measured revisions, copy Cargo.lock.snapshot to root Cargo.lock and freeze each build before switching features:

```powershell
cargo build --release --offline --locked -p mdedit-ime-lab --example phase8_profile
cargo build --release --offline --locked -p mdedit-ime-lab --example phase8_profile --features allocation-profiling
cargo build --release --offline --locked -p mdedit-ime-lab --example phase8_profile --features parse-allocation-profiling
```

Run scripts/profile-phase8.ps1 with each manifest row's exact settings and fresh output directories. Use scripts/extract-phase8-storage-pipeline.ps1 for detailed captures; it composes the frozen builder-aware parent/constructor/ownership/builder collectors and the new storage collector. Allocation-only captures use the unchanged allocation extractor. No old protocol/raw log is rewritten. Capture identities stay in environment.json; final reanalysis tool pins stay in validation.json. Executable hashes identify captured binaries, without claiming independent bit-for-bit reproduction. System requests/capacity/process working set do not establish exact or foreign heap, copied bytes, general CPU gains or native GPU/IME latency. All adverse observations remain in the report and raw evidence. Final review and exact-head hosted CI outcomes are recorded in the PR.
