# Phase 8 — direct consumer/build and AST drop CPU

This slice repairs the two deferred validators from [PR46](https://github.com/posea3/Rust-Markdown-Live-Preview-Editor/pull/46).
It is stacked on PR46; no merge or new whole-editor speedup is implied.

The prepared-event experiment calls the real generic production tree builder.
The feature-only `build_prepared` adapter adds no clocks/counters to default
parsing. Each build result remains uniquely owned through END/ACK; fingerprinting
and AST destruction follow outside its CPU window. The drop route builds/proves
its tree before READY and destroys its last owner inside the window. Source,
document/snapshot and event-buffer allocation/free stay outside these stage
windows. Event payload consumption and its associated drops remain inside build.
Consumer/build is one combined phase: draining events, validating ranges,
constructing metadata and assembling nodes/children. There is no separate
exclusive assembly estimate and no subtraction of unrelated batches.

## Baseline diagnosis

Twelve fresh Windows64 processes, three per size/route, preceded candidate
selection. Each sum comprises16 nonoverlapping CPU windows in the SAME process.

| Input | Route | CPU sums across three captures (ms) | Work wall sums (ms) |
|---|---|---|---|
|1MB|consumer/build|328.125 /406.25 /328.125|330.804 /332.425 /336.338|
|1MB|last-owner AST drop|156.25 /125 /140.625|117.364 /116.703 /119.551|
|10MB|consumer/build|3984.375 /4078.125 /4140.625|4106.338 /4214.827 /4434.124|
|10MB|last-owner AST drop|1109.375 /1156.25 /1140.625|1113.612 /1134.003 /1150.079|

Windows user/kernel CPU is quantized, including boundary attribution error; the
per-iteration handshakes add a little process CPU. CPU and work wall therefore
need not agree for short windows. Prepared-input cache behavior also differs
from ordinary streaming parse. These sums are not additive fractions of the
ordinary parse batch. No new native profile was used to infer exclusive CPU.

## Prospective comparison

The [frozen experiment](phase-08-consumer-build-drop-experiment.md) fixes one
candidate and146 comparison captures independently of the12 diagnosis captures.
Baseline D is `5633f097317d0b7155ffd88d0ad8a96b1c49f1d6`; candidate E is
`a0410a31c4a66db6b51a0c90c640239965c6a5ed`. Both use the same physical
source/cache paths per build cohort, pinned lock/compiler/Cargo, explicit release
settings and exact artifact feature checks. Ordinary CPU has no profiling
features; stage CPU enables only `consumer-kernel`.

The hypothesis was to reuse a validated Start range when the End byte range
matches it exactly. Invalid or different ranges retain ordinary UTF-8 validation
and fallback precedence. This targeted a repeated operation in the larger build
phase; it did not establish that range validation dominated CPU instructions.

The completed ordinary CPU gates reject the candidate:

| Route | Input | Median paired CPU reduction | Favorable cycles | Gate |
|---|---|---:|---:|---|
|Full parse|1MB|-2.380952%|1/3|fail|
|Full parse|10MB|-1.842546%|0/3|fail|
|Constructor/drop|1MB|-1.886792%|1/3|fail|
|Constructor/drop|10MB|0.208986%|2/3|pass|

Negative reduction means CPU increased. The complete parse gate requires>=3%
reduction at BOTH sizes and>=2/3 favorable cycles. Constructor requires median
nonregression and>=2/3 wins. Stage CPU is diagnostic only. The campaign completed
stage, control and resource measurements even after a failed CPU gate; candidate
runtime code and its candidate-only test were restored exactly to baseline D. No retuning or pooled retry is
allowed. All 158 captures are valid (960 direct phase windows); all nine allocation/retained backing and constructor storage pairs pass. The canonical archive pins 1152 raw files and retains all 366 deltas, including 164 increases. See [the archive](performance/2026-12-09-consumer-build-drop).

## Validation fixes

Run IDs must be exactly32 lowercase hexadecimal characters, including on failed
starts, before insertion into either identity set. Null/empty/whitespace,
nonhex/uppercase, wrong lengths and trailing newline reject. Two valid failed
0/0 starts remain separate attempts; genuine process lifetimes remain unique.
Sixteen identity cases pass.

Retained resource comparison now separates equality invariants from per-field
nonincrease. Syntax fingerprints, node count, layout, depth, public string values
and counts, child values/counts and private representation counts remain equal.
Metadata box count/bytes, metadata vector bytes, private heap text bytes, each
public String field-family capacity total and each child-depth-bin capacity total may decrease. One
reduction cannot hide another increase. Nineteen retained-resource cases pass.
The original census reader still validates lengths/capacities and partitions.
Historical stack/growth/secondpass raw bytes and numerical verdicts are unchanged;
only transitive current-tool certificates were repinned.

## Remaining Phase 8 work

The prepared consumer/build phase remains the larger CPU component. Its rejected
range-validation hypothesis calls for targeted native build/drop stacks and finer
attribution of node/child assembly, metadata construction and recursive heap
release, followed by a new prospectively frozen candidate. Actual-editor edit
latency, CPU/wait separation and large-document memory gates still need an
accepted integrated improvement. This slice alone does not complete Phase 8.

## Stage comparison (diagnostic only)

| Input | Route | Median paired CPU change | Median work wall change |
|---|---|---:|---:|
|mixed-1mb|build|-7.14%|6.34%|
|mixed-1mb|drop|15.38%|-0.57%|
|mixed-10mb|build|9.31%|10.65%|
|mixed-10mb|drop|0.71%|-0.18%|

Positive change means an increase. These short-window process CPU sums include counter quantization and protocol overhead. The drop algorithm was unchanged; its variation is another reason stage percentages are diagnostic, not acceptance gates.

## Control observations

| Fixture | CPU change | Work wall change |
|---|---:|---:|
|mixed-10kb|n/a (zero baseline CPU)|3.58%|
|mixed-100kb|0.00%|4.56%|
|single-line|0.00%|3.47%|
|metadata-dense|-1.85%|0.01%|
|metadata-scalars|0.00%|0.59%|
|deep-single|0.87%|-0.74%|
|deep-wide|0.00%|-0.49%|

Each control is one capture per variant,16 parses and one warmup. No medians or inferential speedup claim are drawn from these controls.
