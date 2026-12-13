# Child Vec storage and leaf payload profiling

Close PR49's deferred native-hot.csv ambiguity by adding exact scheduled sequence
and build kind to every generated hot row. Preserve all original raw bytes,
numeric weights, other tables and the rejection verdict; test order-independent
profile identity against the real archive.

Measure production child storage and leaf payload construction more precisely.
Use shape-separated child inline/spill/growth/deep-push and empty/single/multiple/
spilled finish allocator scopes. Separately measure leaf String ownership and
metadata backing; subtract these disjoint subscopes from the enclosing leaf
measurement for exclusive residual accounting. Report frames/tag/other/total as
well. Exact counts come from an independent event-depth/child-shape walk, not the
reported counters. Existing assembly profiles remain compatible.

Native labels distinguish child Vec allocation from transfer and leaf String
conversion from metadata backing. New labels and allocator counters are separate
opt-in features; default builds have no added diagnostic work. Labelled versus
unlabelled native controls quantify perturbation. QPC residence is diagnostic,
never exclusive CPU; heap/copy symbol classifications remain heuristics. Keep
all residual/unknown weight and bind nearest project frames below the build tag.

Reuse the bounded production native batch protocol, adding metadata-dense build8
beside mixed1MB build16 and mixed10MB build1. Prepare events/default proof/warmup
outside READY, retain results through END/ACK and destroy outside the work tag.
Require3seconds/100 samples/0.2 tagged seconds/<=5% unresolved application weight,
1-second attach,90-second deadline,1.5GB observed peak and5-second cleanup.
Validate original source/controller/tool/recipe/exact Cargo command/artifact/
module/PDB GUID+age and portable VerySleepy0.91 eleven-file authority. Use pinned
Rust/Cargo1.90 Windows64, PowerShell7.3+, untracked lockSHA
A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87.

First freeze instrumentation baseline D, then collect6 native control/labelled
diagnoses (three fixtures) and9 dedicated allocator fixtures:15 intended runs.
Only afterward select ONE source-level candidate and freeze a prospective122-run
comparison BEFORE its code:48 feature-free ordinary CPU (3 ABBA cycles,parse16/
constructor32,warmup1),14 parse16 controls,36 existing resources,18 detailed
requests and6 labelled native profiles, in that order. Keep every calibration,
failure/rejection/exclusion/retry if any, exact original errors, explicit reasons,
pending sequence and all known closed target/sampler lifetimes. No hidden retries,
pooling, threshold changes or second candidate.

Accept only >=3% median paired ordinary parse CPU reduction at BOTH1MB/10MB and
>=2/3 favorable cycles each; constructor median nonregression and>=2/3 wins;
all9 independent semantic/source/allocation/retained/storage budgets nonincreasing.
Detailed allocator/native metrics cannot override these gates. Preserve public
slice and metadata APIs, owned public Strings/clone semantics, values/ranges/
Debug/fallbacks and deep/wide correctness. Add no unsafe storage or dependencies.
Restore a rejected candidate runtime/test exactly to D and retain its Git source.

Work inline on codex/phase-08-child-payload from merged PR49 main c1b6f693;
no new merge is authorized. Own only target/phase-08-child-payload and preserve
its recorded siblings/lock. Public evidence retains hashes/GUID certificates
instead of executable/PDB/cache contents; offline reconstruction is unavailable.
Canonical replay binds raw inventory first, preserves every metric/increase and
checks new hot-row kind/sequence. Add four named cross-platform CI checks.
One fresh strongest read-only final reviewer; grade every finding/declined item
before one Important/Critical RED→GREEN fix pass; defer new Minors. Commit/push/
Draft PR and six exact-head jobs/24 new-step successes precede external proof and
guarded own-only cleanup. Do not claim integrated editor or Phase9 completion.
