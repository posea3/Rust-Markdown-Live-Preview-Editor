# Prospective builder assembly comparison

Baseline D1b2abc6524a27ee55b4f17edcd59e265bfe2484a produced13 valid diagnosis
captures BEFORE candidate selection:4 native control/labelled profiles and9
allocator-scope fixtures, no failed/rejected/retried/excluded pilot. All native
profiles meet the unchanged coverage/identity/1.5GB guards; unresolved app weight0.

Labelled mixed1MB/10MB build tags contain0.509353/0.298715 seconds. Child-finalize
ancestry accounts for0.178540/0.106035 seconds (about35% at each size), child push
0.082357/0.046673, metadata backing0.025187/0.037599, tag construction0.027713/
0.008127 and leaf construction0.018144/0.010254. The rest remains other. These
nearest-project-ancestor buckets partition sampled residence, not exclusive CPU.
Control→labelled process CPU changes-4.17%/+16.67%, while wall changes-5.42%/
-2.09%; single pairs disclose layout/call-boundary/cache/quantization variation
and cannot isolate instrumentation overhead by subtraction.

Child finish makes77,580/775,854 requests out of107,766/1,077,594 total builder
requests (about72%). The single-child quote/paragraph control deep-single makes
358,974 child-finish allocations,17,230,752 stats_alloc bytes. Metadata-dense
instead makes500,000 of500,023 requests in leaf payload creation; these remain
an independent bottleneck, not a speed claim from mixed native stacks. The nine
canonical quote controls use12 quote levels; deep-push counts are0 in this cohort. Existing deeper
semantic inputs exercise the fallback storage path; no depth16+ performance claim
is made from these fixtures.

ONE candidate: specialize the nonspilled one-child finalization with a safe
one-element Vec construction, moving the owned SyntaxNode directly out of its
Option slot and resetting reusable buffer state. Leave spilled, empty,2–4-child
and legacy paths unchanged. The hypothesis is less loop/capacity-check/move
overhead in a frequently allocated path. It does not remove the allocation;
LLVM may already optimize the loop and ordinary CPU may fail to improve.

Freeze BEFORE candidate runtime code:48 feature-free ordinary CPU captures,
14 controls,36 existing resources,18 builder-request captures and4 labelled native
profiles =120 comparison captures, separate from13 diagnosis =133 if no failure.
Order CPU,controls,resources,builder requests,native. CPU uses3 ABBA cycles,
parse16/constructor32,warmup1; controls parse16. Request profiles build once;
native build batches16/1 at1MB/10MB. Keep all failed/rejected/recovered/excluded
attempts with exact provenance; no retuning, pooling or second candidate.

Accept only >=3% median paired ordinary parse CPU reduction at BOTH sizes and
>=2/3 favorable cycles each; constructor median nonregression and>=2/3 wins;
all nine semantic/source and independent allocation/retained/storage budgets
nonincreasing. Scope/native changes are diagnostic only. Publish all paired
user/kernel/total CPU, work/collector wall and peak metrics, native weights and
six buckets, and eight scope fields (operations, combined requests, allocation,
deallocation,reallocation and three byte fields). Include control→labelled
diagnosis deltas as label_calibration, apart from candidate deltas. Keep every
increase. Restore a rejected candidate runtime/tests exactly to D while retaining
its Git source for reproduction.
