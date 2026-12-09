# Prospective build/drop native comparison

Diagnosis completed at D428c10583ef3fe01140a3bf063d929d47cde4ff8 before choosing
this candidate:4 valid native profiles, no failed pilot. Tagged seconds are
0.559984/0.686844 (1MB build/drop),0.333171/0.415410 (10MB). All unresolved app
weight is0; peak0.573–0.970GB fits1.5GB. Matched project PDBs identify SyntaxNode
recursive drop glue as35.1264%/45.1457% of the tagged drop leaf residence. System
export names (including RtlUpcaseUnicodeString) are not evidence of Unicode case
conversion: heap/copy categories are symbol heuristics without system-PDB proof.

ONE candidate: consume SyntaxSnapshot children using its existing root-child Vec
as a work list. Move descendants into spare slots only when capacity already
fits; otherwise use the unchanged recursive subtree destructor. No new reserve,
allocation, persistent representation or public value change. Root vector storage
and individual child buffers still free exactly once. The hypothesis is reduced
recursive drop-glue overhead in wide trees; extra node moves may instead regress.

Before comparison freeze:48 ordinary CPU captures (2 sizes x parse/constructor x
3 ABBA cycles; parse16/constructor32, warmup1),14 controls (parse16),36 resource
captures (9 fixtures x allocation/growth x2),8 native profiles (2 sizes x build/drop
x2 variants). Total106 comparison plus4 diagnosis=110. Order CPU,controls,
diagnostics,native. Native batches remain build16/drop64 at1MB,build1/drop4 at10MB,
with debug1 and consumer-kernel only. Ordinary CPU has no diagnostic features.
Native process CPU/wall and stack residence are diagnostic, never subtracted from
or pooled into ordinary parse. Keep all failed/rejected/recovered attempts and
explicit interpretations. No retuning or second candidate.

Accept only >=3% median paired ordinary parse CPU reduction at BOTH sizes and
>=2/3 favorable cycles each; constructor median nonregression with>=2/3 wins;
all nine semantic/source proofs, allocation requests/bytes and independent retained
backing/storage quantities nonincreasing. Native stacks explain changes but are
not acceptance gates beyond required coverage/identity. Restore a failed runtime
candidate exactly to D and retain all deltas/increases/source identities.
