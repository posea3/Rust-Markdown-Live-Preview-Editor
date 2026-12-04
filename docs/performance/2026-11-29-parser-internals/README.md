# Parser internals Windows evidence

See [the report](../../phase-08-parser-internals.md). This archive retains the initial controls, unfavorable trials, counterbalanced confirmations and accepted default/optional scopes. Raw values/logs are copied unchanged from fresh cohort directories; Git may normalize text line endings. Root Cargo.lock stays untracked.

## Identities and cohort names

`environment.json` pins every frozen binary, runtime source commit, generator/harness/runner/collector source, lock hashes and machine/toolchain. `cohorts.csv` maps each directory to its binary and configuration. Earlier names containing `after`, `final` or `adaptive` identify historical trials, not the current default.

| Family | Runtime source | Meaning |
| --- | --- | --- |
| `normal/profile-before-*` | `470ac5e` | Instrument-only same-version vendor; normal scalar scans |
| `normal/profile-after-*` | `c515abe` | Simple SIMD + borrowed Item candidate |
| `normal/profile-final-*` | `25f29f3` | Eight-byte prefix candidate |
| `normal/profile-adaptive-*` | `c084462` | Prefix-density vector candidate, historically enabled unconditionally |
| `normal/profile-default-*` | `cfbdddf` | Accepted scalar default + borrowed event materialization |
| `kernel-*` without trial qualifier | `15d4ec4` / c515 engine | Same-process original versus simple SIMD candidate |
| `kernel-final-*` / `kernel-adaptive-*` | `25f29f3` / `c084462` | Same-process prefix / density trials |
| `kernel-default-*` | `cfbdddf` | Same-process original versus accepted default; `vector_feature=0` |
| `registry-control` / `vendor-control` | `cdd83e5` / `470ac5e` | Normal same-version source replacement control |
| `confirm-{a1,b1,b2,a2}` | A470 / Bc515 | 1 MB no-layout ABBA |
| `confirm-final-*`, `confirm-adaptive-*`, `confirm-default-*` | A470 / corresponding B | Further ABBA confirmations, all retained |
| `profile-censored` | `470ac5e` | Real before-profile 10 MB interruption |

The preceding registry dependency lock is [shared with earlier measurements](../2026-11-28-windows/Cargo.lock.snapshot). `Cargo.lock.before.snapshot` pins the instrument-only path dependency plus registry oracle (SHA2564C0E649E…); `Cargo.lock.snapshot` pins subsequent variants (93461EFD…). The upstream SIMD weak feature resolves optional escape0.11 metadata even with HTML disabled. Existing dependency versions are unchanged; the active normal build graph does not use escape. These are distinct locks, not identical-byte before/after snapshots.

## Protocols

| Family | Fixtures | Layout | Warmups / samples | Deadline |
| --- | --- | --- | --- | --- |
| Normal/profile `*-warmed` | mixed10KB/100KB/1MB | yes | 1 / 5 | 90s each |
| Normal/profile `*-10mb` | mixed10MB | yes | 0 / 1 | 90s |
| Normal `*-core` | million-scalar line | no | 1 / 5 | 90s |
| Replacement and ABBA controls | mixed1MB | no | 1 / 5 | 90s |
| Kernel `*-warmed`, `*-core` | mixed10KB/100KB/1MB, million-scalar line | no | 2 / 10 pairs | 90s each |
| Kernel `*-10mb` | mixed10MB | no | 0 / 2 pairs | 90s |
| Interrupted control | mixed10MB, before-profile | no | 0 / 1 requested | 1s requested |

Every child uses the unchanged1.5GB working-set guard,200ms untimed settle and hidden process/owned cleanup. All main cohorts completed. The interrupted child's observed startup/stop-inclusive total was1.927s; watchdog reaction includes launch/poll/stop time. OS peaks include unrelated phases and are not exact heap measurements. All compiler/tests stopped before serialized runs. Affinity/power were not isolated; pipeline order was not randomized. Raw initial regressions and drift remain visible.

Normal pipeline samples retain Obsidian/ConcealInactive, source-zero ASCII `x` insertion and fixed base-text layout1000x700, SansSerif22/31px, Word/Advanced shaping. Profile variants additionally enable `mdedit-markdown/parser-internals-profiling`; historical vector trial manifests enabled SIMD unconditionally. The final manifest leaves vector disabled unless `mdedit-markdown/parser-vector-scans` is requested.

Kernel samples use the same byte-identical generator but construct the edited string in advance. Both original and vendor receive the same borrowed string and Obsidian bits0x8D9E. Phases `reference`/`vendor` time initialization and full offset-event Vec collection. First-position exposure alternates and sample counts must be even; event count and complete Debug digest match for each warmup/sample pair. Hashing/drop/bookkeeping outside timed calls remain in whole-process totals. This excludes DocumentSnapshot copying, syntax construction, projection and layout; it cannot replace the pipeline result or establish native latency.

## Files and audit

