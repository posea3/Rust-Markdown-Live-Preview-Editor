# Phase 8 — parser initialization and source flattening (Slice08)

This continues the proposed, unmerged Phase8 stack above [Slice07](phase-08-parse-allocations.md). Windows measurements attribute the actual editor constructor requests before changing source flattening and parser reservation. The parser remains streaming; compact syntax storage, public text/syntax contracts, dialect/options and scalar default remain unchanged.

## Measured selection

Instrumentation-only **e514a9e0b749659cab397900615268d2eb0546bc** keeps the preceding algorithm. Edited10MB constructor requests partition as follows. Byte figures are decimal allocator requests/growth, not copied bytes or exact heap.

| Exclusive constructor category | Allocation calls | Reallocations | Requested/growth bytes |
|---|---:|---:|---:|
| Tree nodes |1|4|240,000,000|
| Spine |1|0|32|
| Storage vectors |3|28|3,155,968|
| Other initialization |43,104|0|344,832|
| Total |43,109|32|243,500,832|

The tree accounts for98.56% of requested growth. Its2,758,593 first-pass nodes, including the dummy root, occupy48bytes each; the original source-length heuristic starts312,500slots and grows to5,000,000. The long Unicode plain-line fixture needs only3nodes but reserves83,333slots (3,999,984bytes). All six fixtures reserve128unused link entries at construction. These are internal first-pass nodes, not the final SyntaxSnapshot node count.

Source flattening is independent:10MB load requests16,777,312bytes with14reallocations; edit requests10,485,856bytes with15reallocations. Generic Rope Display→ToString grows its output while traversing chunks.

Candidate **30b28db3cd00baf316a745f96ab344575216d69d** uses exact rope byte length to allocate the output String once, then appends borrowed chunks for Document::text and DocumentSnapshot::text. Slices and inverse-edit text remain separate paths. First-pass tree storage starts at128slots and grows normally; links start empty until needed by inline parsing. No source cache, grammar change, node-layout change, new unsafe code or dependency-version upgrade is involved.

The tradeoff is deliberate: more vector growth operations, and final power-of-two capacities can exceed the preceding heuristic for some densities/sizes. The1MB mixed and metadata-dense fixtures exercise that cost. A small initial reservation does not bound total parser memory or promise faster parsing for every document.

## Allocation results and costs

Edited constructor requests, paired with the same fixtures/options (five samples, except10MB one):

| Fixture | Before requested/growth bytes | After | Before→after reallocations |
|---|---:|---:|---:|
| Mixed10KB |253,312|200,064|12→13|
| Mixed100KB |2,438,304|1,600,928|18→22|
| Mixed1MB |24,437,976|25,593,560|26→34|
| Mixed10MB |243,500,832|204,817,184|32→43|
| Unicode single line |4,010,256|6,176|0→0|
| Metadata-dense |48,010,548|50,331,956|5→13|

The10MB constructor reduces requested growth by15.9%; tree capacity becomes4,194,304slots instead of5,000,000. Source preparation becomes10,000,096bytes/load and10,000,097bytes/edit, with0reallocations in both (formerly14/15). Iterator scratch requests remain included; exact source capacity does not imply one allocation for the entire operation. Whole edited parse requests decrease417,595,114→378,435,947bytes (9.4%), while allocation calls stay1,379,309 and reallocations increase129,384→129,385. Final retained syntax requests stay156,586,927bytes: the savings are temporary, not another SyntaxNode compaction.

The1MB constructor grows4.7% and metadata-dense4.8%; whole-parse requests increase2.0% and2.2%, respectively. Their final tree capacities grow500,000→524,288 and1,000,000→1,048,576. All62before/after final-syntax retention pairs remain equal. Removing initial link storage moves the allocation into decoding when links exist; documents without links avoid it. Reduced requests do not mean every fixture makes fewer calls or every process has a lower working-set peak.

## Normal CPU observations

Initial edited parse medians, milliseconds; brackets show the observed min–max, not confidence intervals:

| Fixture | Before | After |
|---|---:|---:|
| Mixed10KB |0.6525 [0.6368–0.8526]|0.6331 [0.5989–0.6621]|
| Mixed100KB |5.1820 [4.9910–5.4096]|4.6035 [4.5206–4.9865]|
| Mixed1MB |54.1166 [52.6757–56.3037]|51.8434 [48.6025–52.9506]|
| Unicode single line |4.0800 [4.0247–4.3593]|2.2720 [2.2357–2.6113]|
| Metadata-dense |145.5824 [141.7366–183.9320]|137.7454 [133.7010–149.8806]|
| Mixed10MB (one sample each) |1273.8298|589.2776|

