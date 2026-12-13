# Builder assembly measurement method

Use Windows64, PowerShell7.3+, pinned Rust/Cargo1.90, the exact untracked lock and
an exclusive capture lease. On a new clone:

```powershell
Copy-Item docs/performance/2026-12-09-builder-assembly/Cargo.lock.snapshot Cargo.lock
cargo fetch --locked
```

The lockSHA is A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87.
Restore the portable sampler/extractor from the archived native-tools authority;
verify installer/extractor and11 x64 executable/DLL hashes. No global installation
or system-symbol download is needed. Tool licenses/source provenance remain in the
original stack CPU authority. Native PE/PDB hashes, GUID+age and loaded addresses
must match the fresh symbol build and the exact producer.

Two independent opt-in features instrument the production builder:

- builder-stack-labels enables consumer-kernel and non-inlined boundaries for
  tag/leaf creation, metadata backing, shallow/deep child push and finish. It has
  no allocator counter or per-event timer. Release debug1 native batches remain
  build16 at1MB/build1 at10MB. consumer-kernel alone supplies the unlabelled control.
- builder-assembly-profiling enables consumer-kernel and stats_alloc. A dedicated
  builder_requests process installs the counter and builds one prepared event
  stream. It reports fixed disjoint frames/tag_payload/leaf_payload/shallow push/
  deep push/child_finish/other/total rows. Default builds contain neither feature.

Each request row contains operation count and the six stats_alloc count/byte
fields. These are allocator statistics, not measured memory-copy traffic.
Prepared event storage/decoding and result fingerprints/destruction stay outside
the measured build. Some input ownership releases occur inside assembly; do not
derive retained AST backing by subtracting these byte fields. Use the independent
nine-fixture retained/storage census. The process-global request counter is used
only in a dedicated serial producer, not a concurrent editor attribution claim.

The ASSEMBLY,1 wire binds run ID/PID, fixture/route/policy, one build/one warmup,
source length/FNV, options36254, raw event/end/digest and tree digest. READY/GO
precedes the build; END captures CPU immediately; PROOF/ACK precedes the8 ordered
SCOPE rows, actual tree verification and DONE. The result remains owned through
END/ACK. Operations bind to raw events: frames=end+1,tag=end,leaf=events-2*end,
shallow+deep pushes=events-end. The checked-in operation authority binds the exact
event count/digest and all eight operation counts for each fixture. A separate
Rust event-depth walk checks that authority without invoking the builder/counters;
a20-quote semantic control asserts16 shallow pushes,6 deep pushes and16 finishes.
Other operations are0; scope rows sum exactly to total. An uncalled explicit scope cannot claim allocator activity.
CPU from this counter build is diagnostic and never an ordinary CPU gate.

Native uses the unchanged NATIVE,1 protocol, production build tag and retained
batch proof. A1-second untagged attach interval precedes GO; require3seconds,
100 samples,0.2 tagged seconds and<=5% unresolved application residence. All
preparation/proof/result and batch-container destruction stay outside the tag.
Native builds cannot enable request or parser allocation counters. Each tagged
stack is assigned to its nearest labelled project ancestor before the build tag:
metadata_backing,tag_node,leaf_node,child_push,child_finish,other. Buckets partition
QPC stack residence; they are not exclusive per-component CPU timings. Frames
from foreign modules or callers above the work tag cannot claim a bucket.
Heap/growth/copy symbol-name heuristics overlap and imply no physical-copy bytes.
The diagnosis control/labelled pair discloses perturbation without subtraction.

