# Phase8 — native editor CPU and non-executing time (Slice13)

Windows protocol2 captures on 2026-12-02 show that the two total-only 1MB first edits take **13.587/13.637s wall and 13.438/13.469s reported UI CPU**. UI computation dominates these observations. The largest stage-mode CPU regions sit in rendering preparation, outside the parser scopes. No production CPU optimization or historical Slice11 cause is established.

The deferred audit items are also resolved: the TarReader audit declares and checks PowerShell 7.3/.NET 7+, and the constructor reader requires one ordered release/test envelope around all40 observations, the exact test name and one terminal success. It rejects an early success, unrelated test envelope and subsequent failure. The original raw log and historical benchmark source remain pinned; four warmup-excluded medians reproduce.

## Corrected native measurement

The feature-only scenario uses the actual winit editor, EditorSession insertion, LivePreviewState, cosmic-text, glyphon and wgpu. One frozen binary serves both total-only and stage roles: producer **89b7d302563515e1028633a67efc94275c847dba**, SHA256 **96CCCCEAB0BCA12BF075AED90E90BCEF106E5560190D424758C7CD18D6D6C931**. Cargo compiler-artifact JSON supplies its executable path, including alternate target directories. Each formal capture requires a frozen manifest binding the binary and producer sources; an arbitrary executable cannot inherit the checkout HEAD.

The observer verifies its named-pipe client's owned PID, window-owning UI thread and process/thread creation identities. The host is Intel i5-3570 with NVIDIA GeForce GTX1060 3GB, Dx12/Fifo. Recorded physical viewport is960×680, scale1, top scroll. Actual caret/selection and viewport/scroll/reservation identities are recorded before each edit and after each successful frame/reset.

An internal event inserts x at source offset0 and waits through RedrawRequested/render/queue.present return. Root wall freezes and the external CPU end snapshot is acknowledged **before** evaluating projection-current, source/display hashes, context or fresh references. A fresh EditorSession and BlockCache compute the expected display from the known fixture/caret and observed widget reservations; the observed display/cache is not an input. This checks stale/cache drift, while sharing production projection rules and observed widget geometry. Async assets can legitimately change reservation context after startup, so reset identity uses its own recorded reservation-bound reference.

Undo runs outside the edit interval. The next edit **and done** remain blocked until a real restored queue.present and its source/revision/reference/context proof. This also covers the final reset and surface retries longer than the former250ms timer;250ms settling begins after reset proof. Total/stage native smoke tests each exercise three edits and all three reset presents, then exit naturally. Internal driving and present return do not constitute OS keyboard/IME acceptance or physical photon latency.

The query-only observer reads [thread execution counters](https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-getthreadtimes) and [process execution counters](https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-getprocesstimes) in100ns units. Those units do not establish endpoint accuracy. CPU brackets include boundary overhead; process CPU includes other application threads. Controls and a31.25ms counter allowance prevent treating short scopes as exact costs. For example, confirm-0-total records80.002ms busy/78.125ms UI CPU,80.592ms sleep/0 CPU, and0.0013ms empty/0 CPU. The10KB total-only edit median is10.221ms wall/15.625ms UI CPU, exposing accounting granularity.

## First-edit results and limits

Four fresh balanced1MB processes use1sample/0edit warmups; each completes all startup/edit/reset/reference work and exits0 within the unchanged90s/1.5GB guard. Four10KB/100KB control processes use3samples/1edit warmup. Captures ran sequentially without concurrent builds/tests. These are host/scenario-specific observations, not warmed multi-edit acceptance.

| Cohort | Wall ms | UI CPU ms | Process CPU ms | Counter-relative non-CPU lower ms |
|---|---:|---:|---:|---:|
|confirm-0-total|13586.803|13437.500|13437.500|118.053|
|confirm-0-stages|14278.154|13515.625|13531.250|731.279|
|confirm-1-stages|15032.749|13890.625|13921.875|1110.874|
|confirm-1-total|13636.682|13468.750|13515.625|136.682|

The last column is max(0, host wall − reported UI CPU −31.25ms). It is counter-relative residual time, not exact scheduler, blocking, fault or GPU-wait attribution. Stage mode adds observer handshakes and remains separate from total-only measurements. The two total-only observations indicate substantial UI execution; comparing protocol versions does not establish a speedup.

The original protocol1 archive retains all16 processes, including eight90s-censored1MB3sample/1warmup runs and four shorter confirmations. Review found that its projection-current check preceded the end snapshot and reset/caret/viewport/fresh-reference proof was absent. It is now [explicitly exploratory](phase-08-native-cpu-wait-v1.md). A restricted legacy extractor can reproduce only its original byte-pinned raw manifest/cohorts. Missing proof is not reconstructed, fresh protocol1 captures are not certified, and protocol1/2 timings are not pooled.

## Remaining UI CPU regions

In each1MB stage sample, disjoint immediate child scopes plus counter gaps exactly reconcile the reported root UI CPU. The largest gaps are:

| Observer boundaries | confirm-0-stages UI CPU ms | confirm-1-stages UI CPU ms |
|---|---:|---:|
|accessibility.end → text_prepare.begin|5343.750|5453.125|
|text_prepare.end → surface_acquire.begin|5234.375|5437.500|

Together these regions account for10578.125/10890.625ms reported UI CPU. The first constructs table/card text specifications, buffers and text areas before glyphon preparation. The second builds selection/widget geometry, image/math draw requests and renderer batches before surface acquisition. These are observed boundary regions, not instruction-level attribution to individual helpers; bookends/protocol work also lie between probes.

Summed per-frame parse scopes report93.75ms UI CPU in each stage sample. Layout-refresh categories report2187.5/2218.75ms and widget reservations750/765.625ms. Categories can be nested/inclusive and must not be summed into an exclusive breakdown. These observations prioritize profiling the two rendering-preparation regions before another parser representation change.

## Evidence, validation and remaining work

The [corrected portable archive](performance/2026-12-02-native-cpu-wait-v2/README.md) contains8complete cohorts,16primary samples,4edit warmups,20observed reset presents,68context records and364intervals. It checks320producer source pins,18current tools,80original raw files and3fixture/reservation display groups. The stage graph requires parser children under layout refresh and valid acquire/retry/submit/present order. CPU checks reconcile UI/process subsets, endpoints/lifetimes and80ms controls. Fresh run markers/capture/producer manifests, known-source display references, caret/viewport/reset membership, guards and torn tails are checked. Archive failures invalidate root and all prior per-run success outputs before validation.

The single final review found eight Important issues (including the regraded constructor envelope). One RED→GREEN/full-suite fix pass covers them. Local tests pass331default/355all-features (2ignored each),89native (1ignored), vendor63/72/1, fmt/check/Clippy, public examples/docs and compatibility suites. Runtime/constructor24, native protocol35, artifact provenance6, original parse archive29 and both native archive integrity suites cover the tools. Exact final-head hosted CI is recorded in the PR. [Slice14](phase-08-render-preparation.md) removes the unused December1 native .gitattributes rule; the actual December2 and protocol2 directories retain explicit byte-preserving rules.

[Slice14](phase-08-render-preparation.md) measures these text/buffer and widget/draw internals and validates a matched frame-local byte-line index; next measure source-anchor mapping and layout/reservation internals. Revision-safe background/incremental work, block/projection reuse, viewport/layout caches, giant-line shaping, native/platform validation and PR-stack integration remain Phase8 work. Phase9hardening remains in the [roadmap](roadmap.md). Earlier storage savings remain intact.
