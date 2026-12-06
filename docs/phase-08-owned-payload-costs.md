# Phase 8 public Strings, metadata boxes and deep child storage

Slice23 is proposed above the unmerged [PR41 parser copy/text slice](phase-08-parser-copy-text-costs.md).
Finite scalar/empty metadata now uses a constant value table; nonempty public
Strings remain independently owned. The child scratch window expands8→16frames,
with one8→12→16spill midpoint only at newly buffered depths8–15, then the
original32/64/... growth. Deeper frames retain the original Vec path. There is
no vendor parser capacity-policy change or growth outlining.

**Final allocation acceptance=true; CPU speedup claim=false.** These are separate
standalone parse/constructor and NoLayout preparation experiments, not a new
whole-editor/native/IME latency result. Phase8 remains open.

## Fixed measurement history

Windows64, Rust1.90.0, the unchanged root-lock snapshot and six frozen binaries
per source are pinned in [the archive](performance/2026-12-06-owned-payload/README.md).
Baseline `f0d77895f7180d4babab8b58004e70ea565a90c8` ran42processes. CandidateA
`ccd7c9049d3d3c29471009116ff5ebaa5f6ccc37` ran42 and was **rejected**: deep-wide
requests333390→319502 but requested bytes54863304→54863304 violated the fixed
strict byte gate. Its full data remains separate. Before further capture, the
spec/plan recorded another complete42process schedule for final candidate
`5fc1d2781f4ec4de957caa97497dd0b3caba33d8`: **126 timed processes retained,
without pooling or replacing an attempt**.

Each42process schedule is9 ordinary parse CPU batches16iterations/1warmup,
9 allocator parse batches1/1,3 counter-free constructor+drop batches32/1,
3 growth-census constructor+drop batches1/0 and9 each legacy normal/detail
NoLayout preparations1sample/0warmups. Every child has90s/1.5GB guards and a
five-second exit wait. Source bytes/digests and syntax-root Debug proofs agree
across all72 kernel processes and all three sources. The six original inputs
are byte-identical; the three added inputs are exactly1000000bytes each. The
original single-line input is1000000Unicode scalars/2666665bytes, and
metadata-dense is1000009bytes.

The first normal legacy child completed successfully, but its collector then
incorrectly required allocation logs. The original25row failure catalog and
recovery controller are retained. The remaining17children ran once; no timed
child was repeated for this postprocessing error. Future collection applies
allocation extractors only to detail builds.

## Allocation and retained storage

Counters cover one ordinary parse and drop. `requests` is allocations plus
reallocations. stats_alloc0.1.10 adds positive resize deltas to bytes_allocated;
this is not a sum of every full realloc target. This explains candidateA's
unchanged bytes despite fewer requests. Live census runs after END on a fresh
proof parse and excludes its own walk allocations.

| Fixture | Requests baseline→final | Requested bytes baseline→final | Metadata boxes baseline→final | Child slots baseline→final |
|---|---:|---:|---:|---:|
|mixed-10kb|1202→1202|291051→291051|172→172|2232→2232|
|mixed-100kb|11699→11699|2937855→2937855|1724→1724|21336→21336|
|mixed-1mb|116455→116455|34165934→34165934|17240→17240|237936→237936|
|mixed-10mb|1163884→1163884|295130447→295130447|172412→172412|2248408→2248408|
|single-line|9→9|2673225→2673225|0→0|2→2|
|metadata-dense|500072→500072|79873959→79873959|250001→250001|262148→262148|
|metadata-scalars|156681→108489|29713536→25472640|48192→0|239504→239504|
|deep-single|359023→359023|50235696→46543392|0→0|501433→424510|
|deep-wide|333390→319502|54863304→52196808|41664→41664|477184→421632|

All six original controls have identical request/byte counts. Scalar metadata
removes48192boxes ×88bytes =4240896bytes; deep-single removes76923retained slots
×48bytes =3692304bytes without increasing requests. Deep-wide removes13888requests
and55552slots ×48bytes =2666496bytes. Public String field counts, nonempty
counts, UTF8 lengths and capacities are unchanged for every fixture; private
owned-text census and metadata-vector retention do not increase.

| Fixture | Public String fields | Nonempty | UTF8 bytes | Capacity bytes |
|---|---:|---:|---:|---:|
|mixed-10kb|86|86|731|731|
|mixed-100kb|862|862|7327|7327|
|mixed-1mb|8620|8620|73270|73270|
|mixed-10mb|86206|86206|732751|732751|
|single-line|0|0|0|0|
|metadata-dense|250001|250001|250001|250001|
|metadata-scalars|12048|0|0|0|
|deep-single|0|0|0|0|
|deep-wide|27776|27776|27776|27776|