All workers retain90-second deadline,1.5GB observed peak and5-second cleanup
grace. Preserve every failed/rejected/recovered/excluded directory and catalog.
Preflight rejection stores scheduled work, error and available build snapshot;
it invents no child. StartSequence is checked against1..schedule.Count before
path/lease I/O. Resumes use fresh suffix cohorts. Every attempt has an ordered UTC
catalog admission and pending sequence. Known target and sampler lifetimes must
close before the next admission; an ambiguous exit blocks serial certification
until separate cleanup proof exists. Failed post-completion validation replays
the same ordered wire/native/parts checks and exact original error.
Raw sampler started/exit fields are checked together; a proven unstarted sampler
has zero lifetime even though its raw PID/creation fields are absent. A single
READY→END→DONE state machine runs before sampler launch or acknowledgement.
Deadline/memory/shutdown checks run on every loop, including immediately available
lines. Failed verification keeps its original message verbatim and stores a
stable validation identity with the capture directory replaced by `{capture}`;
replay compares that identity and relative member across archive relocation.

The [prospective experiment](phase-08-builder-assembly-experiment.md) freezes13
baseline diagnoses before one candidate, then120 comparison captures. Reproduce
with fresh paths and the portable profiler:

```powershell
$d='1b2abc6524a27ee55b4f17edcd59e265bfe2484a'
$e='4181c1f6562f69330331ca3c4cbab18585a885a3'
$build='target/phase-08-builder-assembly/builds/reproduction'
$profiler='target/phase-08-builder-assembly/tools/sleepy/app/sleepy.exe'
./scripts/build-phase8-builder-assembly.ps1 -Directory $build -DiagnosticBaseline $d -CandidateCommit $e
foreach($group in 'cpu','controls','diagnostics','requests','native') {
  ./scripts/capture-phase8-builder-assembly.ps1 -BuildDirectory $build `
    -Directory ('target/phase-08-builder-assembly/captures/reproduction-'+$group) `
    -DiagnosticBaseline $d -CandidateCommit $e -Group $group -Profiler $profiler
}
```

For initial diagnosis build baseline only with `-Kinds native-control,native,builder-requests` and capture diagnosis-native,diagnosis-requests. Each build phase
uses one physical source/cache path, with exact source, features, flags, compiler/
Cargo and lock pinned. Ordinary CPU remains feature-free, parse16/constructor32,
warmup1 and3 ABBA cycles. Controls parse16; resource/request builds run once.
The complete ordered Cargo command is reconstructed from the validated recipe,
paths, kind and example at admission and replay; extra/duplicate overrides fail.
Accept only the frozen ordinary CPU and nine resource gates. Native and scope
metrics never override them; a rejected runtime is restored without a second
candidate or hidden measurement retries.

For an explicitly excluded completed occurrence, pass `-ExclusionsFile` to the
fresh archiver. The JSON has schema1 and an `exclusions` array of objects with
`cohort`, `scheduled_directory` and nonblank `reason`. The original file is copied
into raw `exclusions.json`; policy attempts retain interpreted=false and the exact
reason. Unknown/duplicate decisions fail. Every completed excluded attempt is
still validated and retained, but only interpreted occurrences enter preliminary
CPU/resource gates. Exclude any subsequent uninterpretable suffix too, then resume
the first uninterpreted sequence in a fresh cohort; replay enforces that history.

Canonical replay checks independent raw membership/hashes before parsing, original
Git collector/build source and tool bytes, artifact paths/features, all attempt
history and wire/CPU envelopes, event/tree proofs and sidecars. It reconstructs
native buckets, request scope tables and every paired metric/increase, including
label_calibration separately from candidate changes. Public evidence omits
executables/PDBs and profiler caches; pinned hash/GUID certificates remain, so
PDB contents cannot be independently reconstructed offline from the archive.
Consistency fingerprints complement exact Rust semantic/ownership/range tests.

```powershell
./docs/performance/2026-12-09-builder-assembly/audit-evidence.ps1
```

Historical raw files and numeric tables remain immutable. Only derived current-tool
certificates are repinned when a shared checker changes.

Hot-symbol profile identity was completed in the child/payload follow-up:
native-hot.csv appends kind and scheduled sequence to the original columns. The
group/sequence pair identifies one actual control/labelled or baseline/candidate
capture regardless of row order. Original row order, names and weights remain
unchanged, as do every raw file, other numeric table and the rejection verdict.
