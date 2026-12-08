# Phase 8 — native growth/copy CPU costs

The earlier1MB/10MB CPU increase did not reproduce consistently in24 new
ordinary-process observations. Eight separate Windows native profiles identify
growth/copy in the common vendor constructor path. A cold-reservation/inlining
candidate failed the fixed CPU gate and was reverted. **No normal parser runtime
change or CPU speedup is carried by this slice.** Clone/cache preparation and
Unix path-case checking are fixed.

The [archive](performance/2026-12-07-stack-cpu/README.md) retains75 workload
attempts:74 valid observations, including8 native profiles, and one failed native
start. A successful native process initially rejected by postprocessing was
recovered from its original bytes. The separate capability probe is excluded
from those counts. No failed/rejected measurement was replaced or pooled with
historical batches.

## Producers and method

| Role | Frozen runtime |
|---|---|
| pre42 | `f0d77895f7180d4babab8b58004e70ea565a90c8` |
| PR42 | `5fc1d2781f4ec4de957caa97497dd0b3caba33d8` |
| rejected candidate | `55e83419e987c37d5762ba9847c6e614bb3536c6` |
| restored normal runtime | PR42/base `057ca429330ead690cbc0bb4fd21f1faafda8a62` |

All builds use Rust1.90, release opt3 and the same pinned untracked lock
SHA256`A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87`.
Each comparison builds both variants at the same physical source/build paths
from Git archives. Every source file, Cargo artifact/feature recipe, executable,
PDB and original collector revision is identified in the fixed inventory.
Executables/PDBs and profiler binaries stay outside Git. Symbol builds retain
PE CodeView/PDB MSF7 GUID+age certificates; source snapshots supplement full Git
history rather than claiming to be a standalone checkout.

Ordinary CPU uses the original counter-free `owned_payload_profile`, debug0,
no default/diagnostic features,16 parses/one warmup. Each fixture has three
ABBA cycles:two observations per variant per cycle. Parent READY/END user and
kernel CPU are separate from Rust work wall, total collector elapsed and peak
working set. Windows process CPU is quantized; small/one-parse control batches
can report zero CPU. The native sampler/compiler did not run during these CPU
schedules. No clock/affinity/power policy was changed to improve a result.

Allocation producers separately use `payload-diagnostics,request-profiling`,
one parse/one warmup over all nine fixtures. Native producers separately use
opt3/debug1,64 iterations/one warmup; only the constructor producer enables
`constructor-profiling`. Their timings are not ordinary latency evidence.

## CPU increase reproduction

Each row averages two A and two B batch CPU observations. Units are milliseconds
per16-parse batch, not per parse.

| Fixture | Cycle | pre42 | PR42 | Change |
|---|---:|---:|---:|---:|
| 1MB | 1 | 968.7500 | 984.3750 | +1.61% |
| 1MB | 2 | 992.1875 | 984.3750 | −0.79% |
| 1MB | 3 | 976.5625 | 968.7500 | −0.80% |
| 10MB | 1 | 9445.3125 | 9367.1875 | −0.83% |
| 10MB | 2 | 9898.4375 | 9460.9375 | −4.42% |
| 10MB | 3 | 9304.6875 | 9492.1875 | +2.02% |

The six-observation means are979.1667/979.1667ms for1MB and9549.4792/9440.1042ms
for10MB. Median paired-cycle reductions are0.79%/0.83%. This establishes neither
equivalence nor statistical significance, and does not identify the cause of
historical variation. It does not support attributing the previous increase to
PR42's metadata/child storage changes.

## Native stacks

