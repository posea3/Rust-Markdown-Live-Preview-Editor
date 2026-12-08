# Second-pass CPU measurement method

The ordinary baseline is integrated main
`51437a285c77dbcb9a8f33f7a57cbb1684417b51`. A subsequent diagnostic commit D adds
only opt-in counters and measurement controllers. Baseline access diagnostics use
D; ordinary CPU, resources and native stacks use the unchanged main runtime.
Candidate E will be chosen after baseline diagnosis, before comparison captures.
The original external fix remains in main's ancestry.

## Boundaries

`secondpass_cpu` has no features. One executable serves complete Markdown parse,
raw pulldown constructor/drop, and constructor/event-consumption/parser-drop
batches. Source, document and snapshot preparation and one warmup precede READY.
Process user/kernel CPU is read by the controller at READY and END. Syntax and
raw event/range Debug FNV proofs follow END, outside measured work. Iteration and
event counts are checked. The copied Obsidian option set is checked against the
library's mapping. All three routes have the same input/snapshot preparation.

The inline-never native events tag takes a preconstructed OffsetIter: constructor
and parser drop lie outside it; event-object drops and event counting lie inside.
Native weights are sampled QPC stack residence, not exclusive CPU. Separate
batches are not subtracted to claim exclusive second-pass or consumer CPU.
All symbol-bearing producers use the same feature-free code with debug1, an
original-basename PE/PDB GUID+age match, loaded-module bounds, at least100 samples,
at least0.2 tagged seconds and at most5% unresolved tagged weight. Each native
run samples for3 seconds; attachment/protocol waits remain visible outside tags.
Growth/copy name classifications remain heuristics, not measured bytes.

`node-access-diagnostics` counts logical shared/mutable TreeIndex operator
requests during construction and event consumption. Its Cell writes can inhibit
compiler common-subexpression elimination, and its extra Tree fields can alter
layout. These counts are neither physical memory operations nor CPU proof.
Diagnostic timing is excluded from ordinary CPU gates. Overflow rejects. Feature
off removes counter fields and calls. Existing contiguous node storage, public
types, metadata, string ownership and retained capacities remain unchanged.

## Prospective cohorts

First collect nine baseline access runs and six baseline native runs over both
1MB/10MB and all three routes. This diagnosis cohort cannot supply comparison
baseline observations. No performance candidate is selected yet.

After choosing one candidate, freeze its full source revision and gate before a
separate152-process comparison cohort:

| Group | Workloads | Order and role |
|---|---:|---|
| Complete parse/constructor CPU |48|1MB/10MB × two routes × three ABBA cycles;16/32 iterations|
| Raw events CPU |24|1MB/10MB × three ABBA cycles;16 iterations; informative|
| Small/adversarial controls |14|seven other fixtures × two variants;16 parse iterations|
| Allocation and growth |36|nine fixtures × two variants × two diagnostic kinds|
| Logical access |18|nine fixtures × two variants; diagnostic baseline D|
| Native stacks |12|1MB/10MB × three routes × two variants;64 iterations|

Total planned coverage is167 processes including diagnosis, before any failures.
Retain all failed, incomplete, recovered and excluded attempts without relabeling
or pooling them. Resumption uses a fresh output directory and the full exported
schedule; StartSequence must be1..group-count before any workload/output access.
Run IDs are always unique. Only positive PID+creation identities enter the real
process-lifetime set; failed0/0 starts remain independent records. Actual target
lifetimes must be serial across all interpreted cohorts. Builders and collectors
share an exclusive capture lease; no concurrent compiler or profiler work.

Only complete-parse CPU is an optimization success metric: >=3% median paired
reduction at **both**1MB and10MB, with at least two favorable cycles out of three
at each size. Constructor median must not regress and must have two favorable
cycles at each size. Exact syntax/source and event/range proofs must agree;
allocation requests/bytes and public/private retained backing must not increase
over all nine fixtures. Events CPU, native weights and diagnostic time do not
override these gates. Reject and restore the ordinary runtime if any gate fails;
no iteration, threshold or candidate tuning after comparison data is observed.

Each build freezes a Git runtime archive, an explicitly hashed controller overlay
for the new examples, root lockA05, exact Cargo artifact features, executable/PDB
hashes and the pinned Rust/Cargo1.90 x64 Windows release recipe. Normal and native
comparison builds use the same physical source/cache path for both variants.
Historical raw files retain their original identities; shared-reader updates
repin only current-tool/derived certificates.

## Candidate selected after diagnosis, before comparison

Diagnostic source D is `da06f955b86aaf58a8f60a693604e58fea5cf5e0`; the capture
controller is `eee75b3c52ffc20be5e2b34ab36df662c13e6d56`. Nine access and six
native diagnosis runs passed. The first short access attempt completed but
failed verification because the controller did not observe live peak memory;
retain it separately. The controller now samples memory at live READY/END,
verified with a real READY-blocked child. The full nine-run access cohort was
restarted in a fresh directory. No ordinary comparison has run yet.

| Input | Constructor shared requests | Event shared requests | Emitted ends |
|---|---:|---:|---:|
|1MB|448240|1926570|86200|
|10MB|4482712|19267041|862060|

Events native tags resolved0.7093398 seconds at1MB and0.8956048 seconds at10MB.
Both sizes show
OffsetIter::next as the largest tagged leaf group; inlining and sampling mean
this is a location to investigate, not exclusive per-function CPU attribution.

The single candidate borrows the popped node's item once in both OffsetIter and
Parser end handling. Convert the end tag and copy the offset span before moving
the sibling cursor. Keep the existing EmitEvent timer boundary and tight
paragraph behavior. This should remove three logical shared requests per emitted
OffsetIter end and one per Parser end, without changing contiguous storage or
allocations. Test this bounded source-level budget and exact events/ranges first.
Compiler coalescing may already remove corresponding machine loads.

Freeze the candidate revision after correctness tests; then execute the separate
152-process comparison above without tuning. The acceptance gate remains the
same. If it fails, restore ordinary end handling and its candidate-only budget
test while retaining the frozen candidate, diagnostics and every observation.

Outcome: frozen candidate E=738a8b7a00c3dd9ea02b276474797c42a633cb3f failed the fixed gate; ordinary end handling and the candidate-only test were restored to D. All168 captured attempts and1457 raw files remain. See phase-08-contiguous-secondpass.md for the measured results.
