# Storage without extra requests and actual editor CPU/memory

The sole kind-tagged reference candidate is **rejected**. It reduces requested
metadata storage without additional allocator requests, but misses the fixed
10MB CPU conditions. Production and candidate-only test assertions were
restored exactly to diagnostic baseline D in
`04d30e190911d5d063284318397e6432006dfa46`. The retained feature-only model and
external editor observer remain available. There is no second candidate.

## Fixed design and study

The compiled private representation moves the existing Box and retains all
15 inline UTF-8 bytes. Link storage is 72 rather than 80 bytes; full metadata
is 80 rather than 88 bytes on the measured 64-bit target. SyntaxNode remains
48 bytes, with ordinary owned Vec children. Public owned Strings, slices,
const getters, independent clones, values/ranges and Debug/Eq remain intact.
No unsafe code, dependency, smaller inline threshold or shared nonempty
payload was introduced. All 11 link kinds, Unicode/NUL/empty/boundary values,
large owned text and zero packing allocations/reallocations/deallocations
passed the serial allocator model and production candidate regressions.

Runtime D is `55bf991b7b99da16b247eada909f850455667e01`; sole E is
`51b4d8a2ebc24e268d4084d00e48e4edd0e68c4e`. The hypothesis and schedules were
frozen in `b54acea2afcc4dc1787696467b72892f51c7a71f` before candidate code.
Windows collection retained **170 attempts, 169 valid workloads**: 17 diagnoses
then the prescribed 152 comparisons. Forty valid processes use the actual
winit/cosmic-text/glyphon/wgpu editor. Native producer protocol 6 is unchanged;
external memory observer version 1 adds owned process-memory points.

The first native diagnosis exited before handshake because the collector pipe
prefix differed from the existing producer requirement. Its exact source,
stderr, catalog error, PID and closed runner lifetime remain preserved. The
collector-only repair was frozen before the four successful diagnoses.
Two invalid build CLI invocations were rejected before launch and are retained
as command logs. They are separate from benchmark process attempts.

## Results

All nine resource budgets pass. Actual allocation requests do not increase,
public String/child backing and logical source/event/tree proofs remain intact,
and metadata bytes strictly fall in every fixture with boxed metadata:

| Fixture | Metadata boxes | Requested/retained metadata bytes saved |
| --- | ---: | ---: |
| mixed-10kb | 172 | 1,376 |
| mixed-100kb | 1,724 | 13,792 |
| mixed-1mb | 17,240 | 137,920 |
| mixed-10mb | 172,412 | 1,379,296 |
| metadata-dense | 250,001 | 2,000,008 |
| deep-wide | 41,664 | 333,312 |
| single-line / metadata-scalars / deep-single | 0 | 0 |

These are requested allocator/layout bytes, not OS private/working-set or GPU
memory reductions. The fixed ordinary CPU condition requires a nonpositive
median paired change and at least two nonworse cycles out of three, ties allowed.

| Context | Median paired process CPU change | Nonworse cycles | Pass |
| --- | ---: | ---: | --- |
| 1MB parse ×16 | −0.7576% | 2/3 | yes |
| 1MB constructor ×32 | −1.8018% | 3/3 | yes |
| 10MB parse ×16 | +0.5068% | 1/3 | no |
| 10MB constructor ×32 | +0.4193% | 1/3 | no |

The previous 3% parse speedup criterion also does not pass. Small observed
changes are reported as this fixed study's measurements; they are not a
statistical population claim or grounds for retuning the threshold.

All **72 primary 1MB editor pair/median bounds pass**. Median paired UI/process
CPU changes are +23.4375ms for edit and 0ms for selection, inside the declared
31.25ms counter allowance. Median paired lifetime process CPU changes are
+101.5625ms / +54.6875ms, within the declared max(31.25ms,5%) bounds.

| Median paired process-memory change | Edit | Selection |
| --- | ---: | ---: |
| Startup-END working set | −90,112 B | −268,288 B |
| Startup-END private bytes | −266,240 B | +321,536 B |
| Sample-END working set | +43,008 B | −587,776 B |
| Sample-END private bytes | −1,013,760 B | +26,624 B |
| Whole-process observed peak working set | −155,648 B | +319,488 B |

Each pair and median stays within max(4MiB,5%). These are bounded process-memory
checks, not proof of overall memory reduction or editor speedup. Actions,
total/staged roles, diagnoses and small controls remain separate. The native
90s/1.5GB working-set/5s shutdown guards remain unchanged.

## Evidence and replay

The [raw archive](performance/2026-12-13-noalloc-editor/README.md) retains 1,857
original files. Current policy and raw inventory reconstruct 3,351 deltas,
all 752 increases, 432 detailed request-scope rows and 616 memory points across
40 valid editor runs. Original successful CPU outputs are replayed only in
guarded owned copies. Earlier archives and their verdicts are unchanged.

One archival finalization initially rejected an exact integral Decimal with a
retained `.0000` scale above Int32. A real-value RED-to-GREEN regression fixes
numeric formatting without changing any measurement, raw CSV rule or gate.
The unsealed stage resumed by hash-equal readback without overwriting raw files.
The initial empty archival-log snapshot remains labeled in the archive; the
closed failure log is separate. Replay reuses immutable full-Git-object
certificates while freshly checking measurement files and every captured hash.

[Method and reproduction](phase-08-noalloc-editor-method.md) describes fixed
recipes, source/controller/tool/lock proofs, actual presents/resets/mapping,
CPU/memory bookends and the original failure certificate. Four new CI steps
cover protocol, acceptance, archive regressions and canonical replay. Final-head
CI and cleanup are externally attested after the final source commit.

## Remaining Phase 8 work

The current storage candidate is closed. Next profiling should distinguish
metadata assembly/copy/drop costs from the full parse path before selecting a
new ownership-compatible representation. Whole-editor work still includes
incremental/background parsing with fallback, block reconciliation, projection,
viewport/layout caches and a block height index, guided by measurements.

Native 10MB/giant-line, OS keyboard/IME, accessibility and other-platform
performance acceptance remain separate. Current injected-command measurements
do not establish physical display latency, private-memory peak or GPU VRAM.
Stack integration, long-running resource behavior and the Phase 9 library/API
gate also remain open.
