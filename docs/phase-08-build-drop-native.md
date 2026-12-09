# Phase 8 — native builder and AST-drop stacks

The bounded iterative snapshot-drop candidate is rejected by the prospectively
fixed ordinary parse CPU gate. Median paired process CPU increases0.787402% at1MB
and2.887789% at10MB; each size has only1/3 favorable cycles. Constructor CPU changes
-0.925926%/0.000000%, with2/3 and1/3 favorable cycles. A zero median change does
not meet the independent two-favorable-cycle constructor gate at10MB.

The candidate and its regression tests remain reproducible at
`6eeac4017fd4fd0fb45f14e338633b1c309c905a`; baseline native instrumentation is
`428c10583ef3fe01140a3bf063d929d47cde4ff8`. The final runtime decision is recorded
with the complete raw comparison below. This work does not establish complete
parse or whole-editor speedup.

All110 captures (four diagnosis plus106 comparison) are valid, with no failed,
retried, rejected or excluded occurrence. All nine semantic/allocation/independent
retained-backing budgets pass. The925 immutable raw files produce354 paired
metrics; all132 positive deltas remain published. Runtime crates/vendor bytes
are restored exactly to the native-instrumentation baseline, including removal
of candidate-only tests from the final runtime tree.

## Deferred checks closed

The prior consumer experiment's constructor prose now says32 iterations, matching
its frozen schedule (parse/stages/controls16). Normalized options/event/end/digest
proofs compare across diagnosis, ordinary CPU and consumer stages. The consumer
90/180-second deadline is derived from the captured controller's Git collector
source, requiring one agreeing declared/enforced constant. Swapped and unknown
generations reject. Existing raw1152 files,158 valid workloads,960 direct windows
and their original rejection verdict are unchanged.

## Native diagnosis and hypothesis

Four valid baseline profiles precede candidate selection. All use production
event-to-tree construction or unique last-owner AST destruction. Preparation,
fingerprints and batch-container cleanup are outside the inline-never tags.

| Fixture | Route | Batch | Tagged residence seconds | Heap-name heuristic seconds | Peak GB |
|---|---|---:|---:|---:|---:|
|mixed-1mb|build|16|0.559984|0.258721|0.662684|
|mixed-1mb|drop|64|0.686844|0.414231|0.920093|
|mixed-10mb|build|1|0.333171|0.139490|0.573403|
|mixed-10mb|drop|4|0.415410|0.221742|0.970494|

All have zero unresolved application residence and pass the frozen coverage and
1.5GB guards. Matched project PDBs attribute35.1264%/45.1457% of tagged drop leaf
residence to SyntaxNode recursive drop glue. The10MB build tag's largest project
leaf is the production buffered builder (0.102165seconds); Children::finish_policy,
checked_range, node_from_event and Children::push also appear. These are sampled
leaves, not exclusive per-component CPU measurements.

The single candidate reuses the root-child Vec's existing capacity as a bounded
work list. It moves descendants into spare slots and falls back to ordinary
recursive subtree destruction when they do not fit. It adds no allocation or
persistent representation change. The hypothesis was lower recursive drop-glue
overhead in wide trees; node moves can cost more than the recursion they remove.
Deep-chain, spare-capacity/fallback and allocation-free/full-release tests passed
before source freeze. The ordinary CPU evidence rejects shipping this algorithm.

QPC stack residence includes scheduling effects. Heap/growth/copy symbol-name
categories overlap and are heuristic. Windows exported names such as
RtlUpcaseUnicodeString do not establish Unicode-case conversion inside the
allocator. Native batch CPU/wall/weights are diagnostic and are never subtracted
from another producer's full parse CPU or treated as physical copy bytes.

## Prospective native comparison (diagnostic only)

| Fixture | Route | Batch CPU change | Work wall change | Tagged residence change |
|---|---|---:|---:|---:|
|mixed-1mb|build|17.39%|-4.07%|-3.92%|
|mixed-1mb|drop|24.24%|15.85%|16.05%|
|mixed-10mb|build|-17.65%|-13.39%|-13.45%|
|mixed-10mb|drop|53.33%|15.55%|15.16%|

Each cell compares one baseline/candidate capture with matching batch size.
Process CPU includes protocol overhead and Windows counter quantization; sampled
residence includes scheduling. Build code is unchanged by the drop candidate,
so its variation also limits causal conclusions from a single native pair.
The drop pair increases support the ordinary parse rejection, without implying
that native percentages predict complete-parse or editor latency changes.

## Small control observations

| Fixture | CPU change | Work wall change |
|---|---:|---:|
|mixed-10kb|n/a (zero baseline CPU)|7.82%|
|mixed-100kb|0.00%|6.28%|
|single-line|-33.33%|-6.42%|
|metadata-dense|2.45%|2.95%|
|metadata-scalars|0.00%|-6.77%|
|deep-single|-7.56%|-4.31%|
|deep-wide|-1.71%|-0.87%|

Each control has one capture per variant,16 parses and one warmup. These are
individual observations; they do not establish medians or general speedups.

## Evidence and reproduction

The [method](phase-08-build-drop-native-method.md) specifies source/build/tool/PDB,
protocol, lifetime, raw-file and replay checks. The [prospective experiment](phase-08-build-drop-native-experiment.md)
freezes48 ordinary CPU,14 control,36 resource and8 native comparison captures,
separate from the four diagnosis profiles. It permits one candidate and no retuning.
The [raw archive](performance/2026-12-09-build-drop-native/README.md) contains
immutable inputs, every paired delta/increase and a recomputed verdict. FNV
consistency proofs supplement exact Rust semantic/range/ownership tests.

## Remaining Phase 8 work

Native drop attribution did not yield an accepted complete-parse improvement.
The next profiling target is builder node/child assembly and metadata creation,
including their heap-release cost and the observed cost of replacing recursion
with node moves. A new candidate needs a new prospective comparison; this slice
does not select another after observing a failed gate. Integrated editor edit
latency, CPU/wait separation, large-document memory, giant-line, native/IME and
accessibility acceptance, stack integration and the Phase9 library gate remain.

The [final review record](phase-08-build-drop-native-review.md) grades two Important
recovery defects (fixed by19 observed RED→GREEN regression cases) and two deferred
Minor maintenance findings. The fixes preserve all measurements and the verdict.