- `<fixture>.csv` retains schema2 timings/metadata. `summary.csv` aggregates only completed `kind=sample` observations. Process settings/status/elapsed/observed peak remain in `processes.csv`.
- `<fixture>.stages.log` retains outer markers, buffered `parse-begin/end` and aggregate `parser-begin/metric/end` records. The latter has phase IDs and per-metric invocation counts; current producers also emit `parser-mode`. Nested inclusive times are not additive. Frequent Arc/Mutex timers and buffering perturb featured execution, even though logging volume is bounded.
- `parse-stages.csv`/summary retain the preceding four parse substages. `parser-metrics.csv` retains eight aggregate metrics and counts, including any fully written raw rows from partial segments. `parser-summary.csv` includes only segments with confirmed complete ends; a completed initialization contributes even if its decoder is dropped. `parser-censored.csv` always exists, with a fresh header when empty. The actual interrupted decoder has no invented decoder metrics; completed initialization observations are preserved. The review fix for torn later outer/status prefixes preserves earlier complete observations without creating identities from incomplete markers.
- `comparison.csv` contains pipeline/diagnostic before-to-trial/default comparisons. `kernel-pairs.csv` records individual counterbalanced stage pairs; `kernel-comparison.csv` additionally records per-variant medians and median paired ratios. Separate medians are not a median of summed phases.
- `verification.json` records the complete audit counts. Streaming FNV-1a Debug digests are source/toolchain-specific diagnostics, not cryptographic proof or stable serialization; full-value reference tests establish correctness.

From the repository root, PowerShell7:

```powershell
./docs/performance/2026-11-29-parser-internals/audit-evidence.ps1
```

The audit recomputes every summary, validates unique identities, full pipeline/warmup protocols, complete parser/outer associations, normal marker absence, zero raw fallbacks, matching metadata and diagnostic work counts. It regenerates derived parser extractions from raw traces using current collectors. Kernel checks validate option/edit flags, even sample counts, first-position balance, stage pairs and event diagnostics. Use a scratch copy for independent read-only review; derived regeneration should leave numeric CSV contents unchanged.

## Reproduction

Use the measured commit and its corresponding snapshot, fresh output directories and Rust1.90. Preserve/freeze binaries before switching feature flags. Current default examples:

```powershell
Copy-Item docs/performance/2026-11-29-parser-internals/Cargo.lock.snapshot Cargo.lock
cargo build --locked --release -p mdedit-ime-lab --example phase8_profile
Copy-Item target/release/examples/phase8_profile.exe target/normal.exe
cargo build --locked --release -p mdedit-ime-lab --example phase8_profile --features mdedit-markdown/parser-internals-profiling
Copy-Item target/release/examples/phase8_profile.exe target/profile.exe
cargo build --locked --release -p mdedit-markdown --example parser_profile
Copy-Item target/release/examples/parser_profile.exe target/kernel.exe
./scripts/profile-phase8.ps1 -BinaryPath target/normal.exe -Fixtures mixed-10kb,mixed-100kb,mixed-1mb -OutputDirectory target/repeat-normal-warmed
./scripts/profile-phase8.ps1 -BinaryPath target/normal.exe -Fixtures mixed-10mb -Samples 1 -Warmups 0 -OutputDirectory target/repeat-normal-10mb
./scripts/profile-phase8.ps1 -BinaryPath target/normal.exe -Fixtures single-line -NoLayout -OutputDirectory target/repeat-normal-core
./scripts/profile-phase8.ps1 -BinaryPath target/profile.exe -Fixtures mixed-10kb,mixed-100kb,mixed-1mb -OutputDirectory target/repeat-profile-warmed
./scripts/extract-phase8-parser.ps1 -Directory target/repeat-profile-warmed
./scripts/extract-phase8-stages.ps1 -Directory target/repeat-profile-warmed -Subsystem parse
./scripts/profile-phase8.ps1 -BinaryPath target/kernel.exe -Fixtures mixed-10kb,mixed-100kb,mixed-1mb -NoLayout -Samples 10 -Warmups 2 -OutputDirectory target/repeat-kernel-warmed
./scripts/profile-phase8.ps1 -BinaryPath target/kernel.exe -Fixtures mixed-10mb -NoLayout -Samples 2 -Warmups 0 -OutputDirectory target/repeat-kernel-10mb
./scripts/profile-phase8.ps1 -BinaryPath target/kernel.exe -Fixtures single-line -NoLayout -Samples 10 -Warmups 2 -OutputDirectory target/repeat-kernel-core
```

To examine optional vector scanning, rebuild/freeze with `--features parser-vector-scans` for the markdown kernel or `--features mdedit-markdown/parser-vector-scans` for the pipeline; combine it explicitly with profiling when desired. Earlier unconditional-SIMD source commits remain the exact reproduction target for archived vector timings. For the before/censored control use470ac5e, its before snapshot, `-NoLayout -Samples 1 -Warmups 0 -TimeoutSeconds 1`; precise interruption point varies. Every changed raw input needs a fresh directory. The older generic extractor can leave a stale censor CSV after in-place replacement, while this new aggregate collector always clears its derived censor output.
