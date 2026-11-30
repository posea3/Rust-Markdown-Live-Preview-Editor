# Phase8 — metadata ownership and cross-chunk replacement (Slice09)

This continues the proposed, unmerged stack above [Slice08](phase-08-parser-init-allocations.md). It completes the deferred rope replacement coverage, then measures event→owned-syntax strings before selecting buffer reuse. Parser/tree sizing, compact SyntaxNode layout, default scalar scanning and grammar stay unchanged.

## Cross-chunk contract

The1.5MB source repeats Unicode/CRLF text. A30KB replacement at45000..75000 is checked against the actual rope and must cross at least4chunks; the replacement itself is30,720bytes. Exact Document text and old/edited snapshots survive forward and inverse transactions, with monotonically increasing revisions. The allocation integration test repeats full text checks on original, edited and restored states, requiring0output reallocations and at most source length+512requested bytes. It also requires the counter to observe the owned output.

The narrow15..30mutation fails the actual chunk-span assertion. Restoring generic Display→String flattening fails the zero-growth budget. Production document code did not change; the test extension closes the Slice08 deferred Minor.

## Measured selection

Instrumentation-only **f90a80c0e10ed3e94b7e2c5c9a5c9e3154c9d1c2** preserves the preceding normal copy expressions and input drop order. Detailed per-parse observers split13string field groups by borrowed/inlined/boxed CowStr representation. Each nonzero cell records conversion calls, input bytes, result capacities and six allocator counters. At most39cells are emitted after attributed work; explicit empty frames distinguish no conversions from missing data. Observers live on the stack and pass through private builder arguments, without TLS or a global observer.

All372main before detailed/actual-streaming counter values agree. On the edited10MB fixture:

| Field / representation | Calls | Input bytes | Result capacity | Conversion allocations |
|---|---:|---:|---:|---:|
| Fenced info / borrowed |43,103|172,412|344,824|43,103|
| Display math / boxed |43,103|560,339|560,339|43,103|
| Link destination / borrowed |43,103|172,412|172,412|43,103|
| Link title and reference / borrowed |86,206|0|0|0|

The dense fixture's250,001one-byte footnote labels retain2,000,008bytes of String capacity. Generic CowStr Display conversion grows even short outputs to a minimum capacity; link fields already use exact borrowed-str copies. Already-owned math buffers are copied despite being transferable. This selected CowStr::into_string: transfer boxed buffers and allocate independent, exact-length strings for borrowed/inlined values. No new cache, unsafe implementation, dependency or public API is needed.

Optimized runtime **5f5786ccf3d2100c92b3185d21289ed1bd14f2a5** consumes those CowStr values. The ownership tests cover16strings across all13field groups, each representation, Unicode, boxed pointer reuse, exact capacity, borrowed ownership, source drop and independent clones. Counter scopes remain independent across nested observers; early fallback stops before later metadata events. Box-copy, link-copy, small-output-overreservation and lost-label mutants all failed the resource/value assertions, then restored suites passed.

## Allocation results

Edited parse results, decimal System requests/growth and net retained requests:

| Fixture | Allocation calls before→after | Requested/growth bytes before→after | Net retained bytes before→after |
|---|---:|---:|---:|
| Mixed10KB |1,387→1,344|373,155→372,424|155,739→155,567|
| Mixed100KB |13,805→13,374|3,267,627→3,260,300|1,510,783→1,509,059|
| Mixed1MB |137,933→133,623|43,754,597→43,681,327|16,286,974→16,269,734|
| Mixed10MB |1,379,309→1,336,206|378,435,947→377,703,196|156,586,927→156,414,515|
| Unicode single line |8→8|2,673,514→2,673,514|384→384|
| Metadata-dense |500,015→500,015|94,207,263→92,457,256|36,583,584→34,833,577|