The official [VerySleepy0.91 CLI](https://github.com/VerySleepy/verysleepy/wiki/Command-Line-Usage)
was extracted locally using pinned innoextract1.9. It attached only to controlled
benchmark PIDs, main-thread-only for3seconds. All8 valid profiles pass the
prospectively fixed gates:at least100samples,0.2 tagged seconds, at most5%
unresolved application-frame weight. Every profile has zero unresolved Rust
frame weight. PID/creation/exit, original executable/PDB hashes, loaded module
base/size, matching GUID+age, CLI arguments, original ZIP parts and tagged
coverage are checked independently of the generated tables. No minidump is
published.

| Fixture/route | pre42 samples | PR42 samples | pre42 growth/copy share | PR42 growth/copy share |
|---|---:|---:|---:|---:|
| 1MB parse | 1439 | 1204 | 22.9% /17.2% | 30.3% /24.1% |
| 1MB constructor | 1183 | 1176 | 54.8% /40.5% | 53.1% /40.5% |
| 10MB parse | 1220 | 1228 | 20.6% /17.1% | 17.0% /14.1% |
| 10MB constructor | 1194 | 1204 | 41.2% /35.6% | 40.6% /32.4% |

Shares divide inclusive category weight by tagged work weight. Categories
are symbol-name heuristics and overlap. In particular, the copy category matches
names containing`clone`; this also includes iterator adapters such as
`core::iter::adapters::cloned::…::try_rfold` without proving a memory-copy call.
Roughly0.002seconds per parse profile followed that classification path. These
shares describe matched stack residence, not measured copy time or copied bytes.
A prominent copy chain is`RtlMoveMemory → RtlReAllocateHeap →
RawVec::finish_grow → Tree::append → FirstPass::parse_block → Parser::new_ext`.
The constructor algorithm is common to both sources; these separate profiles
do not prove a difference between sources. Other hot frames include tree append,
first-pass parsing, event decoding, syntax-node destruction and heap release.

VerySleepy weights are QPC sampling intervals:sampled thread-stack residence,
**not exact/exclusive CPU, moved bytes or per-sample timestamp observations**.
Sampling suspends/resumes the target and perturbs timing. System public symbols
and compiler inlining limit detailed allocator attribution. The profiler uses
temporary timer/thread-priority changes internally and can save its own per-user
preferences/symbol cache; no kernel recording, system power or affinity setup
was changed. Normal CPU evidence is kept separate.

## Rejected optimization

The candidate moved rare full-capacity reservation into a cold function and
made `create_node` inlinable. Capacity ladders, allocator calls, ownership and
all nine allocation/backing censuses stayed identical. Full workspace tests,
Markdown all-feature tests,69 vendor growth tests and normal/all-feature Clippy
passed before freezing it. The new PR42/candidate comparison used another
24-process ABBA schedule; earlier control batches were not reused.

| Fixture | Cycle1 CPU change | Cycle2 | Cycle3 | Median reduction | Favorable cycles |
|---|---:|---:|---:|---:|---:|
| 1MB | −2.94% | +6.82% | +1.49% | −1.49% | 1/3 |
| 10MB | −1.27% | +1.96% | +2.32% | −1.96% | 1/3 |

The predeclared gate requires at least3% median paired-cycle CPU reduction on
both sizes with at least2/3 favorable cycles, plus no allocation/backing increase.
It is an operational gate, not a statistical test. This candidate fails both CPU
gates. It was restored to the exact PR42 normal runtime; all42 candidate/control
CPU/allocation processes remain in the archive.

All196 paired metric rows and **80 positive deltas** are published. They include
10 reproduction,21 rejected CPU,21 allocation-producer and28 native positive
deltas across user/kernel/total CPU, work wall, collector elapsed, peak working
set and native residence categories. Native deltas are sampling observations,
not speedup claims. Zero-baseline percentages are empty, while absolute deltas
remain present. Original String counts/lengths/capacities, metadata backing and
child backing stay exact; none of PR42's allocation savings is traded away.

## Retained failures and verification

The first native attempt sampled only READY and failed an external temporary-file
readiness assumption. Its original ZIP/failed target outcome remain. The next
process and sampler exited0 with1439 samples; postprocessing rejected a native
zero-weight initial interval. RED→GREEN tests corrected that reader, preserving
zero rows, all weights and the original failed catalog; a recovery sidecar records
the correction. Schedule2..8 then ran after explicit approval. Automatic approval
timeouts that launched no process are recorded separately from measurements.

Publication recovered an optional collector-file snapshot absent from its older
revision, CSV null quoting, binary floating-point display in hot-frame sums and
JSON decimal roundtripping. No measured input changed. Hot-frame sums now use
decimal weights with ordinal tie ordering; JSON verdicts keep exact decimals and
typed booleans. The fixed inventory rejects missing/extra/rehashed raw files;
models also cover process cleanup, native target/lifetime/module/coverage, source
and feature substitutions, row order and altered positive deltas. Four CI steps
exercise protocol models, acceptance models, archive mutations and the canonical
audit on Windows/macOS/Ubuntu. Final-head CI proof belongs in the Draft PR body.

Final review hardening keeps the original schema1 producers/evidence intact.
Fresh producers use schema2, recording actual Rust/Cargo executable hashes and
version/commit/host, an explicit x64 MSVC target and all canonical release settings.
Ambient Cargo configs, manifest profile overrides and compiler/profile environment
overrides are rejected without changing user configuration. Cargo's documented
[profile settings](https://doc.rust-lang.org/cargo/reference/profiles.html) are
passed explicitly with [command-line configuration](https://doc.rust-lang.org/cargo/reference/config.html#command-line-overrides).
Effective artifact overflow checks are validated too. Fresh captures require this
schema2 recipe and pin the x64 sampler plus all11 shipped executable/DLL files
before launch. Every writer checks owned containment and existing linked ancestors
before writing; Windows repository/ownership aliases use platform comparison while
ownership tokens stay exact. Sampler launch/status/kill/disposal failures cannot
bypass target cleanup/outcome recording. The original GNU GPL text accompanies
the retained VerySleepy source in`tool-source/license.txt`.

## Fresh reproduction and remaining work

Use PowerShell7.3/.NET7+ and a clean committed Windows64 checkout with full Git
history. First follow the [non-overwriting lock/cache preparation](phase-08-owned-payload-costs.md#reproduction).
The new canonical audit reads committed evidence and runs cross-platform:

```powershell
./docs/performance/2026-12-07-stack-cpu/audit-evidence.ps1
$run = Join-Path target/phase-08-stack-cpu-costs ('fresh-' + [guid]::NewGuid().ToString('N'))
./scripts/build-phase8-stack-cpu.ps1 -Directory (Join-Path $PWD (Join-Path $run builds))
./scripts/capture-phase8-stack-cpu.ps1 -BuildDirectory (Join-Path $run builds) -Directory (Join-Path $PWD (Join-Path $run cpu))
# Use the exact official native tool versions/hashes from native-tools.json.
./scripts/capture-phase8-native-stack.ps1 -BuildDirectory (Join-Path $run builds) -Profiler $profiler -Directory (Join-Path $PWD (Join-Path $run native))
```

Fresh identities cannot replace canonical observations. The native command
requires`$profiler` to point to the verified extracted x64 VerySleepy executable.
The builder uses `--offline --locked`; the prior guide prepares its cache.

To reproduce the **rejected candidate comparison**, use its frozen revision and
fresh output below. The control is the original PR42 runtime, not the latest
branch runtime. These are the three producer/capture calls; the archived
`checks/run-candidate.ps1` is an authoring record that also stages and commits code.

```powershell
$candidate = '55e83419e987c37d5762ba9847c6e614bb3536c6'
$compare = Join-Path $PWD (Join-Path target/phase-08-stack-cpu-costs ('candidate-repro-' + [guid]::NewGuid().ToString('N')))
./scripts/build-phase8-stack-cpu.ps1 -Directory (Join-Path $compare builds) -Variants pr42,candidate -Kinds parse-cpu,parse-allocation -CandidateCommit $candidate
./scripts/capture-phase8-stack-cpu.ps1 -BuildDirectory (Join-Path $compare builds) -Directory (Join-Path $compare cpu) -CandidateCommit $candidate
./scripts/capture-phase8-stack-allocation.ps1 -BuildDirectory (Join-Path $compare builds) -Directory (Join-Path $compare allocation) -CandidateCommit $candidate
```

The same clean-source, full-history, Windows64, pinned-toolchain and lock/cache
prerequisites apply. The calls build separate counter-free CPU and allocator
producers, then run the fixed24CPU/18allocation schedules. Their fresh identities
stay separate from this canonical archive.

Remaining Phase8 work includes a new resource-bounded strategy for vendor
growth/copy, public metadata Strings/boxes and depth16+ child vectors, preparation
regressions, scanner strings/final-sort buffers, incremental/background preparation,
viewport/layout caches, giant-line/full native/IME/accessibility acceptance,
integration of the proposed PR stack and the Phase9 library gate. This slice
does not finish those acceptance gates or establish a whole-editor CPU speedup.

The [final review record](phase-08-stack-cpu-review.md) preserves every ruling,
cost, corrected Important finding and deferred minor from the single final review.
