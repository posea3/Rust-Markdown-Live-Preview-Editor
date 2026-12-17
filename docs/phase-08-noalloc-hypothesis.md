# Allocation-free metadata packing: prospective decision

Diagnostic runtime D: `55bf991b7b99da16b247eada909f850455667e01`.
Collector repair: `b338b757e0c2d7df535c730f230e397cbfd520b0`.
All17 intended baseline diagnoses completed on Windows64 before this decision;
the original failed pre-handshake native attempt is retained separately.
No production packing candidate has been implemented yet.

The concrete model keeps reference storage24 bytes and all15 inline UTF-8
bytes, moving the existing Box without allocation/reallocation/deallocation.
It reduces link80→72 and full metadata88→80 bytes on this64-bit build while
retaining SyntaxNode48 bytes and ordinary Vec ownership. The nine-fixture
projection saves137,920 requested/retained metadata bytes at1MB,1,379,296 at10MB
and2,000,008 in metadata-dense. These are allocator-layout savings, not process
private/working-set, usable-size, GPU memory or CPU improvement measurements.

Baseline headless process CPU for parse16/constructor32 was1,093.75/875.00ms
at1MB and9,156.25/7,312.50ms at10MB. Actual editor1MB total edit/selection UI
and process CPU was281.25/109.375ms respectively. Sample-END working set was
254,140,416/245,071,872 bytes; private bytes561,881,088/559,620,096. Native
stage observations remain separate and are not subtracted from totals.

Select ONE candidate: use the modelled kind-tagged reference in production
SyntaxLinkMetadata; preserve destination/title conversion, metadata boxes,
child Vec storage, public Strings/slices/const getters and independent clones.
No parser, layout, renderer or native protocol change is part of the candidate.

The ten adjacent prospective CSVs in
`performance/2026-12-13-noalloc-editor/` freeze17 diagnosis and152 comparison
slots before candidate code. The17 diagnoses precede CPU48,controls14,
resources36,requests18,editor-total24,editor-controls8,editor-stages4. Every
failure and retry stays in the archive, without increasing included slots.

Use the already committed specification gates unchanged: all nine resource
budgets nonincreasing, strict metadata-byte reduction where boxes exist; each
of four ordinary CPU contexts median paired change<=0 and>=2/3 nonworse
cycles, ties allowed. Keep the previous3% parse-speedup flag separate. Native
edit AND selection total pairs/median UI and process increase<=31.25ms;
lifetime CPU increase<=max(31.25ms,5%); startup/sample-END working/private and
whole-process peak increase<=max(4MiB,5%). No pooling actions/roles/diagnoses,
no retuning, no second candidate. If any gate fails, restore the exact D
production and candidate-only test/layout source; retain E in Git.

Native memory observations include process caches/other activity. END is
before fresh-reference work; frame/reset points are after reference proof and
stay distinct. The comparison establishes bounded process nonregression only,
not a process-memory reduction or physical/OS-keyboard/IME latency claim.
