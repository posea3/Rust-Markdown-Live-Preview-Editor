# Slice10 Windows builder allocation evidence

Captured2026-11-30 Asia/Seoul. [Report and remaining Phase8 work](../../phase-08-builder-allocations.md). environment.json records the measured revisions,19source hashes per variant, three separately frozen executable hashes per variant, lock snapshot, toolchain/CPU/OS. cohorts.csv maps the serialized guarded runs. Fixture/harness/runner/lock bytes stay matched; the selected list-item hint is the production difference.

Raw fixture CSV/stage logs, process outcomes and summaries are retained. Existing allocation/constructor/ownership protocols are unchanged. New builder-allocations.csv records five exclusive component rows plus their total per complete call, builder-shape.csv records the paragraph/list-item distribution and capacities, builder-censored.csv preserves known incomplete identities, and builder-summary.csv includes only parent-confirmed sample calls. Metadata strings are subtracted from payload once after construction. Event destruction within node construction remains payload; parser/builder-stack teardown is residual. Counter bookkeeping and emission lie outside attributed totals.

The main runs use NoLayout, Obsidian/ConcealInactive, existing ASCII insertion at zero,1warmup/5samples for small/control fixtures and0/1for10MB. Normal1MB/10MB ABBA controls keep those respective settings. Guard90s/1.5GB observed working set, settle200ms. The actual1s control ended at1322.7ms during telemetry before numeric residual/parent completion: retain its incomplete source_text prefix and call1censors, with no invented completed parse. Main before/after comparisons exclude it.

Use PowerShell7 in a full Git checkout containing both measured commits:

```powershell
& docs/performance/2026-11-30-builder-allocations/audit-evidence.ps1
& scripts/tests/phase8-builder-eol.ps1
& scripts/tests/phase8-builder-models.ps1
& scripts/tests/phase8-builder-audit.ps1
```

The auditor regenerates derived outputs. For read-only review, copy this directory and pass `-Directory <copy> -Repository <repo>`. It verifies provenance, exact cohort/sample/guard membership,38historical source pins and16current tools (including LF/CRLF representations), semantic digests/confirmation→primary pairs, all six actual-streaming counter fields and constructor/ownership/builder partitions. Child requests equal child slots ×node size; paired before/after request/retention changes must be explained by the selected child capacity and metadata-string capacity. Each completed frame, including warmups, retains the same input distributions. False pins and corrupted partition/capacity/component evidence are rejected. CI fetches full history.

To recapture, use separate checkouts of the measured revisions, copy Cargo.lock.snapshot to root Cargo.lock and freeze each build before changing features:

```powershell
cargo build --release --offline --locked -p mdedit-ime-lab --example phase8_profile
cargo build --release --offline --locked -p mdedit-ime-lab --example phase8_profile --features allocation-profiling
cargo build --release --offline --locked -p mdedit-ime-lab --example phase8_profile --features parse-allocation-profiling
```

Run scripts/profile-phase8.ps1 with each manifest row's exact settings and fresh directories. Use scripts/extract-phase8-builder-pipeline.ps1 for detailed captures; it composes the builder-aware parent, constructor, ownership and builder collectors. Allocation-only captures use the unchanged allocation extractor. The frozen parent fork resolves a lone interrupted b only in a context where builder output is possible; identified nested begin records remain invalid. Raw transcripts stay unchanged. Capture-time identities stay in environment.json; final reanalysis tool pins stay in validation.json. Executable hashes identify captured files and do not claim independent bit-for-bit reproduction. Requests/growth/capacity/process working set do not establish exact/foreign heap, copied bytes or native GPU/IME latency. Final local/review/CI details are recorded in validation.json and the PR.
