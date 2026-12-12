# Prospective child storage/payload experiment

Diagnostic baseline D2301ffd3f4757cd20af374a45c7c0eae4e57b589 completed15 valid
diagnoses before candidate selection:6 native control/labelled (mixed1MB16,
mixed10MB1,metadata-dense8) and9 detailed allocator fixtures. The first native
attempt failed unresolved-symbol verification because the original CodeView PDB
basename was not deployed; it remains as a failed cohort. Metadata-only collector
fix6536e3fe preserves the correct PDB basename beside the renamed executable.
The retry starts at sequence1 in a fresh cohort; no raw record or runtime D
changed. Actual diagnosis attempt count16; valid15. All6 successful native
profiles have zero unresolved application residence and pass unchanged guards.

Labelled mixed1MB/10MB Vec allocation residence is0.196002/0.120702s out of
0.614862/0.443471 tagged seconds (31.88%/27.22%); Vec transfer0.045222/0.020164s.
Single-child finish makes51720/517236 requests;2–4-child finish25860/258618.
Each group materializes2482560/24827328 node bytes, so the multi-child group
accounts for half the inline materialized bytes despite fewer requests.

Metadata-dense separately makes250000 leaf String requests/250000 allocator
bytes and250000 metadata boxes/22000000 bytes. Labelled leaf-metadata residence
is0.303480s of0.685818s (44.25%). The leaf-string boundary has zero observed
sampled weight; that is not zero CPU. Compiler elision/tail dispatch can leave
this work in leaf_other. Counters establish its allocation cost independently;
these stacks do not establish exclusive String CPU or physical-copy bytes.

ONE candidate: specialize only nonspilled2–4-child materialization with safe
fixed-size array-to-Vec construction, preserving exact length/capacity and moving
each owned node once. Keep empty/single/spilled/deep and metadata paths unchanged.
Constant layouts and bulk initialization may reduce dynamic allocation/transfer
setup CPU at the measured hotspot. This does not remove heap requests or shrink
backing; LLVM may already optimize the original loop. The prior one-child-only
candidate was rejected; this experiment targets the separately measured multi
group. No unsafe code, dependencies or public ownership/layout changes.

Freeze BEFORE candidate code:122 comparison captures in order:48 feature-free
ordinary CPU,14 controls,36 existing resource profiles,18 detailed requests and6
labelled native profiles. Ordinary3 ABBA cycles,parse16/constructor32,warmup1;
controls parse16; requests once; native16/1/8. Separate from15 valid diagnosis
and its1 failed attempt: planned138 actual attempts/137 valid if no further
failures. Keep all further failures/rejections/retries/exclusions and exact
original reason, pending sequence, closed known target/sampler lifetimes.

Accept only >=3% median paired parse CPU reduction at BOTH1MB/10MB and>=2/3
favorable cycles each; constructor median nonregression and>=2/3 wins; all9
independent semantic/source/allocation/retained/storage budgets nonincreasing.
Native/scopes are diagnostic only; no pooling, threshold tuning or second
candidate. Publish every paired CPU/wall/peak/resource/scope/native metric and
increase, with control→labelled calibration separate. Restore a rejected runtime
and its candidate-only test exactly to D, retaining candidate Git source.
