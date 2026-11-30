# Phase8 — remaining parse builder allocations (Slice10)

This continues the proposed, unmerged stack above [Slice09](phase-08-metadata-ownership.md). It attributes the remaining syntax-builder System requests before selecting a bounded list-item child-vector hint. Grammar, source ranges, streaming/first fallback, public owned metadata/const/clone/Debug/Send+Sync contracts, node layout and scalar scanning policy stay unchanged.

## Before gate and selection

Instrumentation-only a3c084525703b802a365e9cec00016bda2d553f0 preserves the preceding default hint policy. Explicit fixed per-invocation counters measure child pushes, node payload construction and stack creation/growth. Payload contains existing metadata-string intervals; subtracting their frozen totals once yields exclusive components. Remaining destruction, including parser and builder-stack teardown, belongs to other. Logging and shape traversal follow the attributed intervals. Normal builds omit these probes.

The edited10MB syntax residual before optimization:

| Exclusive component | Allocations | Reallocations | Requested/growth bytes |
|---|---:|---:|---:|
| Child vectors |862,061|129,326|128,613,168|
| Node payload |301,720|0|26,551,360|
| Builder stack creation/growth |1|1|224|
| Metadata strings |86,206|0|344,824|
| Other |0|0|0|
| Total residual |1,249,988|129,327|155,509,576|

Other includes211,288,576bytes of deallocation requests. Node payload includes metadata storage/auxiliary conversion and destruction of yielded events; on these fixtures its allocated bytes equal301,720metadata boxes ×88bytes. These are allocation intervals, not allocation origins or exact live heap attribution. All372main before allocator-only/streaming counter values match.

There are86,206list items:43,103with one child and43,103with two. They retain344,824slots, despite needing only129,309elements. SyntaxNode remains48bytes on this measured64-bit target. Select initial capacity2for ListItem, preserving geometric growth thereafter. Predicted saving is172,412slots ×48 =8,275,776bytes, without changing calls/growth counts on the six fixtures. Paragraph is deliberately unchanged:86,206of129,310paragraphs have at least three children, so blindly reducing all initial capacities would add growth widely.

Optimized source7f48f4a87d5a38d4c20d899a661f5deae52e809b changes only the selected existing hint. The independent one/two-child bound fails on the old policy (4,096slots vs2,048budget), passes after selection, and fails again under the old-hint mutant. Empty and1/2/3/4/5/257-child nodes preserve order and owned clones. A wide list item with at least three children may require one additional growth relative to the old initial4; this is a source-level tradeoff, not a measured universal speedup.

## Allocation results

Edited parse, decimal System requests/growth and net retained requests:

| Fixture | Allocation / reallocation calls (unchanged) | Requested/growth bytes before→after | Net retained requests before→after |
|---|---:|---:|---:|
| Mixed10KB |1,344 /155|372,424→364,168|155,567→147,311|
| Mixed100KB |13,374 /1,334|3,260,300→3,177,548|1,509,059→1,426,307|
| Mixed1MB |133,623 /12,991|43,681,327→42,853,807|16,269,734→15,442,214|
| Mixed10MB |1,336,206 /129,385|377,703,196→369,427,420|156,414,515→148,138,739|
| Unicode single line |8 /1|2,673,514→2,673,514|384→384|
| Metadata-dense |500,015 /46|92,457,256→92,457,256|34,833,577→34,833,577|

The10MB reduction is8,275,776bytes:2.2%of requested growth and5.3%of net retained requests. Child slots fall2,679,441→2,507,029while node count/layout, metadata capacity and per-frame semantic data remain unchanged. Smaller mixed fixtures save8,256/82,752/827,520bytes. There are no list items in the two controls, and their requests stay unchanged. This reduces capacity/request bytes, not allocation-call counts or exact OS heap.

## Normal timing observations

Edit parse medians in milliseconds, with min–max (five samples except10MBone):

| Fixture | Before | After |
|---|---:|---:|
| Mixed10KB |0.6492 [0.6207–0.6801]|0.6238 [0.6052–0.6496]|
| Mixed100KB |4.7582 [4.6884–5.5032]|4.8817 [4.6835–5.0130]|
| Mixed1MB |69.8970 [65.8830–121.7434]|52.7963 [49.5302–64.1340]|
| Unicode single line |2.9705 [2.0644–4.4357]|2.5796 [2.0895–2.7110]|
| Metadata-dense |139.9934 [134.9410–142.0427]|141.5425 [131.1946–180.2672]|
| Mixed10MB (one each) |539.2523|540.7635|

