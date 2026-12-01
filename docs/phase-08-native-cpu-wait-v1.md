# Protocol 1 exploratory captures (superseded)

These original captures include projection-current evaluation before the root end snapshot. They did not record an observed reset-present barrier, actual caret or viewport/scroll context, or a fresh known-source display reference. Timings below are exploratory and must not be pooled with corrected protocol 2 captures. Test counts below describe the original protocol1 implementation; current review validation is in the protocol2 report. Original raw data and capture-time identities are preserved; the restricted legacy extractor only reproduces the exact byte-pinned archive.

# Phase8 — native editor CPU and non-executing time (Slice13)

This continues draft PR31. The two requested deferred items are resolved: the TarReader audit declares PowerShell 7.3/.NET 7+ and checks runtime capability before use; the original constructor log is pinned and all 40 round/position/case/count/duration observations are validated against its historical benchmark source. Four medians after excluding rounds 0/1 reproduce. The estimate remains a microkernel result, not exclusive native CPU attribution.

## Actual native path

Measurements on 2026-12-02 Asia/Seoul use the real winit editor, EditorSession insertion, LivePreviewState, cosmic-text, glyphon and wgpu. The observer verifies its named-pipe client's owned PID and window-owning UI thread, including creation identities. No machine-wide trace, power or affinity change, dependency or Rust unsafe code is introduced. The native-host-profiling feature and scenario are absent from feature-off builds.

The single frozen executable has SHA256 DE52EE5987C774D761AEC0F39CD0C1E5A06F52671F90B09CC943664072ED8699, built from fd723d845ed5408d97cee0b982b89f05a45c2621. It runs total-only and stage modes using the same byte-identical fixtures. The host is Intel i5-3570; the recorded adapter is NVIDIA GeForce GTX 1060 3GB, Dx12, Fifo. The code requests a 960×680 logical-pixel window. These observations are specific to this host and scenario.

An internal scheduled event inserts x at source offset0, then waits through actual RedrawRequested/render/present return. Source and rendered display hashes are verified after timing, but projection-current evaluation was still inside the end boundary; Undo/redraw/settling happen outside the edit interval. This is native application work, not OS keyboard/IME acceptance or physical photon presentation latency. Surface retries cannot complete a sample until present is actually called.

Host wall clocks start after begin acknowledgement and freeze before end output. The external observer reads UI-thread user/kernel and process CPU counters before/after those boundaries. CPU brackets include a little boundary work; process CPU includes other application threads. [GetThreadTimes](https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-getthreadtimes) and [GetProcessTimes](https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-getprocesstimes) report accumulated execution in100ns units. Units do not establish endpoint accuracy. Busy/sleep/empty controls expose quantization: a representative80ms busy interval reports93.75ms UI CPU, while an80ms sleep interval reports0. Short scopes must not be treated as precise exclusive CPU costs.

## Bounded outcomes and accepted first edits

The original 12-process schedule uses 3 samples/1 edit warmup. Both 10KB and 100KB roles complete. All eight 1MB processes reach the 90s guard before finishing the complete sequence; their raw data remains unaccepted. Their whole-thread lifetime CPU observations range 77.1–87.1s during roughly 90.1s guarded runs. They are not pooled into complete-run timing statistics.

The sequence also redraws Undo restorations outside the measured edit interval. To obtain complete native runs within the same guard, four additional balanced 1MB processes measure one first edit after startup with 0 edit warmups. All four finish and exit naturally. This is a different context from the censored 3/1 series, not warmed multi-edit latency acceptance.

| Cohort | Role | Edit wall ms | UI CPU ms | Process CPU ms | Counter-relative non-CPU lower ms |
|---|---|---:|---:|---:|---:|
|confirm-0-total|total|13801.4344|13500|13531.25|270.1844|
|confirm-0-stages|stages|16973.4809|13718.75|13750|3223.4809|
|confirm-1-stages|stages|23347.2102|14562.5|14593.75|8753.4602|
|confirm-1-total|total|16316.0662|13781.25|13828.125|2503.5662|

There is substantial native UI computation: total-only edits consume about13.5–13.8s reported UI CPU. Their wall times vary more,13.8–16.3s. Stage mode adds observer handshakes and its larger wall gaps cannot be attributed solely to the ordinary editor or compared as a speed gain.

The lower residual is computed per interval as max(0,host_wall−UI_CPU−31.25ms), then summarized. The margin is two observed15.625ms accounting ticks, not an exact scheduler error bound. This is conservative relative to the reported counters. It cannot distinguish ready-but-descheduled time, blocking, faults or specific GPU waits, identify another process, or explain Slice11's historical1MB incident.

## Where the remaining UI work lies

The two stage confirmations account for13718.75/14562.5ms UI CPU at the edit root. Immediate child scopes account for3046.875/3062.5ms. The remaining reported CPU between probes is10671.875/11500ms. Nested parent/child intervals are inclusive and must not be summed together.

The [scope-gap table](performance/2026-12-02-native-cpu-wait/scope-gaps.csv) partitions root reported UI CPU into disjoint immediate child scopes plus gaps. For the accepted1MB sample, the two largest gaps are:

| Observer boundaries | confirm-0-stages UI CPU ms | confirm-1-stages UI CPU ms |
|---|---:|---:|
|accessibility.end → text_prepare.begin|5296.875|5828.125|
|text_prepare.end → surface_acquire.begin|5375|5671.875|

The first source region constructs table/card text specifications, buffers and text areas before glyphon's prepare call. The second builds selection/widget geometry, image/math draw requests and renderer batches before surface acquisition. These are measured boundary regions, not a proof assigning every instruction to an individual helper. Counter bookends and protocol work also lie between probes.

Per accepted frame, summed parse scopes report109.375ms UI CPU in each stage confirmation, while layout-refresh scopes report2343.75/2234.375ms and widget-reservation scopes687.5/828.125ms. Those are nested/inclusive categories, not an additive exclusive breakdown. The next useful profiling target is inside the two rendering-preparation regions; this evidence does not justify another guessed parser representation change.

## Evidence, validation and remaining work

The [portable archive](performance/2026-12-02-native-cpu-wait/README.md) preserves 16 cohorts: 8 complete and 8 censored, 16 accepted primary samples, 4 edit warmups and 364 accepted intervals. It verifies 315 producer source files, 13 current analysis tools, 128 original raw files, three fixture/display identity groups and all completed native intervals/frames. Censored traces are byte-pinned and guard/identity checked; they are not certified as completed sample tables. Root CPU/direct-scope/gap partitions and process lifetime observations are checked independently.

Local default/all-feature workspace tests pass331/353 with2ignored diagnostics each. Runtime/constructor cases21, native protocol/C# cases20, original archive cases29, and native archive positive/adversarial cases11 cover the tools. Native total and stage smoke tests exercise the real Windows window, counters, render and natural exit. Exact final-head hosted CI and final review outcomes are recorded in the PR.

No production CPU optimization is retained. Slice11's storage savings remain intact and its historical adverse timing remains unresolved. Next measure the internals of text/buffer preparation and widget/draw geometry, then consider a measured fix with matched native before/after data. Revision-safe background work, block/projection reuse, viewport/layout caches, giant-line shaping and native/platform acceptance remain Phase8 work; Phase9hardening remains in the [roadmap](roadmap.md).
