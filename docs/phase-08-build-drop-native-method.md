# Build/drop native stack method

The experiment adds native stack attribution to the production builder and
last-owner AST destruction. It follows the consumer CPU experiment; their timing
columns have different scopes and are never subtracted or pooled. The prospective
schedule and acceptance gates are in [the experiment](phase-08-build-drop-native-experiment.md).

Use Windows64, PowerShell7.3+, the pinned Rust1.90 compiler/Cargo recipe, and an
exclusive capture lease. A new clone needs the exact lock and cached dependencies:

```powershell
Copy-Item docs/performance/2026-12-09-build-drop-native/Cargo.lock.snapshot Cargo.lock
cargo fetch --locked
```

The lock remains untracked. Its SHA256 must be
`A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87`.
Restore portable VerySleepy0.91 as described by the stack CPU method and the
archived native-tools authority. Verify the installer, extraction tool and all11
x64 executable/DLL identities; no global installation or downloaded system symbols
are needed. Keep the tool licenses/source provenance from that authority.

Reproduce the frozen comparison with fresh output paths:

```powershell
$baseline='428c10583ef3fe01140a3bf063d929d47cde4ff8'
$candidate='6eeac4017fd4fd0fb45f14e338633b1c309c905a'
$build='target/phase-08-build-drop-native/builds/reproduction'
$profiler='target/phase-08-build-drop-native/tools/sleepy/app/sleepy.exe'
./scripts/build-phase8-build-drop.ps1 -Directory $build -DiagnosticBaseline $baseline -CandidateCommit $candidate
foreach($group in 'cpu','controls','diagnostics','native') {
  ./scripts/capture-phase8-build-drop.ps1 -BuildDirectory $build `
    -Directory ('target/phase-08-build-drop-native/captures/reproduction-'+$group) `
    -DiagnosticBaseline $baseline -CandidateCommit $candidate -Group $group -Profiler $profiler
}
```

The comparison has48 ordinary CPU captures (three ABBA cycles per size/route;
parse16, constructor32; warmup1),14 controls (parse16),36 resource captures and8
native profiles. The original four diagnosis profiles are separate and precede
candidate selection. To collect diagnosis, build `-Variants baseline -Kinds native`
to its own fresh build directory, then capture `-Group diagnosis`. A failure stops
the group and preserves its catalog and every available artifact. Resume into a
fresh suffix cohort with `-StartSequence N`. The entry point checks1..schedule.Count
before touching output paths or the lease. Never replace an earlier attempt.

Only `consumer-kernel` and release debug1 are enabled in the native executable.
Fresh source archives share the same physical source/cache paths within a build
phase. Manifest/package/executable paths, exact features/profile, compiler/Cargo,
lock, source Git bytes, binary/PDB hashes and PE/PDB GUID+age are checked.

The NATIVE,1 protocol binds run ID, process, source length/FNV, options36254,
raw-event/end counts, event digest, tree digest and batch size. READY/GO precedes
one tagged batch; END captures CPU immediately; PROOF/ACK and DONE follow. Build
consumes predecoded event vectors and retains every built tree through END/ACK.
Drop owns and proves complete trees before READY and destroys their last owners
inside the tag. Source preparation, event decoding, fingerprints and batch-vector
storage destruction remain outside the work. Batches are build16/drop64 at1MB,
build1/drop4 at10MB; native batch totals are compared only to matching batches.

The sampler attaches before GO with an untagged1-second attach interval. Require
3seconds,100 samples,0.2 tagged seconds, at most5% unresolved application residence,
and loaded application addresses within the recorded module bounds. All11 tool
identities, sampler exit, ZIP/extracted parts and target/sampler lifetimes must
agree. The child/sampler deadline is90seconds, peak working set1.5GB, cleanup grace
5seconds. Failed startup has no invented PID/lifetime; preflight rejection records
the scheduled work, error and available manifest snapshot.

QPC sample weights describe stack residence, not exclusive CPU. Heap/growth/copy
names are overlapping heuristics; exported Windows symbol names are not proof of
the implementation that executed. General parse acceptance uses feature-free
ordinary process CPU plus nine independent semantic/allocation/retained budgets.
Native CPU/wall/weights are diagnostic. Publish all increases, even for a rejected
candidate, and restore rejected production runtime exactly.

Canonical replay first checks exact raw membership and hashes against an independent
script policy. It then reconstructs source/build/controller identities, original
collector bytes, all attempt outcomes and serial phase/sequence order, wire/CPU
envelopes, cross-group event/tree proofs and native samples. It verifies result,
sample and stack sidecars against the raw inputs and rebuilds every table/verdict.
Public evidence keeps raw wire/counters/process/sampler/ZIP/extracted samples,
environment, build logs/metadata and hash/GUID certificates. Executables, PDB files,
portable profiler binaries and its temporary cache are omitted; the replay checks
their pinned certificates and cannot independently reconstruct PDB contents from
those certificates. Exact Rust semantic/ownership tests complement fingerprints.

```powershell
./docs/performance/2026-12-09-build-drop-native/audit-evidence.ps1
```

Historical archives remain independent byte authorities. Only derived current-tool
certificates are repinned when a shared checker changes.

Final review hardening: collection and failed-verification replay use the same
ordered native validation, including ZIP membership and the exact original error.
Every attempt contributes its UTC catalog admission and pending sequence, even
without a child. New cohorts resume the first uninterpreted occurrence; excluded
completed work still advances actual order within its cohort. Known launched
lifetimes must close before the next catalog admission. An incomplete lifetime
blocks serial certification and publication until separate cleanup proof is
available; its raw record remains retained. See [the review record](phase-08-build-drop-native-review.md).

Deferred follow-up: the native comparison model now matches real results without
an invented source_digest property. Exact fixture length/digest/options remain
mandatory in the wire reader. The ordinary collector's unreachable never-stage
branch is removed; supported parse/constructor/growth routes use one READY/END/
PROOF window. Original raw bytes, sidecars, numeric tables and verdict are unchanged.
