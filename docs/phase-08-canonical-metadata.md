# Phase8 — canonical metadata and math paragraph storage (Slice11)

This continues the proposed, unmerged stack above [Slice10](phase-08-builder-allocations.md). It measures metadata backing and remaining child capacity before selecting three canonical metadata values and one paragraph hint. The explicitly requested Slice10 archive README now describes five exclusive builder components plus their total. Historical tools/raw evidence and root lock bytes remain unchanged.

## Measured selection

Instrumentation-only3c9a07168e31936a8b921dcb9b7ba63405edc9aa preserves the old production storage policy. Fixed post-interval storage rows classify metadata by value, count actual boxes separately, and split child storage into math-first paragraphs, other paragraphs, list items and other nodes. No per-node logging or normal-build census is introduced. Before allocator-only/detailed totals agree across62parse frames and372Stats fields.

The10MB edited before frame contains:

| Metadata category | Values / boxes | Box bytes |
|---|---:|---:|
| Empty heading |43,102|3,792,976|
| Plain block quote |43,103|3,793,064|
| Unordered list |43,103|3,793,064|
| Code / table / link / display math, each |43,103|3,793,064|
| Total |301,720|26,551,360|

The selected first three categories account for129,308boxes/11,379,104bytes. All43,103math-first paragraphs have one child, zero wide cases and four initial slots. Other paragraphs include86,206wide cases, and list items already have the preceding bounded policy. The measured candidate saves three slots per math paragraph:129,309slots×48bytes =6,206,832bytes. Ordinary paragraphs and list items retain their policies.

## Representation and correctness

Optimized73937ee8ab9c34f7ea103f5ba4ad37967333ff0b stores exactly empty heading `{id:None, classes:[], attributes:[]}`, plain quote `{kind:None}` and unordered list `{start:None}` as immutable static values. A private tag occupies existing alignment padding; measured SyntaxNode size remains48bytes. All other metadata stays independently Box-owned. There is no dynamic cache, interning table, dependency change or unsafe code.

Classification uses the supplied metadata value, including for mismatched SyntaxKind. `new` still exposes None, and every `with_metadata` transition resets the tag. Reserved-but-empty heading vectors may release their spare storage. Const access, value equality, compact/pretty Debug, clone/source-independent ownership and Send+Sync contracts remain available. The tradeoff is small static storage and an extra tag dispatch when metadata has no box; the private field representation changes without growing the node.

A Paragraph whose first pushed child is DisplayMath starts with one slot. A wider math-first paragraph can incur an additional growth before returning to Vec's geometric policy. No pre-count/replay or broad shrink pass is added. Empty, one-child and widths2/3/4/5/257 retain ordering and owned Unicode/CRLF content; ordinary first-Text paragraphs keep four initial slots.

Resource tests fail on the old implementation:1,024selected values retain90,112box bytes; public repeated-heading and math-paragraph tests retain189,952and342,528request bytes, exceeding114,688and209,920budgets. All pass after optimization. Restoring old boxing and old math capacity separately makes their unit/public budgets fail again. Full source verification passes329default/346all-feature tests (one ignored each), vendor63scalar/72SIMD/1allocation checks, static/docs/counter/public examples and compatibility extraction checks.

## Actual allocation results

The10MB edited parse matches the before-gate prediction exactly:

| System request / storage | Before | After | Change |
|---|---:|---:|---:|
| Allocation requests |1,336,206|1,206,898|−129,308|
| Reallocation requests |129,385|129,385|0|
| Positive requested bytes |369,427,420|351,841,484|−17,585,936|
| Net retained requested bytes |148,138,739|130,552,803|−17,585,936|
| Metadata box bytes |26,551,360|15,172,256|−11,379,104|
| Child slots |2,507,029|2,377,720|−129,309|
| Child retained requested bytes |120,337,392|114,130,560|−6,206,832|
| Syntax nodes / metadata values |1,982,739 /301,720|1,982,739 /301,720|0|

Allocation requests fall9.7%, positive requests4.8%and net retained requests11.9%for this frame. Deallocations13, reallocations129,385and signed realloc bytes259,205,592remain equal. All three selected categories have zero boxes after; unselected backing and all other child categories remain equal. Unchanged parser/source/decode/constructor components and metadata string cells agree per frame, including warmups.

| Edited fixture | Allocation requests before→after | Positive requested bytes before→after | Net retained requests before→after |
|---|---:|---:|---:|
| Mixed10KB |1,344→1,216|364,168→346,712|147,311→129,855|
| Mixed100KB |13,374→12,082|3,177,548→3,001,788|1,426,307→1,250,547|
| Mixed1MB |133,623→120,694|42,853,807→41,095,415|15,442,214→13,683,822|
| Unicode single line |8→8|2,673,514→2,673,514|384→384|
| Metadata-dense |500,015→500,015|92,457,256→92,457,256|34,833,577→34,833,577|

These two controls have no selected metadata/math paragraphs and unchanged request vectors. Across all paired complete calls,62retention models reconcile child capacity plus eliminated box bytes,490category pairs preserve input shape, and744counter fields match allocator-only vs detailed totals. The archive checks49historical source and18current tool pins.

## Normal timing and adverse observations

Normal builds exclude allocation diagnostics. Edited parse milliseconds, median [min–max] over five samples;10MB has one observation per cohort:

