# Phase8 — 1MB parse latency investigation (Slice12)

This continues draft [Slice11](phase-08-canonical-metadata.md) above PR30. The requested storage CSV order issue is fixed: numeric call IDs remain ascending within captured process/fixture order, including pending calls and IDs10–12. Three fresh processes produce identical frame CSV bytes. Historical raw logs stay unchanged; current tool pins and derived ordering are refreshed.

The latency investigation does **not** establish a persistent code-caused12–14%regression. Three local tuning candidates failed their declared acceptance gate and are not applied to production. The workspace release profile and SyntaxNode implementation remain unchanged from321cd94. The existing10MB storage savings remain intact. New opt-in streaming clocks and an improved measurement kernel make the limits observable.

## Matched storage-policy experiment

Instrumentation source2b42e914117372dcb9891d4ec905ff96187f7ad7 is expanded into one fixed owned source path. Non-syntax source files, toolchain, lock, fixtures and build roles match. Four declared counterfactuals vary only the preceding storage policies: old boxes/math4, canonical metadata/math4, old boxes/math1, canonical metadata/math1. They are diagnostic binaries, not production options. Normal and streaming-stage executables are frozen separately.

Each of four balanced position schedules contains all four policies. Prepared edited snapshots use the same insertion at zero, Obsidian dialect,2warmups/20samples. Verification/debug hashing precedes warmups; parse and explicit syntax drop have separate intervals. Normal parse medians in milliseconds:

| Block | Old | Canonical only | Math hint only | Current |
|---|---:|---:|---:|---:|
|0|50.390|60.075|61.145|59.406|
|1|52.488|55.564|53.684|51.508|
|2|53.381|54.520|53.871|51.053|
|3|56.813|50.738|53.568|52.459|

Current is slower in block0and faster in the other three. Neither isolated policy has a consistent adverse effect. Initial process/order variation is substantial; pooling all samples would hide it. Mixed100KB, Unicode single-line and metadata-dense controls and10MBscale observations remain published.

The unchanged full-pipeline normal ABBA medians are49.9674/51.8999/51.0723/50.6920ms in old/current/current/old order. The paired current observations are still adverse (+3.9%and+0.8%), with overlapping ranges and maxima138.6969and124.3334ms. These results do not erase Slice11's adverse data or identify the historical incident's cause. They do not reproduce a stable12–14%storage-policy penalty.

## Actual streaming attribution

The old parse-profiling feature buffers events, so it is not used to attribute the default streaming path. New streaming-parse-profiling retains the iterator and existing first-fallback/ownership path. Four coarse intervals freeze before a single diagnostic line: source_text, parser_init, stream_tree (decoding plus construction and parser destruction), source_drop. Per-call totals partition exactly. No per-event clocks or diagnostic census are added. Allocation diagnostics take precedence over streaming clocks, which take precedence over the older buffered diagnostics.

For current block3, component medians are0.3383ms source flattening,23.1936ms initialization and28.8606ms streaming decode/build. The total median is53.3780ms; component medians need not sum to the total median. The diagnostic outer parse median is62.8944ms. Output, call bookkeeping and return overhead lie outside inner intervals, so diagnostic outer times cannot be presented as normal-build performance.

A separate release-only constructor diagnostic rotated200,000calls per type. After two warm rounds, median per-call costs were44.609ns for empty headings,22.546ns for plain quotes and22.902ns for unordered lists; a typed-quote box control cost91.671ns. Multiplying these microkernel costs by the1MBselected-value counts gives roughly0.39ms, not an exclusive real-parse attribution or a proof of a historical cause. It did not justify a new metadata API/representation rewrite.

## Tuning candidates rejected

Release assembly shows separate push_child calls in the streaming builder. This motivated controlled candidates, without changing production:

| Candidate | Normal comparisons | Decision |
|---|---|---|
| Explicit inline hint on push_child |2/4prepared-snapshot pairs favorable; ratios1.1713/0.9522/1.0919/0.9739. Full-pipeline medians51.8443/51.7654/51.1519/51.8019ms. | Reject: inconsistent, below declared gate. |
| Small inline insertion plus outlined unchanged first-capacity hints |1/4preliminary fixed-core pairs favorable; ratios1.2924/1.0096/0.9411/1.0138. | Reject; the subsequent late-affinity stage trial is unaccepted. |
| Package-specific release codegen-units1 |1/4inherited-affinity pairs favorable; unrestricted ratios0.9835/0.9806/1.1079/1.0802. Full pipeline52.1498/52.9777/52.8287/54.1453ms. | Reject: no consistent gain. |

