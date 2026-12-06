# Phase8 parser relocation and owned text costs

Continue inline above Draft PR40/head22e510437a25e7c0fec5308c90ebba0b398d9f14.
Fix the two explicitly requested deferred checks, then measure parser growth
and metadata ownership before selecting changes. Own target/phase-08-parser-copy-text-costs;
preserve all3028 earlier raw references/23manifests and untracked root lock
A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87.
Standing workflow: existing checkout, no repeated approval/integration menus,
one final strongest-model fresh read-only review, one Important/Critical TDD
fix pass, defer new Minors, Draft above40/no merge, exact-head six CI jobs and
all24 new steps externally attested before safe owned cleanup.

Keep Rust1.90/PowerShell7.3/.NET7+, packages, normal public APIs, const metadata,
48-byte x64 SyntaxNode, default SIMD/release settings and system settings.
No new unsafe, event buffering, per-node handshakes, shared metadata/interner
or source-density reservation guesses. Public enum String values stay owned.
Private link text may use owned inline UTF8 plus boxed long text if layout,
Debug/Eq/Clone and independent parser references remain exact.

Alternatives: change growth capacities (fewer copies but can undo PR40 memory
savings), broadly share/intern metadata (ownership/const/API costs), or measure
growth and inline short private link fields. Prefer the last; retain growth
capacities unless measured evidence supports a bounded improvement. More than
one optimization is optional; rejecting an unsupported one is a documented result.

Add opt-in growth census only at capacity changes: request count, live nodes,
address changes, relocated live-byte upper bound, and reserve wall duration.
These are not physical copy counts or isolated CPU time. Compare separate
counter-free batched constructor/full-parse processes and allocator/detail
processes. Include PR39 geometric versus PR40 midpoint constructor controls.
Preserve every sample/warmup/outcome and separately disclose all regressions.
No CPU speedup claim from profiled wall times or allocation-only wins.

Protocol5 preserves Protocol4 wire fields/graph but names the new text policy.
Both policies retain PR40 group/scan/tree capacities and child allocation policies;
the candidate may drain shallow child buffers in place instead of consuming a
whole buffer. Keep the exact consuming baseline. Its allocation
baseline must match all12 PR40 optimized edit occurrences (samples/warmups).
If private representation needs a shared zero-allocation adapter, state it;
do not label that adapted path an exact PR40 CPU baseline. Freeze the original
representation producer separately for before/after ordinary parse controls.
CPU speedup requires the actual unadapted producer comparison as well as
both matched savings>31.25ms and median reduction>=10%; otherwise claim none.

Reuse separate full12CPU+12allocation schedules, controls3samples1warmup,
reversed1MB total/stages1sample0warmup and90s/1.5GB/5s guards. Both allocation
total pairs must reduce requests AND requested bytes; retained budgets must
not increase; each/median ordinary total CPU increase<=31.25ms. Six-fixture
normal/detail diagnostics, repeated counter-free constructor controls, and
four native6 edit/selection total/stages smokes expose remaining costs.
Freeze committed instrumentation before baseline and committed candidate
before matched captures. Runtime/reference fixes require complete affected
repeats with originals retained, not replacement or pooling.

Older1/2/3/4/native6 meanings, captured source/environment/recipes and raw
bytes remain immutable. New raw archives get -text before staging. Independent
diagnostic inventory pins all attempts and sources, original extractor outputs,
capture ordering, source/build/feature/lock identity and publication authority.
Canonical historical matched data must bind its producer and ordered run IDs;
general fresh comparisons remain separate. Current tools/derived data may
regenerate; full Rust and affected PowerShell suites must pass.
