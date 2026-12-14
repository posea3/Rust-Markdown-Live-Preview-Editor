# Metadata assembly, transfer, clone and drop CPU

The sole common-metadata construction candidate is **rejected**. All164 fixed
Windows comparisons completed successfully; ordinary complete-parse CPU misses
the prospective3% requirement at both sizes. Production and candidate-only tests
are restored exactly to diagnostic baseline D. The candidate remains in Git for
reproduction; the new opt-in kernels, collector, independent authority,
regressions and original evidence remain.

| Ordinary CPU, candidate minus baseline | Median paired change | Favorable cycles | Fixed gate |
| --- | ---: | ---: | --- |
| mixed1MB parse16 |+0.8197%|1/3|fail|
| mixed10MB parse16 |-0.6061%|2/3|fail: less than3% reduction|
| mixed1MB constructor32 |+1.6949%|1/3|fail|
| mixed10MB constructor32 |+1.6824%|0/3|fail|

Negative changes mean less CPU. Each row uses3 ABBA cycles with two executions
per variant per cycle, one warmup and the unchanged feature-free ordinary binary.
All nine independent semantic/source/allocation/retained/storage budgets pass;
the four separate metadata request scopes introduce no extra allocation requests
or requested bytes. These passes cannot override the ordinary CPU gates.

## What was separated

Four dedicated contexts call real production constructors or owned-value
operations: tag/leaf metadata assembly; transfer of104-byte owned records;
public SyntaxMetadata deep clone; and destruction of zero-child SyntaxNodes.
Preparation, reservation, input/source/tree proofs and the non-drop contexts'
destruction occur outside their CPU window. The allocator executable measures
each operation in a separate scope and has separate features from the CPU build.

The baseline diagnosis and [frozen hypothesis](phase-08-metadata-cpu-experiment.md)
show scalar metadata can have zero allocator activity while still taking CPU.
The candidate selected existing canonical metadata at known empty heading,
block-quote and None/Some1 list tag origins, retaining the generic noncommon
fallback and every owned String/box/child Vec/layout/public contract.

| Dedicated assembly CPU per operation | Median paired change | Favorable cycles |
| --- | ---: | ---: |
| mixed1MB |-8.0000%|2/3|
| mixed10MB |-9.0909%|3/3|
| metadata-dense |0.0000%|1/3|
| metadata-scalars |-10.5263%|3/3|

These are diagnostic contexts with Windows timer quantization, fixed different
batches and only three paired cycles. Transfer is a record model, clone excludes
the outer metadata Box and drop includes it. Their times cannot be added or
subtracted to infer exclusive full-parser cost, physical memcpy CPU or evidence
that ordinary parsing clones metadata. The isolated improvements did not satisfy
the complete-parse acceptance conditions. No whole-editor or other-platform
speedup or process-memory reduction follows from this study.

## Original evidence and validation

The [archive](performance/2026-12-14-metadata-cpu/README.md) retains1499 original
raw files:194 attempts /193 valid workloads, comprising29 valid diagnoses and
164 comparisons. It publishes193 observations,108 scope rows,4 CPU gates,
678 deltas and **all124 positive deltas**. Thirteen original build certificates
bind full D/E source, compiler/Cargo/target/release recipe, features, Cargo
artifacts, builder and binary hashes. Comparison variants used the same recorded
physical source/cache paths. Binaries and PDBs are not published.

One original ordinary diagnosis failed collector validation because a required
EVENTS stderr proof was incorrectly rejected. Its process succeeded, but its
original false verification remains failed/not included. A collector-only repair
and a fresh four-slot cohort complete the diagnoses. Replay reproduces the
original failure in an isolated function scope and independently checks its
ordinary CPU/event proof with the repaired reader, without modifying its files.
There were no additional workload failures in the164 comparisons.

After all10 comparison binaries were built, the original builder's pair check
failed on PowerShell OrderedDictionary key adaptation. An actual-type RED→GREEN
regression fixes grouping/filtering before any comparison capture. The same ten
artifacts and original logs are retained and validated; no runtime, recipe,
schedule, threshold or capture was rerun for this check.

Replay verifies original membership/bytes, prospective Git blobs and ancestry,
source/tool/build certificates, mode/warmup/guard/lifetime/order/event/tree/scope
proofs, every published table, the rejected verdict and actual committed raw Git
blobs. [Method and reproduction](phase-08-metadata-cpu-method.md) and
[rulings/review](phase-08-metadata-cpu-review.md) record the boundaries and costs.
Final-head CI and guarded scratch cleanup are attested outside source after the
last source commit.

## Remaining Phase 8 work

The candidate is closed. Further CPU profiling should connect real builder
metadata construction to node storage and child assembly, and distinguish call,
store and allocator costs before choosing another representation. This study
does not establish an exclusive CPU share for any one of those operations.

Incremental/background parsing with full-parse fallback, block reconciliation,
incremental projection, viewport/layout caches and the block height index remain.
Native10MB/giant-line, OS keyboard/IME, accessibility, other-platform performance,
long-running resource behavior, stack integration and the Phase9 library/API
gate remain separate from this headless study. The
[prior actual editor CPU/memory evidence](phase-08-noalloc-editor.md) is unchanged.