| Fixture | Before | After |
|---|---:|---:|
| Mixed10KB |0.6252 [0.6012–0.7324]|0.6230 [0.6033–2.3227]|
| Mixed100KB |4.6517 [4.5590–4.8403]|4.9222 [4.7456–7.2690]|
| Mixed1MB |51.3424 [48.4388–72.9537]|77.3063 [60.8655–96.7975]|
| Unicode single line |2.6928 [2.2840–3.3815]|2.9059 [2.7820–3.0403]|
| Metadata-dense |130.1608 [125.9502–229.4284]|162.4703 [150.2596–191.1034]|
| Mixed10MB |696.2147|710.1594|

Initial medians worsen5.8%for100KB,50.6%for1MB,7.9%for the unchanged single-line control,24.8%for the unchanged dense control and2.0%for the10MB single observation.10KBmedian improves0.4%but has an adverse2.3227msafter outlier. There is no CPU improvement claim.

Normal1MBABBA medians are62.1691/69.7793/59.2136/52.1281ms, in before/after/after/before order. Both paired after medians are worse (+12.2%and+13.6%); ranges overlap and the first after maximum is107.8614ms.10MBABBA observations are605.3182/580.1930/623.2771/574.7669ms, with one favorable and one adverse after comparison. The resource-only draft retains this adverse evidence; a latency regression remains possible and requires further CPU/native validation before latency acceptance.

The normal10MBwhole-child elapsed time worsens10.3755→12.1893swhile observed peak working set falls451,137,536→432,402,432bytes. The process includes setup, load/edit and untimed metadata work; elapsed time is neither parse-only timing nor native input latency. Every process outcome remains archived.

## Evidence and limits

The [portable archive](performance/2026-11-30-canonical-metadata/README.md) retains matched six-fixture before/after captures, separate normal/allocator-only/detailed binaries, actual interruption, normal1MB/10MB ABBA and all process outcomes. Settings: NoLayout, Obsidian/ConcealInactive, one ASCII insertion at zero,1warmup/5samples for small/control fixtures,0/1for10MB,90s/1.5GB observed-working-set guards and200mssettle. Captures span2026-11-30 through2026-12-01 Asia/Seoul.

Storage rows follow builder completion and precede enclosing alloc-end. The collector requires numeric residual, shape and completed builder records at the current transcript position. It rejects premature/duplicate/invalid sparse rows, checks bounds/totals, and excludes pending parents from completed results. Missing metrics remain absent.44LF/CRLF collector cases and12composed prefix/nested-record cases cover recovery;32pure request/category/capacity/unchanged-component models cover controls and invalid deltas. The auditor checks each complete frame, including warmups, exact identities/provenance and cross-mode counters. Category-specific checks prevent cancelling backing/capacity drift from hiding behind unchanged totals. All124completed frames also reconcile absolute paragraph/list-item counts, one/wide distributions and slots against the independent builder census.

Nine archive-integrity cases pass: original evidence, invalid builder partition, cancelling metadata and child category drift in warmup calls, false historical/current pins, cancelling builder/constructor component drift, and a paired absolute slot transfer that preserves totals and before/after deltas. Existing protocols/tools/raw archives remain unchanged apart from the requested earlier README wording.

The actual1s control ended at1,152.9ms during load/parse call1after alloc-begin, before any numeric parse/storage row. Earlier document/snapshot records survive; known incomplete identities stay censored. This transcript does not locate the internal computation or demonstrate a storage-prefix cut; synthetic cases cover those boundaries. It is excluded from completed comparisons.

Requests and retained capacities are System allocator observations. They do not establish exact/foreign heap, copied bytes, native GPU/IME latency or a general CPU benefit. Instrumented timings include diagnostic overhead. Final review and final-head hosted CI details are recorded in the stacked draft PR.

## Remaining Phase8 work

These remain profile-gated candidates and acceptance work:

| Area | Remaining work / acceptance |
|---|---|
| Parse representation | Uncommon metadata boxes, child vectors and parser initialization still allocate. Evaluate broader representation/arena tradeoffs against ownership, const access, node size and measured CPU cost; do not infer a need for every rewrite from request counts alone. |
| Background/incremental processing | Revision checks/cancellation, block reuse, incremental projection and incremental Markdown parsing with explicit full-parse fallback. Preserve stale-result, edit and IME correctness. |
| Viewport/layout | Block-height index, viewport virtualization and layout cache when complete native profiles justify them; reuse existing reconciliation/layout APIs. |
| Giant-line shaping | Profile cosmic-text wrapping/shaping and Unicode/BiDi/IME-safe segmentation/windowing. Earlier million-scalar shaping cost is not resolved by these parse allocation changes. |
| Native measurement / integration | GPU/presentation/input latency, exact/foreign heap, native Windows/macOS and IME acceptance; integrate the authorized PR stack and rerun main CI/performance before declaring Phase8complete. |

Phase9then remains the library/1.0gate: API stability, accessibility semantics, fuzz/no-panic corpus, dependency-upgrade acceptance, adapter documentation and final platform/IME acceptance. See the [roadmap](roadmap.md).

Final review fixes reject impossible delimited numeric fields and infeasible numeric prefixes in interrupted records, require every positive child element to belong to a one/wide container, and cross-check absolute builder/storage censuses per frame. The three Important findings were reproduced before correction; captured production revisions/binaries/raw logs remain unchanged. The Slice12 follow-up resolves the explicitly requested cosmetic Minor by sorting numeric call IDs within the captured process/fixture order, including pending calls. Raw logs and numeric membership remain unchanged.