The complete per-field and depth-bin data is in observations.csv. String indices
0–9 mean fenced info, footnote definition, footnote reference, inline code,
inline math, display math, heading ID, heading class, attribute name and value.
Child bins0–3 mean depths0–7,8–15,16–31 and32+. Conversion calls/input bytes/
output capacities and allocator requests from the unchanged detailed ownership
extractor are published separately under `conversion/`; those inclusive
conversion counters are not the post-parse live String capacities.

## Ordinary parse CPU, work wall and process peak

Each row is one16iteration batch after one warmup, not a distribution. The
parent READY→END process CPU window includes acknowledgements/END formatting;
the work wall timer covers the parse/drop loop. CPU quantization and different
frozen binaries prevent an exclusive per-stage or statistical speedup claim.
Peak is the sampled whole process, including preparation, warmup and proof.

| Fixture | CPU ms baseline→final | Work wall ms baseline→final | Peak MiB baseline→final |
|---|---:|---:|---:|
|mixed-10kb|15.6250→15.6250|11.0022→10.8305|5.598→5.555|
|mixed-100kb|109.3750→109.3750|105.7340→115.3115|9.762→9.504|
|mixed-1mb|1000.0000→1031.2500|1008.8162→1089.9897|35.801→35.777|
|mixed-10mb|9250.0000→9859.3750|10162.4873→10147.1453|297.355→297.324|
|single-line|31.2500→46.8750|40.1833→40.8882|12.398→12.398|
|metadata-dense|2562.5000→2609.3750|2556.8947→2706.9943|86.504→86.340|
|metadata-scalars|984.3750→875.0000|975.9965→907.5556|32.734→28.969|
|deep-single|1843.7500→1875.0000|1840.9011→1940.6462|55.188→51.355|
|deep-wide|1859.3750→1859.3750|1853.0977→1960.2793|63.992→61.156|

In particular,1MB CPU increases1000→1031.25ms and10MB9250→9859.375ms despite
unchanged six-control allocation totals. Metadata-scalars CPU decreases
984.375→875ms; deep-single increases1843.75→1875ms and deep-wide is unchanged
1859.375ms. These are observed batch outcomes, not causal attribution. No
additional speculative growth outline is adopted from inclusive wall data.

## Constructor and growth/copy attribution

The constructor-only producer has no event/work, allocator or growth probes.
It executes upstream initialization plus drop; the algorithm/capacity ladder is
unchanged. The three32iteration CPU controls are:

| Fixture | CPU ms baseline→final | Work wall ms baseline→final |
|---|---:|---:|
|mixed-1mb|843.7500→921.8750|860.4294→915.5407|
|metadata-dense|1203.1250→1234.3750|1231.6367→1263.9375|
|single-line|46.8750→46.8750|47.8645→51.1366|

The separate cold growth producer adds diagnostic clocks. Explicit reserve-call
and push-call walls are subsets of the inclusive operation wall, which includes
node construction, reserve, push and instrumentation overhead. Implicit Vec
fallback growth belongs to push-call wall. These are wall observations, not
exclusive allocator/copy CPU. Pointer changes and relocated live-byte bounds
do not measure physical copied bytes.

| Fixture | Operation wall ms baseline→final | Explicit reserve wall ms baseline→final | Push wall ms baseline→final |
|---|---:|---:|---:|
|mixed-1mb|11.2512→11.7378|11.2438→11.7306|0.0010→0.0026|
|metadata-dense|24.1106→24.6060|24.0992→24.5967|0.0015→0.0010|
|single-line|0.0000→0.0000|0.0000→0.0000|0.0000→0.0000|

All raw node capacities, initial/midpoint/fallback requests, live-node bounds,
address changes, initial walls and overflow status remain in the machine
tables, including unfavorable values. No constructor CPU benefit is established;
allocator-internal growth/copy CPU needs a future stack/profile experiment.

## Legacy NoLayout parse preparation controls

These use the same library in the legacy normal/detail pipeline, with layout
disabled. Values below are the `parse` stage in each load/edit. The raw CSV
contains seven load and eight edit stage walls, without an enclosing total.
All15stages and process peaks are published; no whole-editor total or CPU is
inferred by summing them. Detail timings include atomic counters and logging.

### normal

| Fixture | Load parse ms baseline→final | Edit parse ms baseline→final | Peak MiB baseline→final |
|---|---:|---:|---:|
|mixed-10kb|0.9154→0.9078|0.7553→0.7098|5.773→5.809|
|mixed-100kb|6.2109→5.9207|5.8401→6.1729|10.188→9.898|
|mixed-1mb|56.4674→57.2218|54.7096→64.0724|41.602→41.547|
|mixed-10mb|532.0547→578.7557|518.0301→743.7500|351.867→351.953|
|single-line|2.5616→2.6879|2.4261→2.4843|24.770→24.797|
|metadata-dense|138.9605→145.1432|141.5684→143.6641|86.285→86.422|
|metadata-scalars|51.7267→51.6294|50.6530→51.3495|42.988→39.480|
|deep-single|94.8990→104.4977|94.4624→105.0199|106.684→101.883|
|deep-wide|100.3523→104.3163|100.6936→101.5342|88.605→86.223|

