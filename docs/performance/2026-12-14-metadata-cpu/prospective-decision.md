# Prospective metadata assembly CPU comparison

Before any candidate runtime code, D3c7f2b127477cb923cb414db1c2a2b57f046e7a7
has29 valid diagnoses:16 operation CPU,9 four-route allocator and4 ordinary CPU.
One original ordinary attempt failed collector validation, not its process:
a required EVENTS stderr row was rejected. Collector531b89e6510513e0a86d19cf54dd0a0038dcdf54
repairs delegation; its fresh ordinary cohort completes all four slots. The
failed original remains unchanged/not included. There is no exclusion or hidden retry.

| Diagnostic context, ns per metadata operation | Assemble | Transfer model | Owned value clone | Zero-child node drop |
| --- | ---: | ---: | ---: | ---: |
| mixed1MB |113.290313|44.506909|72.829487|56.645157|
| mixed10MB |90.625943|42.076330|64.732816|55.022894|
| metadata-dense |140.624438|31.249875|62.499750|93.749625|
| metadata-scalars |50.659990|43.060992|35.461993|7.598999|

These single-process, quantized contexts have different batches and stored
records. Transfer uses104-byte owned records; clone omits the outer node metadata
Box, while drop includes it. Do not add/subtract them to infer exclusive parser
cost or physical memcpy bytes. The highest observed peak is1295818752 bytes,
below the unchanged1500000000 limit.

mixed1MB has30170 selected metadata nodes, including17240 boxed and12930 common.
Assembly makes21550 allocations/1534360 requested bytes; transfer makes0 requests;
clone12930 allocations/81890 bytes; drop30170 deallocations/1599010 bytes.
At mixed10MB the respective values are215515/15344668,0,129309/818957,
301721/15991213. The dense corpus has250001 metadata nodes: assemble500002
allocations/22250089 bytes, clone250001 allocations/250001 bytes and drop500002
deallocations/22250089 bytes. Scalar metadata has48192 nodes,0 text bytes and0
allocator activity in every route. Its assembly still costs50.659990ns/operation.
These counts describe independent scopes, not retained-tree sums.

The ordinary feature-free baseline is984.375ms parse16 /953.125ms constructor32
at1MB and8843.75ms /7625ms at10MB. These single diagnoses are context only;
candidate acceptance uses the fixed repeated comparison, not these four numbers.

ONE hypothesis: specialize construction of already-known common metadata at its
tag origin. Empty heading metadata, block-quote kinds and list starts None/Some1
can select the existing canonical CommonMetadata without assembling/moving the
large SyntaxMetadata value through the generic classifier. Keep the generic
fallback for nonempty headings and noncanonical list starts. Keep all current
owned Strings, boxes, child Vecs, node/metadata layouts, const reference getters,
ranges, clone/Debug/Eq and allocator budgets. This is a small CPU/call-boundary
hypothesis, not proof that classification alone caused the measured residence.
LLVM may already remove some work and binary layout can regress whole parsing.

Alternatives are deferred: removing required nonempty String or metadata Box
ownership would change the public contract; shared payloads/new unsafe code are
outside scope; making the transfer benchmark adopt its input Vec would optimize
a diagnostic model without demonstrating production benefit. The previous8-byte
storage candidate remains rejected and is not retried here.

Freeze164 comparison slots BEFORE candidate code:48 ordinary CPU,14 controls,
36 independent resource profiles,18 four-scope request profiles and48 direct
assemble windows. All eight diagnosis/comparison schedules are committed as
original -text CSVs. Direct assemble has3 ABBA cycles for mixed1MB,mixed10MB,
metadata-dense,metadata-scalars; ordinary CPU3 ABBA cycles per size/route,
parse16/constructor32,warmup1. Request and growth profiles have0 warmups;
all other producers have1, cross-checked against capture kind and schedule.

Accept only >=3% median paired ordinary parse CPU reduction at BOTH sizes and
>=2/3 favorable cycles; constructor median nonregression and>=2/3 favorable;
all nine independent semantic/source/allocation/retained/storage budgets pass.
Direct/scope benefits cannot override a full-parser CPU miss. Keep all positive
deltas and failures, with no gate tuning or second candidate. Restore rejected
production/candidate-only assertions exactly to D. No overall editor, OS input,
other-platform or physical-copy claim follows from this study.
