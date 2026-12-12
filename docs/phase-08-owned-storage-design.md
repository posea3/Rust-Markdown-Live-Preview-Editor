# Owned syntax storage: compatibility and measured cost

The current owned Vec remains the production representation. A recursive owned
Box-slice model reduces the64-bit node layout from48 to40 bytes, but introduces
8621/86207 additional shrink requests at mixed1MB/10MB. That violates the
existing nonincreasing request budgets before a CPU candidate is considered.

## Public ownership contract

`children() -> &[SyntaxNode]` and `metadata() -> &SyntaxMetadata` expose borrowed
references into owned storage. Public nonempty String fields and clones retain
independent ownership, including after source/input/snapshot drop. Getters do
not allocate. Kind,range,Debug,fallback,deep/wide semantics and Send/Sync remain.
Private layout can change only while those contracts and all resource budgets
hold; no unsafe storage/dependencies or public indexed/view tree is introduced.

An inline recursive child array has infinite size. Boxing each child/Vec header
adds heap requests. A shared arena or interned/non-String payload would need a
separate ownership/API design. Reconstructing a compact metadata payload on the
getter cannot return the existing stable `&SyntaxMetadata` without storing that
full public value; lazy allocation would change the getter contract. Existing
finite empty/scalar canonical values already cover the safe shareable cases.

## Concrete Box-slice model

The feature-only recursive `BoxedNodeLayout` contains exactly the corresponding
kind,range,metadata,common-tag and owned `Box<[Self]>` fields. It never enters a
production tree. A serial stats_alloc test walks nine real ASTs, groups exact
child lengths/capacities, constructs Vecs of the actual40-byte model elements,
then measures `into_boxed_slice()` alone. No prepared allocation, fingerprint,
dummy-node setup or output destruction is inside that measurement.

The independent public-slice walk checks nodes and child lengths. Every model
group verifies zero new allocations and exactly one shrink reallocation for
nonempty spare backing, including signed byte changes.64-bit48/40 assertions
are conditional; the census uses actual sizes on other pointer widths.

|Fixture|Nodes|Spare child slots|Added shrink requests|Projected child-backing bytes saved|
|---|---:|---:|---:|---:|
|mixed-10kb|1979|254|87|28016|
|mixed-100kb|19827|1510|863|231088|
|mixed-1mb|198261|39676|8621|3490528|
|mixed-10mb|1982739|265670|86207|28614064|
|single-line|3|0|0|16|
|metadata-dense|250005|12144|1|2582944|
|metadata-scalars|192769|46736|1|3785472|
|deep-single|410257|14254|1|3966240|
|deep-wide|388865|32768|13889|4683776|

[All numeric rows](phase-08-owned-storage-design.csv) come from the real test.
The saved-byte column is the projected difference
`old_capacity * old_node_size - used_length * boxed_node_size`; it excludes
root/header stack padding, allocator-internal usable size and metadata backing.
It is a layout/backing model, not a measured optimized AST or CPU speedup.

## Decision

Keep current Vec and public owned metadata. A Box-slice-only replacement fails
eight of the nine request budgets. Mixing slack Vec and exact boxed slices adds
a representation discriminator/header, which also needs independent layout,
allocation,clone and CPU proof before adoption. No reinterpretation, shared
nonempty String, public-slice replacement or budget relaxation is part of this
slice. Continue with production leaf conversion/metadata CPU separation to
select one measured candidate under the unchanged complete-parse gate.
