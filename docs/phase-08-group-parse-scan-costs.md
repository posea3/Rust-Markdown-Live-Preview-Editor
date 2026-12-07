# Phase8 group storage and parse/scan costs

This proposed, unmerged slice follows [PR38's grapheme/reveal work](phase-08-grapheme-reveal-costs.md).
Both matched1MB total pairs reduce allocation requests and requested bytes,
preserve semantics, reduce requested retained storage and meet the declared CPU
non-regression gate. Ordinary CPU median remains156.25ms. **No CPU speedup is
claimed.** Parse costs are now attributed; its kernels remain unchanged.

## Matched results

| 1MB source edit | PR38 baseline | Candidate |
|---|---:|---:|
| Ordinary total CPU pair0 | 171.875ms | 156.250ms |
| Ordinary total CPU pair1 | 140.625ms | 156.250ms |
| Ordinary total CPU median | 156.250ms | 156.250ms |
| Ordinary total wall pair0 | 159.8144ms | 154.7112ms |
| Ordinary total wall pair1 | 156.5467ms | 153.9813ms |
| Allocation requests, either allocation total pair | 285,030 | 272,102 (-4.5357%) |
| Requested bytes, either allocation total pair | 95,318,631 | 94,770,267 (-0.5753%) |

CPU and allocation builds are separate experiments. Acceptance requires both
allocation total pairs to reduce requests and bytes, all retained budgets to
not increase, and each/median ordinary total CPU increase to be at most31.25ms.
Pair1's15.625ms increase meets that non-regression threshold. Speedup additionally
requires both CPU savings strictly above31.25ms and median reduction>=10%; neither
condition holds here. CPU counter granularity can produce CPU above measured
work wall in a short scope. Inclusive observed stages are never summed twice.

| Small ordinary controls (3samples/1warmup) | Baseline CPU / wall median | Candidate CPU / wall median |
|---|---:|---:|
| 10KB | 0ms /1.8484ms | 0ms /1.7797ms |
| 100KB | 15.625ms /15.1222ms | 15.625ms /15.7834ms |

Zero CPU means below the process-counter quantum. The100KB wall median regresses
0.6612ms. These controls do not establish a general small-document speedup.

## Baseline attribution

Four frozen baseline probes at`c3f7c4c` separately measured10KB/1MB CPU and
allocation builds. At1MB, ordinary parser initialization used15.625ms CPU /
21.7635ms wall; streaming event decode plus tree ownership used15.625ms CPU /
25.6423ms wall. Allocation attribution was:

| Actual host child | Requests | Requested bytes |
|---|---:|---:|
| Parse source copy | 3 | 1,000,065 |
| Parser initialization | 4,349 | 25,593,560 |
| Streaming decode and tree build | 129,333 | 14,501,790 |
| Scanner callback including builtin children | 30,243 | 2,393,584 |
| Scan conflict merge | 16 | 2,145,088 |
| Reveal group collection | 30,170 | 1,775,668 |

The parser consumed284,460 events and constructed198,261 builder nodes. Scan
returned/accepted8,620 candidates, retaining16,384 match slots. A separate logical
fixture census found30,169 groups /47,409 delimiters, including12,929 one-delimiter
groups. The census is excluded from CPU/allocation verdicts. Original probe
records, build/source/environment pins and its output remain in the diagnostic
archive. Source preparation still makes five copies /5,000,005 bytes /4,900
rope chunks at1MB.

Parse details preserve streaming. No event Vec or per-event pipe handshake is
added. Local event/node counters aggregate at builder return. Event decoding and
tree ownership remain one CPU interval; these data do not isolate each event's
CPU cost. Existing explicit buffered/allocation/latency diagnostic features keep
their priority. Formal protocol3 uses pinned ordinary streaming feature sets.

## Optimizations and storage

Private delimiter storage keeps one delimiter inline and wider groups in an
owned boxed slice. Its24-byte field preserves the40-byte RevealGroup ABI used
by the baseline; delimiter spans remain12bytes. Baseline singles stay boxed and
retain the exact PR38 request/byte totals, avoiding an inflated comparison.
Public slice access, Clone/Debug/Eq/SendSync, stable group IDs/order, duplicate
ranges, reveal/composition and fallback semantics remain unchanged. A logical
one-group test reduces52→40 requested heap bytes and pins literal Vec Debug and
pretty Debug compatibility.

Scan merge now filters the owned pending Vec in place. A separate48-byte kept
entry contains only kind/range/overlap information needed for conflict queries.
Original input slots still activate the interval index; accepted ordinals and
earliest conflict winners remain stable. The final Vec shrinks to accepted
length, including mostly-rejected input. This avoids reserving the entire input
count for a potentially tiny accepted set. Dense and1,000-way conflicting tests
compare every match, attribute and issue with the legacy heap policy.

| 1MB requested retained storage | Baseline | Candidate |
|---|---:|---:|
| Reveal group/delimiter heap bytes | 1,775,668 | 1,620,520 |
| Delimiter heap slots /inline groups | 47,409 /0 | 34,480 /12,929 |
| Extension snapshot heap bytes (including attrs/strings/issues) | 2,653,668 | 2,094,660 |
| Extension match slots | 16,384 | 8,620 |
| Caret capacity | 456,944 | 456,944 |
| Widget heap bytes | 3,262,670 | 3,262,670 |
| Projection /display capacity, bytes each | 560,383 | 560,383 |

Allocation block0 reveal collection reduces30,170→17,241 requests and
1,775,668→1,620,520 bytes. Scan merge replaces a72×16,384-byte accepted buffer
with48×16,384 bytes of temporary kept metadata and reuses the pending buffer.
Its allocated bytes reduce2,145,088→1,751,872, but requests rise16→17 because of
final shrinking. Retained output falls559,008bytes. These are requested
capacities, not physical allocator sizes or process peaks.

## Regressions and limits

Ordinary total CPU pair1 rises15.625ms. Ordinary total process peaks both rise:
106,893,312→107,298,816 bytes and106,516,480→107,282,432 bytes. Allocation total
peak falls233,472bytes in pair0 and rises372,736bytes in pair1. Its pair1 wall
also rises159.1394→160.2509ms. All these captures are retained.

Ordinary staged CPU decreases250→125ms and171.875→140.625ms; staged wall
decreases650.3296→590.4341ms and585.2531→584.3199ms. They include observer/ACK
cost and do not establish native or individual-kernel speedup. Parser code,
event/node work and parser request/byte totals are unchanged, despite differing
quantized CPU samples. Block0 streaming tree wall increases26.3961→27.7822ms.
The [complete122-row positive-delta table](performance/2026-12-04-group-parse-scan-regressions.csv)
includes every increase in matched non-control sample/warmup stage CPU/wall,
requests/bytes and root peaks/retained capacities, including timing fluctuations.
Original CSVs retain all values, not only improvements.

This is one serial windowless mixed-document workload. It does not establish
native presentation latency, physical peak-memory reduction or broad-corpus
CPU improvement. Retain/shrink uses transient metadata and can have different
costs for other conflict densities. Root tests cover both extremes, but are not
a broad native performance experiment.

## Evidence and reproduction

The clean matched producer is`ada7bd61db8a2b9e4ed58196ca97a06c62a47774`.
Two complete12-process schedules use the previous fixed ordering, reversed1MB
total/stages blocks,10KB/100KB controls and90s/1.5GB/5s guards. No process was
replaced or dropped. There are162 primary raw payloads,329 Git-source pins per
build and40 current tools. One atomic pair authority binds both archives.
The [diagnostic archive](performance/2026-12-04-group-parse-scan-diagnostics)
retains13 attempts /131 independently pinned files: eight probes, four native6
edit/selection × total/stages smokes (12 mapping proofs), and one logical census.
All2,312 earlier payload references, captured sources/environments and root lock
remain unchanged. New archive bytes are protected by -text.

Protocol3 names the PR38 baseline, adding inline/heap accounting and checked
Markdown epochs/events/nodes/candidates/accepted/output slots. Its37-field ROW,
26-field PROOF and44-column stage export keep old protocol1/2 meanings strict.
Retained reveal bytes are bound to40/12-byte layout and actual slots; extension
heap is bounded by the72-byte match layout and checked across equivalent proofs.
Fresh legacy reference frames verify extension semantics after timed END.
General audit can preserve rejected experiments; delivery CI binds this actual
accepted=true/speedup=false/24-cohort result.

Final review found four validator gaps, with no discrepancy in the captured
results or runtime semantics. A70-case regression suite first reproduced64
incorrect acceptances, then passed after requiring V3 dependency artifacts and
exact streaming feature sets, deterministic work in every sample and warmup,
frozen scan output capacity and its retained budget, and fixture-supported
original-state extension storage with paired original/edited budgets. These
validator changes preserve the frozen producers and original payloads.

PowerShell7.3/.NET7+, full Git history and the pinned lock are required:

```powershell
pwsh -NoProfile -File docs/performance/2026-12-04-group-parse-scan-cpu/audit-evidence.ps1
```

For fresh protocol3 capture, freeze clean sources with
`scripts/build-phase8-edit-costs.ps1`, then run both complete
`Get-Phase8EditCostSchedule` schedules through `scripts/profile-phase8-edit-costs.ps1`
with explicit **`-Protocol 3`**, matching CPU/allocation binaries and manifests,
and fresh output directories. Package all raw/build/source/tool identities before
auditing. The historical [Protocol2 example](phase-08-grapheme-reveal-costs.md)
is tied to its clean PR38 checkout and explicitly passes `-Protocol 2`.

Full12-command Rust verification, targeted streaming-feature tests, portable
old/new protocol/model suites and real archive mutations pass before delivery.
No unsafe code, package addition, normal core/parser API change, default SIMD,
release recipe, power/priority/affinity or system tracing change is introduced.

## Remaining work

Parser initialization still requests25.59MB, and streaming ownership still needs
129,333 requests in the detailed1MB probe. Guessing arena reservations or
buffering events is not justified by these data. Constructor/storage attribution
and owned metadata/string strategies need a separate measured slice. Scanner
callback attributes/strings, its620,640-byte1MB final-sort buffer, and wider group boxes also remain allocation sources.
Incremental/background preparation, revision/block reuse, viewport/layout caches,
giant-line shaping, larger/native/physical IME/accessibility acceptance, stack
integration and the Phase9 gate remain open.
