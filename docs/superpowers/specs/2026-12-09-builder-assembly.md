# Builder assembly CPU and allocation profiling

Close PR48's two deferred maintenance findings: remove the invented source_digest
comparison/model property while keeping exact fixture source verification in the
native wire reader; remove the unreachable never-stage ordinary collector branch.
Preserve all historical raw bytes, tables and verdicts.

Profile the production event-to-tree builder's node/tag and leaf metadata creation,
shallow child pushes, deep child pushes, child Vec finalization and open-frame
growth. Two independent opt-in features supply (a) non-inlined symbol boundaries
for matched-PDB native sampling, and (b) disjoint allocator request scopes over
the same production implementation. No timers/counters/labels in default builds.
Native sampling and allocator diagnostics must never be combined for CPU claims.

Native features: consumer-kernel for control; builder-stack-labels plus
consumer-kernel for labelled builds; release debug1. Reuse consumer_native's
production build tag, batch16 at1MB/batch1 at10MB. All preparation, fingerprints,
result destruction and batch-container cleanup remain outside the tag. Preserve
3seconds/100 samples/0.2 tagged seconds/5% unresolved application residence,
1-second attach interval,90-second child deadline,1.5GB peak and5-second cleanup.
Verify the existing portable VerySleepy0.91 eleven-file authority and PE/PDB
GUID+age/module bounds. QPC weights are stack residence, never exclusive CPU.

The nearest labelled project ancestor partitions each tagged stack into metadata
backing, tag-node creation, leaf-node creation, child push, child finish, or other.
These buckets are disjoint sampled attribution, not per-component CPU timers.
The unlabelled/labelled diagnosis pair documents symbol-boundary perturbation.
System heap/growth/copy names remain overlapping heuristics.

builder-assembly-profiling enables consumer-kernel and stats_alloc only. A separate
builder_requests producer installs its global counter, predecodes input outside
READY, builds once, retains the result through END/ACK and proves the entire tree
against default parsing. Report exact fixed-order request/deallocation/reallocation
and byte counts for frames, tag payload, leaf payload, shallow/deep child push,
child finish, other and total. Disjoint scopes must reconcile exactly to total;
operation counts and source/options/event/tree identities are bounded and verified.
Prepared-input ownership releases are not a retained-tree census. Use the existing
nine-fixture independent allocation/retained-backing checks for that gate.

Diagnosis BEFORE choosing one candidate:4 native captures (control/labelled at
each size) plus9 labelled allocation captures, total13. Then freeze the candidate
and prospective comparison BEFORE runtime changes:48 ordinary CPU captures
(3 ABBA cycles, parse16/constructor32, warmup1),14 controls (parse16),36 existing
resources,18 builder-request captures and4 labelled native profiles, total120.
Order CPU,controls,resources,builder requests,native. No pooling diagnosis into
comparison, threshold tuning, second candidate or hidden failed/excluded attempts.

Accept only >=3% median paired ordinary parse CPU reduction at BOTH1MB/10MB and
>=2/3 favorable cycles each; constructor median nonregression and>=2/3 wins.
All nine semantic/source and independent allocation/retained/storage budgets must
be nonincreasing. Builder scope metrics/native weights are diagnostic and do not
override ordinary CPU. Restore a rejected runtime exactly, retaining its Git
source and every increase for reproduction.

Windows64, PowerShell>=7.3, pinned Rust/Cargo1.90 recipe, untracked lockSHA
A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87,
offline cached builds and exclusive capture lease apply. Work inline on a stacked
codex branch from PR48; no merge is authorized. Own only
target/phase-08-builder-assembly; protect its recorded original siblings/lock.
Replay all raw/build/source/controller/tool/sample identities, exact failure
reasons, all-attempt sequence/catalog/closed lifetime history and sidecars. Public
evidence keeps binary/PDB hashes and GUID certificates, not their contents.

One fresh strongest read-only final reviewer, grade every finding and declined
item before one Important/Critical RED→GREEN fix pass; defer new Minor findings.
Deliver a stacked Draft PR, six exact-head CI jobs and24 new-step successes;
publish external proof BEFORE guarded own-only cleanup. No post-proof source
commit. This slice does not complete integrated editor/Phase9 acceptance.