The10MB edit removes43,103allocations (3.1%),560,339bytes of new boxed-math output allocation and172,412bytes of excess fenced-info capacity. Requested growth falls732,751bytes (0.19%); retained requests fall172,412bytes. Constructor/source/decode scopes remain separately measured; the tree and syntax layout do not change. On dense metadata, string capacity falls2,000,008→250,001bytes; net retained requests fall1,750,007bytes (4.8%). Allocation calls stay the same because borrowed labels still require ownership. A plain single line has no retained string metadata and no measured request change.

The independent model compares actual outer allocator deltas with measured conversion allocation/byte deltas, and final retained-byte deltas with output-capacity deltas for every paired frame. It does not infer heap buckets or copied-byte volume from realloc counters. The decoded boxed input's previous destruction lies outside the conversion interval; transferring it changes subsequent ownership rather than duplicating it.

## Normal CPU observations

Initial edit parse medians in milliseconds, with observed min–max (five samples except10MB one):

| Fixture | Before | After |
|---|---:|---:|
| Mixed10KB |0.6146 [0.5946–0.6577]|0.6572 [0.5976–0.7504]|
| Mixed100KB |4.7607 [4.5574–4.8477]|4.6413 [4.4654–5.0417]|
| Mixed1MB |49.5004 [49.0202–52.9105]|59.4955 [52.3084–75.6559]|
| Unicode single line |2.4258 [2.2854–2.9909]|2.2743 [2.1353–2.8170]|
| Metadata-dense |134.4761 [131.5098–139.6657]|133.1782 [126.7471–405.7755]|
| Mixed10MB (one each) |1589.9551|482.2488|

The1MB initial median worsens20.2%,10KB6.9%, and dense data has a405.8msoutlier. These are retained. Normal1MB ABBA medians are53.9640/52.8251/49.3887/49.7117ms with overlapping ranges;10MB ABBA single observations are501.4838/478.4656/525.3917/533.9978ms. The initial10MB gap is not representative of those controls. The source/call-count and retained-capacity reduction is reproducible; a consistent CPU latency improvement is not established. Process elapsed/working-set data remains alongside parse-only times in raw processes.csv.

## Measurement limits

Normal CPU, allocator-only requests and detailed ownership probes use separately frozen executables. Featured timing is perturbed by global allocator atomics, iterator snapshots and conversion probes. Requests/growth, retained String capacity and observed process working set are different quantities; they do not establish exact heap, copied bytes, foreign allocations or native GPU/IME latency. Destruction of yielded input outside the conversion interval belongs to syntax/parser residual work; allocation origin does not imply final ownership.

Six existing fixtures remain byte-identical. Main no-layout mixed10KB/100KB/1MB, Unicode single-line and metadata-dense runs use1warmup/5samples;10MB uses0/1. Normal1MB and10MB ABBA confirmations retain their respective settings. All owned children have90s/1.5GB observed-working-set guards and200mssettle. The1s interrupted control actually terminated at2.59s after a completed parse, during untimed metadata work. Its completed scopes are retained; no parser censor is fabricated. Synthetic torn cases exercise unfinished frames. Main before/after comparisons exclude that interrupted cohort.

All comparisons are specific to this Windows/MSVC Rust1.90/i5-3570 host and settings. Normal distributions, unfavorable observations and process metrics belong in the [portable archive](performance/2026-11-30-metadata-ownership/README.md). An observed request reduction does not prove a universal latency gain. Exact-head hosted CI and final review status are recorded in the PR after source completion.

Local verification after the final review fixes: default workspace326passed/0failed/1ignored, all features335/0/1 and vendor scalar/SIMD/allocator interval63/72/1; fmt/check/Clippy/rustdoc/public examples and prior extraction suites pass. New extraction coverage has31cases under both LF/CRLF; archive integrity coverage has12cases. Completed calls survive a following CRLF delimiter cut, confirmed partial ownership counters obey all five unsigned parent bounds, and each of62paired completed frames matches sparse field/representation calls and input bytes. These per-frame checks include warmups and catch cancelling attribution drift that unchanged medians and totals cannot establish.