### detail

| Fixture | Load parse ms baseline→final | Edit parse ms baseline→final | Peak MiB baseline→final |
|---|---:|---:|---:|
|mixed-10kb|568.8257→392.9501|184.3705→137.3598|5.875→5.930|
|mixed-100kb|287.9446→431.6912|143.2952→139.8604|10.230→9.926|
|mixed-1mb|402.5353→465.8338|210.1469→220.8919|41.688→41.715|
|mixed-10mb|1271.1425→1220.0071|890.3223→908.8253|351.930→351.836|
|single-line|465.7895→300.5289|116.6481→98.7875|24.777→24.855|
|metadata-dense|548.8563→511.1428|290.0240→345.5854|86.383→86.242|
|metadata-scalars|303.2885→319.9061|177.4820→180.5734|43.711→38.852|
|deep-single|588.3261→518.9182|265.8118→238.8235|106.621→101.762|
|deep-wide|663.7527→480.6045|286.6625→270.4911|88.367→86.445|

All observed cost increases are listed without thresholds: **245 final and 203 rejected-A positive deltas** in [regressions.csv](performance/2026-12-06-owned-payload/regressions.csv). [deltas.csv](performance/2026-12-06-owned-payload/deltas.csv) preserves every paired value, including unchanged/decreased values and every noncost field; [observations.csv](performance/2026-12-06-owned-payload/observations.csv) preserves each source separately. Canonical audit re-extracts27detailed processes and verifies all126attempts, fixed raw identities, source/build/feature/recipe/collector pins, unchanged String census, rejected-A verdict and every published CSV row.

## Compatibility, limits and verification

Public enums still expose owned Strings. The finite20value table preserves
value/Clone/Debug/Eq and const metadata access; reserved empty capacity may be
discarded, as for the original empty heading. Nonempty Strings/vectors and
uncommon values keep independent boxes. On64bit Node48, Metadata88 and
OpenNode56bytes remain; declared child scratch is16×224=3584bytes, bounded by
4096bytes on every supported pointer width. The declared constant table is
20×88=1760bytes on64bit; linker layout was not measured. No package, unsafe,
default SIMD, release profile, public normal API or system setting changes.

Tests first failed for retained scalar metadata boxes, deep single capacity4
and deep9child capacity16. They pass with the new representation, depth
boundaries8/14/15/16/17/257 and0/1/4/5/8/9/10/12/13/16/17/33/257children,
including original deep fallback, owned order and repeated drain paths.
Workspace/all-target tests and Clippy, all-feature Markdown tests/Clippy,
prior exact-allocation suites and vendor scalar/copy/SIMD tests pass locally.
PowerShell models cover wire/census/CPU guards, source/features, strict gates,
raw rehash attempts, exact JSON timestamp text, legacy stage membership,
publication increases and successful/failing/link-safe scratch cleanup.

Growth wall wording now describes construction/reserve/push. Historical wire
fields and raw bytes are retained. The parser-copy and owned-payload recomputations remove
only its own marked flat GUID directory after boundary/link/ownership checks;
failed diagnostics retain their directory. Existing siblings and failed
unowned/older folders are not swept. Eight historical collectors stay unchanged;
historical protocols1–5 retain their original meanings and pass canonical audit.

## Reproduction

```powershell
./docs/performance/2026-12-06-owned-payload/audit-evidence.ps1
# Fresh Windows64 experiment, PowerShell7.3/.NET7+, clean committed source:
$run = Join-Path target/phase-08-owned-payload-costs ('fresh-' + [guid]::NewGuid().ToString('N'))
./scripts/build-phase8-owned-payload.ps1 -Directory (Join-Path $run builds)
./scripts/capture-phase8-owned-payload.ps1 -BuildDirectory (Join-Path $run builds) -Directory (Join-Path $run optimized) -Policy optimized
```

Fresh attempts have fresh producer/run identities and cannot replace these
canonical files. Executables are hashed and excluded from Git; bit-identical
rebuilds are not claimed. Four new CI steps exercise protocol regressions,
acceptance models, archive regressions and canonical evidence. Final-head
push+PR jobs on Windows/macOS/Linux and all24new step outcomes are recorded in
the PR body after they actually finish, without changing that tested commit.

## Remaining work

Public nonempty Strings and their metadata boxes remain (metadata-dense retains
250001boxes); depth16+child Vecs and broader wide/deep CPU tradeoffs remain.
Next Phase8 work is allocator-internal growth/copy CPU profiling and ordinary
1MB/10MB parse/preparation CPU regressions, followed by scanner strings/final
sort buffers, incremental/background preparation, viewport/layout caches,
giant-line and full native/IME/accessibility acceptance, stack integration and
the Phase9 library gate. This slice establishes bounded allocation savings;
it does not close Phase8 or establish CPU acceleration.