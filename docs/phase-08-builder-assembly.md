# Phase 8 — builder node, child and metadata assembly

The single-child finalization candidate misses the prospectively frozen ordinary
CPU gate: median paired parse CPU changes-0.781250% at1MB and+2.199662% at10MB,
with2/3 and0/3 favorable cycles. Constructor changes0%/+0.408998%, with0/3 and1/3
favorable cycles. Complete-parse/editor CPU improvement remains unestablished.
All133 scheduled captures completed without failure, rejection, retry or
exclusion:13 diagnosis and120 comparison. All nine independent resource budgets
pass. The candidate runtime and candidate-only test are restored exactly to
D1b2abc6524a27ee55b4f17edcd59e265bfe2484a; permanent opt-in diagnostics remain.
No second candidate or threshold tuning is part of this slice.

## Deferred follow-up completed

The native comparison/model no longer invents a source_digest property missing
from real results. Exact fixture/source/options verification remains mandatory
in the wire parser; a regression checks the model against an actual raw result.
The ordinary collector's unreachable never-stage branch is removed, leaving the
supported parse/constructor/growth single-window protocol. The prior925 raw files,
110 valid/12 native profiles, numeric tables and rejection verdict are unchanged.

## Baseline diagnosis before candidate selection

D1b2abc6524a27ee55b4f17edcd59e265bfe2484a supplies4 native control/labelled profiles
and9 allocator-scope fixtures, all valid. Labels and counters are separate builds.
Unresolved application weight is0; guards remain3seconds/100 samples/0.2 tagged/
5% unresolved,90seconds/1.5GB/5seconds cleanup.

| Mixed input | Labelled tagged seconds | Child finish | Child push | Metadata backing | Tag node | Leaf node | Other |
|---|---:|---:|---:|---:|---:|---:|---:|
|1MB, batch16|0.509353|0.178540|0.082357|0.025187|0.027713|0.018144|0.177413|
|10MB, batch1|0.298715|0.106035|0.046673|0.037599|0.008127|0.010254|0.090028|

These disjoint nearest-project-ancestor buckets describe sampled QPC residence,
not exclusive CPU. Child finish is about35% in both labelled mixed profiles.
Control→labelled process CPU changes-4.17%/+16.67%, with wall-5.42%/-2.09%. Single
pairs include code-layout/call-boundary/cache/quantization variation; do not
subtract them to infer exact label overhead. System heap/copy names remain
overlapping heuristics, not proof of physical copy bytes or Unicode conversion.

| Fixture | Builder requests | Child-finish requests | Tag payload | Leaf payload | Shallow push | Frames |
|---|---:|---:|---:|---:|---:|---:|
|mixed-1mb|107,766|77,580|17,240|4,310|8,634|2|
|mixed-10mb|1,077,594|775,854|172,412|43,103|86,223|2|
|metadata-dense|500,023|3|2|500,000|16|2|
|deep-single|358,992|358,974|0|0|14|4|

Requests combine allocations and reallocations. Child finish is about72% of mixed
builder requests. Metadata-dense instead concentrates requests in leaf payloads;
that remains a separate bottleneck. Prepared-input releases are included in build
deallocation fields, so these scope statistics are not a retained-tree census.
The deep controls use12 quote levels; the cohort never enters depth16+ child storage, and its deep-push scope is0. Existing
deeper semantic tests cover the storage fallback, without a depth16+ CPU claim.

## Single candidate

The hypothesis replaces the nonspilled one-child finalization loop with a safe
one-element Vec construction. It transfers the owned node without cloning and
clears reusable buffer state. Spilled, empty,2–4-child and legacy paths are kept.
The ownership/state test observed RED before the helper existed, then GREEN;
default/all-feature semantics/scopes and Clippy pass. The allocation remains;
compiler optimization may already remove much of the original loop overhead.
Candidate source/tests remain at4181c1f6562f69330331ca3c4cbab18585a885a3 for reproduction.

| Ordinary route |1MB median paired CPU change | Favorable cycles |10MB median paired CPU change | Favorable cycles |
|---|---:|---:|---:|---:|
|Complete parse|−0.781250%|2/3|+2.199662%|0/3|
|Parser constructor|0%|0/3|+0.408998%|1/3|

Acceptance requires at least3% parse reduction at BOTH sizes and2/3 favorable
cycles, plus constructor median nonregression and2/3 wins and all nine resource
budgets. Both parse gates and both constructor gates fail. The separate36 resource
captures pass semantic/source, allocation request, retained-backing and storage
budgets. All576 paired builder-scope fields are unchanged, including operation
counts and allocator bytes. The candidate reduces neither the one-child Vec
request nor metadata payload requests.

| Labelled native comparison, diagnostic only |1MB baseline→candidate |10MB baseline→candidate |
|---|---:|---:|
|Process CPU|406.250→375.000ms|218.750→187.500ms|
|Tagged sampled residence|0.554493→0.491835s|0.297410→0.300090s|
|Child-finish residence|0.144499→0.146864s|0.091709→0.097259s|

Native single pairs cannot override the repeated feature-free CPU verdict. All
eight native profiles have zero unresolved application residence. The replay
reconstructs954 paired metrics, including42 control→labelled calibration fields,
and retains all133 positive deltas. The archive holds1,068 immutable raw files,
133 observations,216 scope rows,8 native bucket rows and the rejection verdict.

The [method](phase-08-builder-assembly-method.md) defines scope, protocol, feature,
source/tool/PDB, lifetime and replay checks. The [experiment](phase-08-builder-assembly-experiment.md)
freezes13 diagnosis plus120 comparison captures. Raw evidence and all increases
are in [the archive](performance/2026-12-09-builder-assembly/README.md).

## Remaining Phase 8 work

The measured child-finalization path still allocates one owned child Vec per
finished container. Metadata-dense leaf payload requests also remain. Future
candidates should first distinguish single-child Vec backing from owned text and
metadata payload requests using the retained scopes, then freeze a representation
or ownership experiment and its ordinary CPU/resource comparison. They need new
prospective evidence; this slice does not claim an accepted
whole-parser or editor improvement. Depth16+ performance, integrated edit latency,
CPU/wait separation, large-document memory, giant-line/native/IME/accessibility
acceptance, stack integration and the Phase9 library gate remain.
