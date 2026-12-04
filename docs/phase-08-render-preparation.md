# Phase8 — rendering preparation profiling and byte-line indexing (Slice14)

Matched Windows1MB first edits identify repeated display-prefix cursor scans as the dominant preparation cost. A frame-local LF byte index is shared by table/card specifications, widget geometry and image/math drawing. Median total-role UI CPU falls from **13835.938ms to4546.875ms (67.14%)** across two matched first-edit pairs; the unchanged completeness/10%/counter-margin gate passes.

The obsolete December1 native evidence `.gitattributes` rule is removed. The real December2 protocol1/2 archives retain their byte-preserving rules, and both new protocol3 archives have explicit rules.

## Measurement and equivalent behavior

Producer `f30f47e68621383fca302a1b72f803b8f685fd52` and frozen executable SHA256 `7114F9B7A6FA8CD252BFB3DA2DE2D6F9DF098D211D254D9603C720155AF88EFC` serve both legacy and indexed policies. Host: Intel i5-3570, GTX1060 3GB, Windows10.0.26200, Dx12/Fifo,960×680 physical viewport/scale1/top scroll. Formal capture runs sequentially without concurrent builds/tests.

Protocol3 adds13direct CPU scopes: display index, table/card specifications and buffers, text areas, selection/widget geometry, image/math draws, image/rectangle batches and caret geometry. Three aggregate helpers record calls, work units and wall time without per-widget observer handshakes. Total mode disables helper timers and internal CPU scopes. Total and stage roles remain separate.

The immutable line index is built once per widget-bearing render and never survives an edit, composition, Undo, reservation, resize or scroll transition. It preserves LF/CRLF, Korean/emoji, interior-byte offsets, empty/trailing lines and end clamping. Non-render input/accessibility lookup retains its original conversion. There is no persistent geometry cache or new dependency.

Profiling builds capture the actual source range, cursor and optional shaped geometry once per widget in the `widget_rectangles` geometry loop into a frame-local witness. Table/card specifications and image/math drawing share the same immutable lookup, but their individual visits do not produce separate witness entries. After root CPU end acknowledgement, the host hashes the witness and compares a sorted-offset streaming LF reference using the current shaped buffer and unchanged projection mapping. No selected cursor conversion is re-executed merely to verify it. Normal builds contain no witness allocation. Independent mapping proof shares projection and shaped geometry, so it does not independently certify those unchanged subsystems.

All fresh known-source display, caret/selection, viewport/scroll/reservation and final reset-present proofs remain required. Internal insertion through queue.present return does not certify OS keyboard/IME input, physical presentation, GPU execution or cross-machine performance. CPU brackets include boundary work and accounting granularity;100ns units do not imply100ns accuracy.

## Complete matched first-edit experiment

The fixed schedule uses four10KB/100KB total-role controls (3samples/1edit warmup), then eight1MB fresh processes (two counterbalanced blocks × total/stages × legacy/indexed,1sample/0edit warmups). All guards remain90s/1.5GB with5s shutdown grace. All12complete naturally with20primary samples,4edit warmups and24successful reset presents; no replacement process is censored.

| Total-role block | Legacy wall ms | Indexed wall ms | Legacy UI CPU ms | Indexed UI CPU ms | UI CPU saved ms |
|---|---:|---:|---:|---:|---:|
|0|14189.426|6784.148|13859.375|4484.375|9375.000|
|1 (indexed first)|14200.880|6079.519|13812.500|4609.375|9203.125|

The unchanged acceptance gate requires all12processes to complete, both matched total-role UI CPU savings to exceed31.25ms, and at least10% median total-role UI CPU reduction. Both pairs pass and the total-role median reduction is67.1372%. These are first edits in this host/scenario, not warmed multi-edit or general editor latency guarantees. Small controls expose counter quantization and wall variability; zero CPU in short buffer scopes is not proof of zero work or allocations.

Small-control sample medians from the [canonical comparison](performance/2026-12-02-render-preparation/comparison.csv), with edit warmups excluded:

| Fixture | Policy | Wall ms | Reported UI CPU ms |
|---|---|---:|---:|
|10KB|legacy|9.5094|0|
|10KB|indexed|9.4651|15.625|
|100KB|legacy|203.1091|187.500|
|100KB|indexed|145.6930|78.125|

These controls expose short-scope CPU accounting granularity and wall variability. In particular, the10KB zero/15.625ms CPU readings are not precise relative costs or evidence of a regression. The31.25ms allowance and complete paired1MB gate remain the acceptance criteria; no independent small-document speedup is established.

## Located cost and remaining preparation work

In the first stage pair, both strategies perform51,720cursor conversions. Legacy scans15,159,748,330prefix bytes; indexed performs930,960line-start comparisons. Aggregate cursor helper wall changes from10080.643ms to11.370ms. The index build itself takes0.705ms wall in that indexed sample. These helper wall observations are separate from enclosing UI CPU scopes.

Selected direct scopes from stage pair0, reported UI CPU:

| Preparation scope | Legacy ms | Indexed ms |
|---|---:|---:|
|table_specs|859.375|109.375|
|card_specs|4562.500|546.875|
|widget_geometry|4468.750|531.250|
|math_draws|953.125|109.375|

Remaining source-anchor mapping is about1.24s helper wall in that indexed sample. Layout refresh is2250ms UI CPU and widget reservations812.5ms UI CPU, with parse109.375ms. These categories can be nested/inclusive and must not be added as an exclusive breakdown. Root immediate scopes plus measured boundary gaps reconcile the root UI CPU exactly; short child CPU differences remain subject to31.25ms allowance. Next measure source-anchor mapping and layout/reservation internals before choosing another representation or cache.

## Preserved failed experiment and validation

The [initial full experiment](performance/2026-12-02-render-preparation-initial/README.md) retains11complete processes and one90s-censored legacy stage process. Its original completeness/optimization gate remains false. The process has no reset proof, so its partial sample is not promoted. Its verifier re-executed the slow legacy conversion after each present. The new producer captures actual outputs and reruns the entire unchanged12-process schedule; it does not extend guards, selectively replace failed runs or pool producers. Exact timeout cause is not established by lifetime counters alone.

The [replacement archive](performance/2026-12-02-render-preparation/README.md) pins326producer sources,26current tools and132raw files. It contains20primary samples,4edit warmups,24reset presents,60mapping proofs,84context records and356intervals. The audit regenerates comparison/pairs/process observations/scope gaps/helper details and completion marker after strict source/recipe/lock/binary/run/protocol/order/CPU/context/reference/guard checks. It invalidates all root and per-run derived successes on any failure. Both archives are re-audited in CI.

Local validation passes336default/365all-feature/99native tests (2/2/1ignored), fmt/check/default+all-feature Clippy, vendor scalar63/SIMD72/allocation1, public examples/docs and19PowerShell compatibility suites. Four actual10KBsmokes cover total/stages×legacy/indexed, each3edits/3resets/7captured-output proofs. Protocol35, schedule/gate11 and real-archive28adversarial cases cover semantic corruption, peer geometry mismatch, source/tool identity, role/strategy, graph/order, replay, stale output rollback and censored/no-promotion. Historical native protocol1/2 and parser archives remain reproducible. Exact final-head hosted CI is recorded in the PR.

Remaining Phase8 work includes measured source-anchor/layout/reservation costs; revision-safe background/incremental processing; block/projection reuse; viewport/layout caches; giant-line shaping; Windows/macOS native and Korean IME acceptance; and integration of the proposed PR stack. Phase9library hardening remains in the [roadmap](roadmap.md).
