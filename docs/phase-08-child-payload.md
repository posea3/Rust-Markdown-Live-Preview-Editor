# Phase 8 — child Vec storage and leaf payloads

The safe 2–4-child materialization candidate misses the frozen ordinary CPU
gate. Median paired complete-parse CPU changes +2.877698% at 1MB and −0.159744%
at 10MB, with 0/3 and 2/3 favorable cycles. Constructor CPU changes −2.307692%
and +0.997009%, with 2/3 and 0/3 favorable cycles. Both parse gates and the
10MB constructor gate fail. These measurements do not establish a complete
parser or editor CPU improvement.

## Deferred follow-up

The previous builder archive's native-hot.csv now includes the actual scheduled
kind and sequence, alongside group. A regression matches profiles independently
of row order. Only that derived table changes: its numeric weights/order, all
1,068 original raw hashes, 954 paired metrics, 133 positive deltas and rejection
verdict remain unchanged.

## Diagnosis before candidate selection

Diagnostic baseline D is 2301ffd3f4757cd20af374a45c7c0eae4e57b589. Its 15 valid
diagnoses comprise six native control/labelled profiles and nine allocator
profiles. They were collected on December 10, before candidate selection. The
122-run comparison uses a separate December 12 environment record after the
execution service recovered; diagnosis is never pooled into CPU acceptance.

One original native attempt failed with `No tagged workload stack`. Both target
and sampler exited cleanly. The executable's original CodeView basename was
child_payload_native.pdb, while deployment had renamed its PDB. Metadata-only
fix 6536e3fe preserves the original PDB basename beside the executable alias,
verifying the same bytes and GUID+age. A fresh diagnosis cohort restarts at
sequence 1. The original failed catalog, exact error, profile and lifetimes stay
in the archive; its raw files and runtime D are unchanged.

| Labelled baseline | Tagged residence (s) | Vec allocation | Vec transfer | Leaf metadata |
|---|---:|---:|---:|---:|
|mixed-1mb, batch 16|0.614862|0.196002|0.045222|0.007990|
|mixed-10mb, batch 1|0.443471|0.120702|0.020164|0.009062|
|metadata-dense, batch 8|0.685818|0|0|0.303480|

These buckets partition sampled QPC residence by the nearest project ancestor
below the build tag. They are not exclusive CPU. Control→labelled process CPU
changes +47.37%/+8.33%/+7.41% and wall changes +8.50%/+28.05%/+6.40% respectively.
The single pairs include instrumentation, code-layout, cache and quantization
effects; subtracting them cannot establish exact label overhead. System heap
and copy classifications remain overlapping symbol-name heuristics.

| Allocator diagnosis | Total builder requests | Single finish requests | 2–4 finish requests | Leaf String requests | Leaf metadata requests |
|---|---:|---:|---:|---:|---:|
|mixed-1mb|107,766|51,720|25,860|0|4,310|
|mixed-10mb|1,077,594|517,236|258,618|0|43,103|
|metadata-dense|500,023|2|1|250,000|250,000|
|deep-single|358,992|358,974|0|0|0|

Requests combine allocations and reallocations. The mixed single and multiple
finish groups each materialize 2,482,560 bytes at 1MB and 24,827,328 bytes at
10MB. Metadata-dense String ownership allocates 250,000 bytes; metadata backing
allocates 22,000,000 bytes. Its sampled leaf-string label is absent despite
250,000 exact requests: compiler elision/tail dispatch can leave this work in
leaf_other. This is not zero String CPU, and separate String CPU remains
unresolved by this cohort.

The 16 allocator scopes reconcile every count/byte field without nested
double-counting. An independent event-depth/shape walk binds all nine fixtures;
96-level and wide midpoint semantic cases exercise fallback behavior. The
performance fixtures themselves use 12 quote levels and report deep_push=0;
these results establish no depth-16+ CPU claim. Build releases of prepared input
are included in deallocation fields, so scope bytes are not retained AST bytes.

## One candidate and fixed comparison

Candidate E ffe356898b35b19f7e28cf250d3abcc230c36019 specializes only nonspilled
2–4-child finalization with safe fixed-size array-to-Vec construction. It moves
owned nodes once, preserves exact capacity/length and clears reusable slots.
Empty/single/spilled/deep and metadata paths remain as D. The ownership/reuse
regression observed RED before the helper existed, then GREEN with complete
Markdown targets, all-feature diagnostics and Clippy. No dependencies, unsafe
code, public slice layout or public String/clone ownership changed.

| Ordinary route | 1MB paired CPU change | Favorable cycles | 10MB paired CPU change | Favorable cycles |
|---|---:|---:|---:|---:|
|Complete parse|+2.877698%|0/3|−0.159744%|2/3|
|Parser constructor|−2.307692%|2/3|+0.997009%|0/3|

The prospective comparison freezes 48 ordinary CPU, 14 controls, 36 resource,
18 request and six native captures in that order. Only feature-free ordinary
CPU and all nine independent resource budgets decide acceptance: at least 3%
paired median parse reduction at both sizes and 2/3 favorable cycles, plus
constructor median nonregression and 2/3 wins. Native and allocator measurements
are diagnostic. The fused candidate can move sampled weight from allocation/
transfer into child_finish_other; individual bucket reductions are not speedup.

All 122 comparison captures complete without another failure, retry or exclusion.
Together with 15 valid diagnoses and the original failed attempt, the archive
retains 138 attempts/137 valid workloads, including 12 native and 27 detailed
allocator profiles. All nine independent resource budgets pass. All 1,152 paired
scope fields are unchanged: the candidate removes no request or backing bytes.
The runtime and candidate-only test are restored exactly to D; permanent opt-in
diagnostics remain. Candidate E stays in Git for reproduction. There is no second
candidate or threshold adjustment.

| Labelled native comparison, diagnostic only | 1MB baseline→candidate | 10MB baseline→candidate | Metadata-dense baseline→candidate |
|---|---:|---:|---:|
|Process CPU (ms)|390.625→281.250|218.750→250.000|281.250→343.750|
|Vec allocation residence (s)|0.174568→0.101105|0.086291→0.050357|0→0|
|Vec transfer residence (s)|0.025463→0.013476|0.019616→0.004419|0→0|
|Other child-finish residence (s)|0.005965→0.079949|0.006511→0.048856|0→0|

The changed attribution demonstrates why individual bucket reductions cannot
override the repeated ordinary CPU gate. All 12 successful native profiles have
zero unresolved application residence. Canonical replay reconstructs 1,590 paired
metrics and all 206 positive deltas from 1,148 immutable raw files. It preserves
432 scope rows, 120 hot rows with group/kind/sequence and the rejected verdict.

The [method](phase-08-child-payload-method.md),
[frozen experiment](phase-08-child-payload-experiment.md) and
[raw archive](performance/2026-12-10-child-payload/README.md) describe source,
collector, recipe, lock, PDB, lifetime, failure and replay guarantees.
The [final review](phase-08-child-payload-review.md) records all rulings and
scope limits; no Critical, Important or Minor finding was identified.

## Remaining Phase 8 work

The measured owned child Vec backing and metadata-dense String/metadata requests
remain. A later representation candidate needs a separate compatibility design
for public slices, owned Strings, clone/range/fallback semantics and independent
allocation/retained-storage budgets before another fixed experiment. Separate
leaf-string CPU attribution also remains unresolved by these labels. After a
candidate passes ordinary parse and constructor CPU gates, repeat integrated
editor CPU/wait, latency and memory acceptance on large and Unicode/deep inputs.
Stack integration and Phase 9 remain separate work; this slice completes neither.
