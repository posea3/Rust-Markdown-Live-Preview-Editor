# Slice09 Windows metadata ownership evidence

Captured2026-11-30 Asia/Seoul. [Report](../../phase-08-metadata-ownership.md). Source versions, source/binary hashes, toolchain/CPU and locked dependencies are recorded in environment.json and Cargo.lock.snapshot; cohorts.csv maps every guarded run. All six sources and the pipeline harness remain unchanged between modes/variants.

Raw fixture `.csv` and `.stages.log`, process outcomes and runner summaries are preserved. Allocation and constructor tables come from the existing extractors. ownership.csv contains sparse conversion cells; ownership-frames.csv confirms empty/completed/incomplete calls without inventing missing counters. Only confirmed parent-complete cells enter ownership-summary.csv. Result capacities describe retained metadata strings; input representations describe the yielded CowStr before consumption.

Main runs use no layout, Obsidian/ConcealInactive and the existing ASCII insertion. Small/control fixtures use1warmup/5samples;10MB0/1; normal1MB/10MB ABBA retains those settings. Normal time is separate from featured diagnostics. Deadline90s, observed working-set budget1.5GB. The intentional1s interruption terminated at2.59s during untimed work after a completed parse, so its completed conversion frame is valid and has no invented parser censor. Its data is not pooled into main comparisons.

Run in a full Git checkout containing both measured commits, with PowerShell7:

```powershell
& docs/performance/2026-11-30-metadata-ownership/audit-evidence.ps1
& scripts/tests/phase8-ownership-eol.ps1
& scripts/tests/phase8-ownership-audit.ps1
```

The auditor regenerates derived files. Use `-Directory <scratch-copy> -Repository <repo>` for read-only review. It checks exact cohort/sample/guard membership, historical source hashes and current tool hashes (allowing captured LF/CRLF representation), all six allocator fields, constructor partitions, ownership frame/cell sums, cross-mode counts, semantic digests including confirmation→primary mapping and the independent retained-capacity/allocation-request model. False pins, unavailable history, extra samples, paired semantic drift and altered constructor/ownership evidence are rejected. CI fetches full history; shallow checkouts must fetch the missing revisions.

To recapture, use separate checkouts of the measured commits and copy this lock snapshot to root Cargo.lock. Build/freeze each binary before the next feature build:

```powershell
cargo build --release --offline --locked -p mdedit-ime-lab --example phase8_profile
cargo build --release --offline --locked -p mdedit-ime-lab --example phase8_profile --features allocation-profiling
cargo build --release --offline --locked -p mdedit-ime-lab --example phase8_profile --features parse-allocation-profiling
```

Run scripts/profile-phase8.ps1 with each manifest row's exact fixtures/warmups/samples/guards, `-NoLayout`, and fresh output directories. Apply extract-phase8-allocations.ps1, then the constructor and ownership extractors for detailed builds. environment.json preserves capture-time tools; validation.json pins final reanalysis tools. Executable hashes identify the actual captured builds, not an independent bit-for-bit rebuild. Native latency, exact/foreign heap and other hardware remain separate surfaces.

The regenerated verification.json confirms21cohorts/45fixture files,125completed ownership/constructor calls,32historical source pins,10current tool pins,744actual streaming counter matches and62retention models. All62paired completed frames also compare sparse field/representation keys, calls and input bytes, including warmups. It checks396ownership comparisons,837ownership summary groups and908confirmation→primary semantic matches. The actual interrupted control contributes one completed parse and zero censored parser calls; it is excluded from main before/after comparisons.

Local validation: default workspace326passed/0failed/1ignored; all features335/0/1; vendor scalar63/SIMD72/constructor interval1. Both LF/CRLF ownership extractor suites exercise31cases, including two-call cuts between CR/LF and all five unsigned bounds on confirmed incomplete prefixes. The12archive integrity cases include cancelling field-count drift in a sample/warmup and input-byte drift hidden by unchanged totals/medians. validation.json also records the cross-chunk/resource contracts and six killed mutations. Final whole-branch review and exact-head hosted CI outcomes belong in the PR.
