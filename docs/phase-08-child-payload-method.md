# Child storage and leaf payload measurement method

Use Windows64, PowerShell7.3+, pinned Rust/Cargo1.90 and the untracked lockSHA
A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87.
On a new clone copy the archived Cargo.lock.snapshot to Cargo.lock, then run
`cargo fetch --locked` once to prepare the offline cache. Verify the portable
VerySleepy0.91 installer/extractor and eleven executable/DLL pins from the
original stack CPU native-tools authority. There is no global installation or
system-symbol download. Runtime D and candidate E are immutable Git revisions.

Two independently opt-in features instrument production code:

- child-payload-stack-labels enables builder-stack-labels/consumer-kernel only.
  Native builds use debug1, the prepared production build tag and batches16 at
  mixed1MB,1 at mixed10MB and8 at metadata-dense. Preparation/default tree/event
  proof/warmup/result fingerprints and destruction remain outside the tag.
- child-payload-profiling enables builder-assembly-profiling/consumer-kernel and
  stats_alloc. A dedicated child_requests process installs the global counter,
  prepares events before READY, builds once and retains the tree through END/ACK.
  This serial process does not establish concurrent editor attribution.

The16 fixed rows are frames,tag_payload,push_inline,spill_alloc,spill_grow,
spill_push,deep_push,finish_empty,finish_single,finish_multi,finish_spilled,
leaf_string,leaf_metadata,leaf_other,other,total. Child categories separate the
initial inline spill, backing growth and non-growing push, and finish shapes.
String conversion and metadata backing are sequential subscopes inside the
existing leaf measurement. Their stats are subtracted from that enclosing leaf
for exclusive leaf_other; total-other reconciles the remaining build work.
Leaf_other operations count every leaf event, while String/metadata operations
count their own conversion/construction calls. Operation counts describe scope
invocations, not exclusive CPU or an allocation count. All allocator count/byte
fields reconcile exactly and an uncalled explicit scope must report no activity.
Prepared input releases can occur during build: these are not retained AST bytes
or physical-copy traffic. Independent nine-fixture storage/retained budgets stay
the acceptance authority.

CHILD,1 binds run ID/PID, fixture/route/policy, one build/one warmup, source
length/FNV, options36254, raw event count/end/digest and full tree digest.
READY/GO→END/PROOF→16 ordered SCOPE rows→PROOF/DONE form one window. The checker
requires21 lines and the exact independent event/depth/child-shape authority for
all16 counts. A Rust topology walk without production buffers/counters verifies
all nine authority rows, plus deep and wide midpoint semantics against production.
Full tree values/ranges/Debug, public String ownership and clone behavior remain.

NATIVE,1 binds the retained batch, source/options/events/tree. The executable is
renamed consumer_native.exe for stable module identity; its PDB keeps the original
child_payload_native.pdb CodeView basename. Before launch, verify original
executable/PDB hashes and GUID+age, then matched module addresses/bounds and raw
symbol/source records. The first failed alias-PDB capture remains in raw history.
It is not pooled with the six successful diagnosis profiles.

Native buckets partition nearest project ancestors below the build tag into
child_vec_allocate,child_vec_transfer,child_finish_other,child_push,leaf_string,
leaf_metadata,metadata_other,leaf_other,other. with_metadata uses a valid leaf
ancestor only below the tag; foreign modules and callers above it cannot claim
leaf context. Residual/unknown weight is never discarded. These QPC weights are
sampled residence, not exclusive component CPU. Heap/growth/copy symbols remain
overlapping heuristics. A missing sampled String label is not zero String CPU;
elision/tail dispatch may leave that work in leaf_other. The candidate fuses its
2–4-child materialization; its work can migrate from allocate/transfer into
child_finish_other, so bucket reductions alone cannot establish a speedup.

Use3seconds/100 samples/0.2 tagged seconds/<=5% unresolved application residence,
1second attach,90second deadline,1.5GB observed peak and5second cleanup grace.
State transitions occur before sampler launch/ACK; duplicate READY cannot replace
an existing sampler. Guards run every loop and read wait, including immediately
available output. Preserve raw started/exit fields; proven unstarted samplers
normalize to zero lifetime, while every known target/sampler must have a closed
lifetime preceding the next UTC catalog admission. An ambiguous lifetime cannot
certify serial collection. Preserve failed/rejected/excluded directories and
exact original errors; post-completion failure replay compares a stable relative
member identity while retaining the original catalog/verification message.

The [prospective experiment](phase-08-child-payload-experiment.md) freezes15 valid
diagnoses plus122 comparisons, with one additional failed diagnostic attempt
already retained. Diagnosis was collected on December10; fresh D/E comparison
builds and captures resume on December12. environment.json and
comparison-environment.json preserve both epochs; diagnosis/calibration is not
pooled into acceptance. All build variants in a phase share physical source/cache
paths, exact features/recipe and a complete checked Cargo argument vector. Extra
or duplicate profile/compiler/target overrides are rejected.

Reproduce with fresh owned paths after preparing the portable tools:

```powershell
$d='2301ffd3f4757cd20af374a45c7c0eae4e57b589'
$e='ffe356898b35b19f7e28cf250d3abcc230c36019'
$build='target/phase-08-child-payload/builds/reproduction'
$profiler='target/phase-08-child-payload/tools/sleepy/app/sleepy.exe'
./scripts/build-phase8-child-payload.ps1 -Directory $build -DiagnosticBaseline $d -CandidateCommit $e
foreach($group in 'cpu','controls','diagnostics','requests','native') {
  ./scripts/capture-phase8-child-payload.ps1 -BuildDirectory $build `
    -Directory ('target/phase-08-child-payload/captures/reproduction-'+$group) `
    -DiagnosticBaseline $d -CandidateCommit $e -Group $group -Profiler $profiler
}
```

Build initial diagnosis baseline-only with kinds native-control,native,child-requests,
then collect diagnosis-native and diagnosis-requests. Resumes use fresh suffix
cohorts and the first uninterpreted sequence. Explicit completed exclusions use
the archiver's ExclusionsFile (schema1; cohort/scheduled_directory/nonblank reason)
and remain raw/policy history, outside preliminary gates. Orphan/duplicate
decisions and repeated included CPU occurrences fail. No hidden retries.

Only ordinary feature-free CPU (3 ABBA cycles,parse16/constructor32,warmup1) and
all nine independent resource budgets determine acceptance. Controls parse16;
resource/request profiles build once. Native/counter CPU is diagnostic. Keep
every paired metric/increase and separate control→labelled calibration. A
rejected runtime and candidate-only test are restored exactly to D without a
second candidate or threshold tuning.

Canonical replay checks independent raw membership/hashes before interpretation,
original Git source/controller/tool bytes, exact recipes/artifacts, source/event/
tree and CPU envelopes, sidecars/native partitions, explicit interpretation,
pending sequence/catalog/lifetime history, every published table and verdict.
Hot rows include group/sequence/kind. Public evidence omits executables/PDBs and
profiler caches, retaining original hashes/GUID+age certificates: offline binary
or PDB reconstruction is outside this certificate contract.

The optional Windows-only `scripts/tests/phase8-child-payload-deployment.ps1`
checks the real original PE/PDB pair in both diagnosis native build kinds. It
requires fresh `target/phase-08-child-payload/builds/diagnosis/baseline` artifacts
and is run locally before those scratch builds are removed. Hosted cross-platform
CI runs the archived certificate/native/error replay models instead; it does not
have those original binaries or reconstruct their PDB contents.

```powershell
./docs/performance/2026-12-10-child-payload/audit-evidence.ps1
```