Mixed100KBmedian worsens2.6%, dense1.1%,10MBsingle observation0.3%; initial1MBimproves24.5%but has a121.7msbefore outlier. Even the unchanged single-line control shifts, so timing cannot be attributed solely to this hint. Normal1MBABBA medians are55.8781/51.0949/75.5075/54.6557ms: the second after cohort worsens substantially (max108.1833ms), and ranges overlap.10MBABBA single observations are651.8703/647.7726/483.5133/550.8828ms. All adverse data remains in the archive. The resource improvement is reproducible; a consistent CPU latency benefit is not established.

## Evidence and limits

Matched six-fixture before/after captures use separate frozen normal, allocator-only and detailed executables. Small/control runs request1warmup/5samples;10MB0/1; normal1MB and10MB ABBA retain those respective settings. No layout; Obsidian/ConcealInactive; same one-byte insertion at zero;90s/1.5GB observed-working-set guards and200mssettle. Unfavorable observations remain published. Requests/capacities, process working set and native latency are distinct quantities. Instrumented timings include substantial counter/diagnostic overhead.

The normal10MBwhole-child elapsed time worsens9.0552→9.3971swhile observed peak working set falls459,538,432→451,129,344bytes. That process includes setup, load/edit and untimed metadata work; its duration is neither parse-only timing nor native input latency. Both quantities remain in processes.csv for every cohort.

The actual1s interrupted control terminated at1,322.7ms while emitting allocation telemetry after builder computation. Only the source_text metric payload is fully recorded, and its parent call lacks confirmed completion, so it is retained as incomplete. Earlier document/snapshot timing rows survive. Ownership/builder call1is censored without fabricated numeric rows. This is not a completed parse latency or proof that an internal computation was interrupted; synthetic prefix/CRLF cases cover recovery.

The [portable archive](performance/2026-11-30-builder-allocations/README.md) contains raw records, provenance, source/tool pins and independent request/capacity models. Final review and exact-head hosted CI outcomes are recorded in the stacked PR.

## Remaining Phase8 work

These are remaining measurements and profile-gated implementation candidates, not a claim that every proposed rewrite is necessary:

| Area | Remaining work / acceptance |
|---|---|
| Parse allocation | Metadata boxing/auxiliary storage and remaining child-vector growth still dominate call counts. Evaluate the value against API, const-access and node-size costs before changing representation. Parser/source costs remain separately measured. |
| Background/incremental processing | Parse coordinator with revision checks/cancellation; block reuse; incremental projection; incremental Markdown parsing with an explicit full-parse fallback. Preserve stale-result, edit and IME correctness. |
| Viewport/layout | Block-height index, viewport virtualization and layout cache where complete native profiles justify them. Existing reconciliation/layout APIs require incremental reuse rather than a second unrelated pipeline. |
| Giant-line shaping | Profile cosmic-text shaping/wrapping and Unicode/BiDi/IME-safe segmentation/windowing. The2026-11-28million-scalar baseline took about23sfor base-text viewport shaping; the allocation work here does not establish a fix. |
| Native measurement / integration | GPU, presentation and input latency; exact/foreign heap; Windows/macOS native and IME acceptance; integrate the authorized PR stack and rerun main CI/performance regressions before declaring Phase8complete. |

Phase9then remains the library/1.0gate: API stability, accessibility semantics, fuzz/no-panic corpus, dependency-upgrade acceptance, adapter documentation and final platform/IME acceptance. See the [roadmap](roadmap.md).

Final review fixes validate numeric-parent order at the transcript byte position, reject duplicates after builder completion (including torn prefixes), and route detailed reanalysis through a builder-aware parent fork/pipeline. This recovers a lone b cut after an earlier completed call without changing historical collectors or raw logs. Collector31LF/CRLF, pipeline6end-to-end interruption/nested-state cases, request-model6and archive-integrity6cases cover the composed behavior. Final source verification remains327default/339all-feature passes (one ignored each), with vendor/static/public-example checks.
