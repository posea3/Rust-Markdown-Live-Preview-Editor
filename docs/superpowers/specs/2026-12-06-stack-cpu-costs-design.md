# Phase8 native stack CPU and parse regression design

Continue above DraftPR42/head057ca429330ead690cbc0bb4fd21f1faafda8a62. Keep the
existing checkout/inline implementation, one fresh strongest final reviewer,
one Important/Critical TDD/full-suite pass, defer new Minors, Draft above42/no
merge, six final-head push+PR jobs/all24newsteps externally attested, exhaustive
rulings/costs before guarded own cleanup. Own target/phase-08-stack-cpu-costs.
Preserve all prior raw/source/environment evidence and rootlock
A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87.

First document fresh-clone preparation: verify the archived lock snapshot,
copy it only when root Cargo.lock is absent using exclusive creation, verify
an existing lock without overwriting it, then cargo fetch --locked to populate
the cache before offline builds. Scratch boundaries use Ordinal on non-Windows
and OrdinalIgnoreCase on Windows; test the actual differently cased TARGET
sibling and preserve links/ownership/failure behavior.

The host has WPR but no elevated token or WPT analysis tools. First verify a
target-process native sampling tool and Rust PDB symbol resolution in owned
scratch. Prefer existing tools, otherwise extract an official portable tool
locally; no product packages/unsafe/defaultSIMD/release configuration/system
settings changes. Profile only the controlled benchmark PID; never stop another
recording or publish unrelated process data. Diagnostic symbol builds use
opt3 plus separate line/PDB debug emission and are not normal latency evidence.
Profiler binaries stay out of Git; pin official source/download/version/hash.

Use f0d77895f7180d4babab8b58004e70ea565a90c8 as the pre-PR42 runtime and
5fc1d2781f4ec4de957caa97497dd0b3caba33d8 as the PR42 runtime. Their existing
owned_payload_profile harness/fixture bytes already agree. Build frozen Git
source archives with identical compiler/features/lock recipes; normal CPU has
no work/allocator/growth features, constructor CPU only its dedicated feature,
allocation and native stack producers remain separate. Every overlay/tool/source
pin and all failed/rejected attempts are retained. Never relabel a frozen
binary as a different source or pool historical single batches with new data.

Before each formal experiment commit the exact schedule/gates. Initial CPU
reproduction uses three ABBA cycles (A=pre42,B=PR42) for each1MB/10MB parse,
16iterations/1warmup:24processes. Native stack captures separately cover1MB/10MB
parse and constructor/growth workloads; verify PID, target module/PDB identity,
symbol resolution and sampled coverage before treating a stack as evidence.
Sampling perturbs execution and its weights are not exact exclusive CPU/copy
bytes. Parent process user/kernel, work wall, collector elapsed and peak remain
separate. Preserve every positive delta and unresolved stack.

Only optimize after stack/controlled comparisons identify a mechanism. Candidate
must preserve public normal/const/value/ownership APIs, Rust1.90, PS7.3/.NET7+,
64bit Node48/Metadata88/OpenNode56, scratch<=4096, the vendor capacity ladder,
PR42 allocation improvements and source/syntax proofs. No density guesses or
new public sharing/arena API. For a CPU candidate compare PR42 versus candidate
with the same three ABBA cycles per1MB/10MB (24processes). Require at least3%
median paired-batch CPU reduction on both targets with at least2/3cycles
favoring the candidate; otherwise retain the experiment as rejected. This is
an operational gate, not a statistical/whole-editor speedup claim. Nine fixture
allocation requests/bytes and retained public-String/metadata/child backing must
not exceed PR42; nonempty ownership and all syntax proofs stay exact. Report
all user/kernel/total CPU, wall, elapsed and peak increases even if accepted.

Publish immutable task-only raw stacks, original profiles where safely scoped,
all attempts and source/feature/recipe/lock/tool/PDB identities, independently
pinned canonical inventories, complete numeric comparisons and causal limits.
Document whether the historical1MB/10MB increases reproduce; do not attribute
noise/binary-layout/system variance to a function merely because a sample is
near it. Four new cross-platform CI steps: Stack CPU protocol regressions /
Stack CPU acceptance models / Stack CPU archive regressions / Stack CPU
canonical evidence audit. Historical protocols1–5/native6 and prior evidence
keep their meanings; only current-tool/derived certificates may regenerate.
