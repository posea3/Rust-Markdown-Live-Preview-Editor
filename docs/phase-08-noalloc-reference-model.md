# Allocation-free link/reference storage model

The compiled64-bit model packs link kind into reference text's existing enum
storage: reference24 bytes,link72 and full metadata80,compared with the current
24/80/88 bytes. SyntaxNode remains48 bytes and its Vec children are unchanged.
The model is opt-in only; production adoption still requires the frozen full
CPU/resource/native-editor experiment.

The inline variant owns the same15 UTF-8 bytes,length and link kind. Eleven
heap variants encode the kind in their discriminant and own the original
Box<str>. Moving an existing MetadataText into this representation makes zero
allocator allocation,reallocation or deallocation requests. All11 kinds retain
the15-byte threshold,including7/8/15/16-byte cases,Unicode,NUL and empty values.
Heap pointers transfer unchanged; clones retain independently owned nonempty
boxes and unchanged request counts. Const kind access uses a static borrowed
value,as required for a type containing destructors. Logical equality/debug do
not depend on whether identical values use inline or heap storage.

The layout model includes every public metadata variant and a separate exact
legacy link layout.64-bit magic sizes are conditional;other targets report their
actual compiled sizes. Rust's layout is measured,not treated as a stable ABI.
Serial stats_alloc observations exclude prepared inputs,assertions,formatting,
output destruction and the later tree census. The model API and sample module
do not change the normal production metadata layout.

|Fixture|Metadata boxes|Projected metadata bytes saved|Added packing requests|
|---|---:|---:|---:|
|mixed-10kb|172|1376|0|
|mixed-100kb|1724|13792|0|
|mixed-1mb|17240|137920|0|
|mixed-10mb|172412|1379296|0|
|single-line|0|0|0|
|metadata-dense|250001|2000008|0|
|metadata-scalars|0|0|0|
|deep-single|0|0|0|
|deep-wide|41664|333312|0|

[All cost rows](phase-08-noalloc-reference-model.csv) bind a real AST census to
the original public payload counts and exact layout difference. These are
projected requested/retained metadata bytes,not allocator usable-size,working
set,private bytes or an editor CPU improvement. The actual candidate must still
prove unchanged requests and semantic/source results on all nine fixtures.

The new experiment treats this as a storage-memory candidate. Ordinary CPU
must not regress;the older3% complete-parser speedup test is reported separately.
Actual editor edit/selection,first presented frame,reset and whole-process CPU/
memory are checked under the prospective bounds in the
[specification](superpowers/specs/2026-12-13-noalloc-editor.md). No previous
experiment's frozen verdict or threshold is changed.