The initial10MB pair varies too widely to represent a stable speedup. Additional normal10MB ABBA observations are **543.6264 /581.1070 /500.8098 /533.6196ms**, each zero-warmup/one-sample. Normal1MB ABBA medians are **51.5510 /65.3040 /51.6642 /61.7457ms**, with overlapping ranges. These controls do not establish a consistent latency improvement. The accepted result is the reproducible request reduction and explicit memory tradeoff; no general CPU speedup is claimed.

Initial normal10MB child elapsed time worsens9.07→12.05s even though the edited parse observation improves. Its observed peak changes475.7→438.3MiB, while the extra before peaks are431.3/474.9 and after438.2/431.1MiB. Keep these process observations separate from allocator-request accounting and parse-only time.

## Measurement contract

Normal binaries establish CPU timings. Allocator-only binaries measure the actual outer streaming path with stats_alloc0.1.10 wrapping System. Detailed binaries additionally snapshot each iterator next and allocating internal vector operation. Four exclusive constructor categories sum to total in all six fields and match the enclosing parser_init interval. Shapes record source length and capacities. Constructor data is frozen before iteration; output is emitted after attributed work. Payload allocation outside vector push belongs to the residual, regardless of final ownership. None of the featured timings establishes normal latency.

Stats are process-global, potentially affected by other threads. Allocation bytes include positive realloc growth; deallocation bytes include shrink; bytes_reallocated is signed net growth, not the sum of new target sizes. These counters do not measure foreign allocations, allocator bucket sizes, exact peak/live heap or bytes copied. Net requested bytes retained after parsing remain the same SyntaxSnapshot storage; this slice primarily removes temporary reservations.

All main cohorts use no layout, Obsidian, ConcealInactive, the existing fixed source generators and an ASCII insertion at byte0 (caret0→1). Mixed10KB/100KB/1MB, single-line and metadata-dense use one warmup/five samples per load/edit; mixed10MB uses zero warmups/one sample. Normal1MB ABBA confirmation alternates frozen before/after executables in fresh processes, each with one warmup/five samples; the added10MB ABBA uses zero warmups/one sample each. These conditions differ from older layout-enabled measurements; compare within this archive.

Each owned child has a90s/1.5GB observed-working-set guard,20ms polling and200ms settle. The intentional one-second detailed interruption is retained as censored data, with no completed constructor attributed. Raw confirmed lines determine completion; torn counters never become completed summaries. Process peaks are observed working set, not heap accounting. Background system activity and the single Windows/i5-3570 host limit inference;10MB results are single observations. Native GPU/presentation/IME latency and giant-line shaping remain separate work.

## Verification and evidence

Focused work bounds were observed failing against the original paths, passing after modification, and failing again when each old flatten/tree/link reservation was restored. They cover empty input, large chunked Unicode/CRLF, old snapshots after edits, sparse size boundaries and the measured10MB constructor budget. Upstream event/range comparisons additionally exercise growing-tree boundaries; existing512 event/iterator/callback cases and1024 full-syntax/four-dialect cases remain.

Workspace default325passed/0failed/1ignored; all features331/0/1. Vendor scalar63, optionalSIMD72 and allocator interval1passed. fmt/check/default and all-feature Clippy/rustdoc, public examples, allocation examples and existing collector suites pass. The new extractor has29 behavioral cases, run from both LF and CRLF copies. Exact-head three-OS CI is recorded in the PR after the source is fixed.

The fresh whole-branch review identified four validation/recovery issues. Regression fixes normalize test fixtures before applying mutations, verify all26captured source pins against their Git revisions and8tool pins against current files, compare every ABBA semantic row to its matching primary normal fixture/sample, and reject missing modes after a document begin. The archive integrity suite includes a valid archive and7rejected mutations, including false source/tool hashes, missing history and paired ABBA digest drift. CI fetches full history for the historical checks. Captured hashes are preserved; LF/CRLF representations are verified explicitly. The focused snapshot test still edits within its first chunk; a multi-KiB cross-chunk replacement extension is deferred as Minor, with whole chunked-document text and old revisions already exercised.

The [portable archive](performance/2026-11-29-parser-init-allocations/README.md) contains all raw timings/traces, process guards, derived counters, constructor shapes, semantic metadata, source/binary identities, lock snapshot and an independent audit. The audit enforces exact sample membership, provenance mapping, counter partitions, cross-mode counts, unchanged final syntax storage and recorded tree/spine request models. Frozen executable hashes identify the actual captured binaries; binaries are not committed and no independent bit-for-bit rebuild is claimed.