The predeclared normal gate required at least3/4favorable pairs and median improvement of at least3%, plus full-pipeline confirmation within3%or better on both pairs. No tuning candidate met it. Cargo package profile overrides are a workspace build choice, not a downstream-library guarantee. [Cargo profile documentation](https://doc.rust-lang.org/cargo/reference/profiles.html) describes the scope of code generation units and overrides.

## Measurement context and CPU-unaccounted time

The host is an Intel i5-3570with four logical processors. Pinning is diagnostic and is not native-app acceptance. Setting a child's mask after Start-Process returned proved too late in one trial:159.197ms was not before the measured-sample boundary. That raw trial remains in unaccepted.json and never enters summaries.

Explicit fixed-core runs now set only the owned launcher's mask for creation, verify the child's inherited mask, and restore the launcher in finally. Original/restored masks are recorded and validated. No machine power policy or system-wide trace is changed. Windows documents [affinity inheritance](https://learn.microsoft.com/en-us/windows/win32/procthread/inheritance).

Schema2of the kernel buffers timing output until the batch ends. Normal batch mode performs no per-sample I/O; an explicit between-sample mode retains the older behavior for diagnosis. Streaming diagnostics still emit their feature-only stderr records. Both modes use the same binary, input and inherited CPU mask:

| Block | Batch parse median ms | Between-output median ms |
|---|---:|---:|
|0|55.3590|71.5207|
|1|75.7516|71.2399|
|2|154.3875|54.5606|
|3|102.7869|67.4438|

Removing I/O did not produce a consistent speedup. These same-binary results expose substantial non-code variation. In batch block2, sample parse/drop wall intervals sum to3945.87ms while **all-process** CPU time is1421.875ms. A counter-relative residual, subtracting an additional31.25ms margin (two observed15.625ms Windows CPU accounting ticks), is2492.74ms. Whole-process CPU includes setup, verification and warmups; it is not parse-only CPU. The residual is conservative relative to the reported counters, not an exact scheduler trace. It shows time unaccounted for by reported CPU execution; it cannot distinguish descheduling, blocking or faults, identify another process, or explain the older historical run. No CPU frequency/thermal diagnosis is claimed.

## Evidence and validation

The [portable archive](performance/2026-12-01-parse-latency/README.md) retains 107 accepted cohorts: 95 kernel and 12 full-pipeline runs, 1746 kernel samples, 188 kernel warmups, 144 pipeline frames, five fixture identity groups and one explicitly unaccepted raw trial. It checks 99 source, 16 current tool and 324 raw capture pins. Each sample is parsed from raw output; identity, complete ordered row/marker membership, stage partition, observed guard, affinity and counterbalanced schedule checks precede summaries. The raw manifest binds the original bytes to their declared positions and rejects replay; it is not an independent timestamp of historical execution order. Pipeline edit digests match the prepared-snapshot kernel, and every published pipeline summary is checked against its raw samples. A failed reanalysis removes aggregate completion and derived outputs.

The requested numeric-order regression, streaming syntax/partition tests, CLI tests, 26 LF/CRLF protocol cases, 16 identity/schedule/counter models and 29 positive/adversarial archive cases cover the new tools. Local workspace tests pass: 331 default and 348 all-features, with two deliberately ignored diagnostics in each. Vendor scalar/SIMD/allocation suites pass 63/72/1 tests. Formatting, checks, warnings-as-errors Clippy (default/all/streaming), streaming tests, public examples, documentation and compatibility checks pass. One fresh whole-branch review found three Important audit defects; they were reproduced, fixed in one pass and verified by all 26 archive cases plus the full suite. Exact final-head hosted CI is recorded in the PR.

## Remaining Phase8 work

First reproduce CPU time and waiting separately in the actual native host on a quiet machine, including edit-to-presentation latency. The historical1MBincident remains unresolved. Do not ship a local hint merely to produce a positive number.

The next architectural candidates are revision-checked/cancellable background parsing, block and projection reuse, and incremental parsing with an explicit full-parse fallback. Existing ownership, source ranges, first fallback, stale-result rejection and IME correctness must remain intact. Viewport/height/layout caching, giant-line shaping, exact/foreign heap and native platform acceptance plus PR-stack integration still follow. Phase9remains API/accessibility/fuzz/dependency/adapter/1.0hardening. See the [roadmap](roadmap.md).

Slice13 follow-up resolves the deferred runtime/constructor items: the archive audit requires PowerShell7.3/.NET7+, checks40 constructor observations and pins their original log/historical benchmark source. The four derived medians reproduce; the0.39ms weighted estimate remains auxiliary, not exclusive parse CPU. See the archive README for the current reanalysis contract.
