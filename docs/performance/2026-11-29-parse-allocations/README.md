# Windows editor parse allocation evidence

See [the report](../../phase-08-parse-allocations.md). The archive retains 31 cohorts/43 fixture CSVs: initial before runs, added dense controls, compact-storage after runs, matched no-layout controls, ABBA confirmation and a real interrupted diagnostic. Raw CSV/log text is copied unchanged; Git may normalize line endings. Executables/build outputs are temporary, with frozen SHA256 identities in the manifest.

## Identities

`environment.json` pins machine/toolchain, source/binary/features and source-file/lock hashes. `cohorts.csv` maps every directory to its measured binary, source commit and exact protocol. Original before is `b99abc7`; dense/ABBA before is `5adb515`; compact storage is `0bbe19d`. The latter two share identical harness bytes; original five generator bodies are retained across the fixture extension. No old cohort is replaced. The new 1044CA39… lock adds only optional stats_alloc 0.1.10 to the preceding package/version multiset; all measured modes use this same snapshot. Root Cargo.lock is untracked.

## Modes and protocols

- `normal-*`: default release, no allocator wrapper/internal probes. Mixed warmed/layout10 MB use the original base-text layout. Million-scalar/dense controls, explicitly named no-layout10 MB and ABBA omit layout.
- `allocation-*`: only `mdedit-ime-lab/allocation-profiling`; the example installs a calibrated stats_alloc System wrapper and samples whole editor stages. Markdown parsing follows the default streaming path.
- `detail-*`: `mdedit-ime-lab/parse-allocation-profiling` adds private per-next snapshots and fixed aggregate stages, without event buffering. Structural traversal/emission is outside inner totals but within the featured outer call. Default parser vector scans stay disabled in every measured mode.
- Mixed 10 KB/100 KB/1 MB, million-scalar and metadata-dense:1 warmup/5 samples. Mixed 10 MB:0/1. Counter modes always use no-layout. Normal ABBA1 MB:1/5, A1/B1/B2/A2, matching harness. All main guards 90 s / 1.5 GB, 20 ms polls, 200 ms settle; the real before-detail interruption requests1s. Hidden processes/cleanup are owned by the unchanged runner logic.

Fresh document/cache/buffer per iteration; font system reused inside a layout process. Obsidian/ConcealInactive, caret0load/1edit, source-zero `x` insertion and fixed 1000×700 / SansSerif 22/31 px / Word/Advanced base-text layout are preserved. Source sizes are decimal bytes; the single line contains 1,000,000 Unicode scalars / 2,666,665 bytes. The dense control has 250,000 references plus a definition,1,000,010 ASCII bytes. No affinity/power isolation or randomized pipeline order; compilation/tests end before serialized measurements.

## Files and units

- Fixture CSVs contain schema2 timings and untimed semantic diagnostics; stages.log contains outer markers and allocator records. `processes.csv` preserves actual status, limits, elapsed time and observed OS peak. Working set spans all phases and is not exact heap.
- `allocation-outer.csv` retains six counters per actual editor stage. `allocation-parse.csv` retains six ordered private stages, including total. `allocation-shape.csv` records node/child-slot/nonempty-metadata counts and layout sizes. Raw partial rows remain with `complete=False`; fresh `allocation-censored.csv` retains known identities. `allocation-summary.csv` includes only confirmed complete sample records, excluding warmups/partial calls.
- `bytes_allocated` includes initial allocation and positive realloc growth; `bytes_deallocated` includes frees/shrink differences. `bytes_reallocated` is signed net realloc growth. These are Rust allocator requests, not full realloc target-byte sums, bytes copied, allocator bucket overhead, foreign allocations or peak heap. Counters are process-global/nontransactional; diagnostic clocks cannot establish normal latency.
- `timing-comparison.csv`/`allocation-comparison.csv` retain all before/after stages, including small/dense regressions. `retention-model.csv` verifies actual net requested changes against child slots plus metadata boxes for every completed pair, including warmups. `verification.json` contains audit counts. FNV Debug diagnostics are toolchain-specific checks, not stable serialization or cryptographic proof; full-value and literal API tests supply semantic evidence.

## Audit

From the repository root, PowerShell7:

```powershell
./docs/performance/2026-11-29-parse-allocations/audit-evidence.ps1
```

The audit enforces the complete cohort set, published guards/layout/warmup/sample settings, ordered complete frames and zero raw fallback. It recomputes timing/counter summaries, regenerates counter extraction from raw logs, validates inner sums/outer associations, matches semantics and real streaming counter totals, and checks the independent storage model. It writes derived comparison/verification files; use a scratch copy with `-Directory <copy> -Repository <checkout>` for read-only review. Regeneration should leave existing numeric CSV contents unchanged. The actual interrupted source row remains raw/censored and is excluded from completed summaries.

Interrupted stdout is read at confirmed newline boundaries, including startup before mode flags. Torn sixth-field stage names never become invented censor names. Completed-process timed rows must exactly match the requested setup/warmup/sample/phase/stage set; a sixth sample cannot alter a five-sample median and still pass. New extractor/audit regressions run on all three CI platforms. The deferred cross-manifest identity check is described in the report; current frozen hashes were verified before archive creation.

## Reproduction

Use the selected measured source commit and this lock snapshot, Rust 1.90, fresh directories and frozen executables. Current after examples:

```powershell
Copy-Item docs/performance/2026-11-29-parse-allocations/Cargo.lock.snapshot Cargo.lock
cargo build --locked --release -p mdedit-ime-lab --example phase8_profile
Copy-Item target/release/examples/phase8_profile.exe target/normal.exe
cargo build --locked --release -p mdedit-ime-lab --example phase8_profile --features allocation-profiling
Copy-Item target/release/examples/phase8_profile.exe target/allocation.exe
cargo build --locked --release -p mdedit-ime-lab --example phase8_profile --features parse-allocation-profiling
Copy-Item target/release/examples/phase8_profile.exe target/detail.exe
./scripts/profile-phase8.ps1 -BinaryPath target/normal.exe -Fixtures mixed-10kb,mixed-100kb,mixed-1mb -OutputDirectory target/repeat-normal-warmed
./scripts/profile-phase8.ps1 -BinaryPath target/normal.exe -Fixtures mixed-10mb -Samples 1 -Warmups 0 -OutputDirectory target/repeat-normal-10mb
./scripts/profile-phase8.ps1 -BinaryPath target/allocation.exe -Fixtures mixed-10kb,mixed-100kb,mixed-1mb -NoLayout -OutputDirectory target/repeat-allocation-warmed
./scripts/extract-phase8-allocations.ps1 -Directory target/repeat-allocation-warmed
./scripts/profile-phase8.ps1 -BinaryPath target/detail.exe -Fixtures mixed-10mb -NoLayout -Samples 1 -Warmups 0 -OutputDirectory target/repeat-detail-10mb
./scripts/extract-phase8-allocations.ps1 -Directory target/repeat-detail-10mb
./scripts/profile-phase8.ps1 -BinaryPath target/normal.exe -Fixtures metadata-dense -NoLayout -OutputDirectory target/repeat-normal-dense
```

For the interrupted before control use b99abc7's detail binary, no-layout10 MB/0 warmups/1 sample/1s deadline; the exact interruption point varies. For dense before use5adb515. Keep copies before changing features; do not combine this protocol with the older buffered/parser-internals/vector modes. Every changed raw input needs a fresh output directory. No native UI/GPU or exact heap result is established here.
