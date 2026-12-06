# Phase 8 — native growth/copy CPU investigation (in progress)

This follows the proposed, unmerged PR #42 allocation changes. The clone/cache
instructions and platform-specific target-directory case check are implemented.
Native continuation, a measured optimization candidate, final evidence publication,
review and a new Draft PR/CI proof remain unfinished. Two automatic execution
approval reviews timed out before the continuation command started. The user
explicitly approved continuation on2026-12-07; it is being resumed. No runtime
optimization or CPU speedup is claimed here. Native continuation completed all
seven remaining profiles after approval, and the full eight profiles passed the
fixed coverage gates with zero unresolved application-frame weight.

## Ordinary CPU reproduction

Frozen Git archives: pre42 `f0d77895f7180d4babab8b58004e70ea565a90c8`
and PR42 `5fc1d2781f4ec4de957caa97497dd0b3caba33d8`. Controller/build
recipe: `36af3fd3fff30e537bb84294818555aa1d94d328`. Both variants used the
same physical source/build paths, Rust1.90 release opt3, debug0, no default
or diagnostic features, and the original counter-free `owned_payload_profile`.
The root lock remains SHA256
`A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87`.

The committed schedule ran three ABBA cycles for each fixture, 16 parses and
one warmup per process: all 24 processes completed. Each cycle below averages
its two A and two B batch CPU observations. These are process user+kernel CPU
times, separate from work wall and collector elapsed time.

| Fixture | Cycle | pre42 batch CPU ms | PR42 batch CPU ms | Change |
|---|---:|---:|---:|---:|
| 1MB | 1 | 968.7500 | 984.3750 | +1.61% |
| 1MB | 2 | 992.1875 | 984.3750 | −0.79% |
| 1MB | 3 | 976.5625 | 968.7500 | −0.80% |
| 10MB | 1 | 9445.3125 | 9367.1875 | −0.83% |
| 10MB | 2 | 9898.4375 | 9460.9375 | −4.42% |
| 10MB | 3 | 9304.6875 | 9492.1875 | +2.02% |

Across the six observations per variant, the 1MB means are both979.1667ms;
10MB means are9549.4792ms pre42 and9440.1042ms PR42. The previous individual
batch increases did not reproduce as a consistent increase. This does not
establish equivalence, statistical significance, a cause for historical variation,
or a whole-editor improvement. Median paired-cycle reductions of0.79%/0.83%
do not meet this task's3%-on-both-fixtures optimization gate.

`target/phase-08-stack-cpu-costs/reproduction` retains the exact schedule,
catalog, capture/process metadata, stdout/stderr, READY/END CPU samples and
derived results. The derived36 metric comparisons include all ten positive
deltas across user/kernel/total CPU, work wall, collector elapsed and peak
working set. They must be published with the final archive; this working note
does not substitute for that audit.

## Native sampling and limits

The official [VerySleepy0.91 CLI](https://github.com/VerySleepy/verysleepy/wiki/Command-Line-Usage)
was extracted into owned scratch and attached only to controlled child PIDs.
Separate opt3/debug1 tagged examples retain matching PE CodeView/PDB MSF7
GUID+age, binary/PDB SHA256, process creation time and loaded module base/size.
The executable and PDB keep the original basename together for symbol lookup.
No executable or PDB is committed to Git.

One feasibility probe resolved Rust Vec growth frames. The first formal native
attempt sampled only the READY wait and failed an external readiness check;
its original profile and failed process outcome remain. The first retry completed
both target and profiler successfully with1439samples. Its original failed catalog
is preserved: the reader initially rejected a native zero-weight initial interval;
RED→GREEN tests corrected this and a recovery sidecar records postprocessing
without rerunning or replacing measured bytes.

That pre42 1MB parse profile has3.01081seconds of tagged stack residence,
zero unresolved application-frame weight,0.6881773seconds with a growth frame,
1.2050593seconds with a heap frame, and0.5189997seconds with a copy frame.
These inclusive categories overlap. The largest copy chain includes
`RtlMoveMemory → RtlReAllocateHeap → RawVec::finish_grow → Tree::append →
FirstPass::parse_block → Parser::new_ext`. It is a candidate investigation
site, **not evidence that PR42 caused a regression**. All eight native profiles
are now available in owned scratch; the final archive will publish every profile.

VerySleepy weights use QPC sampling intervals and describe sampled thread-stack
residence; they are not exact or exclusive CPU, moved bytes, or independent
samples with per-sample timestamps. Attaching and sampling perturb execution.
The ordinary CPU schedule ran separately from profiling/compilation. Public
Windows symbols and inline frames limit detailed allocator attribution. The
portable profiler may save its own per-user preferences/symbol cache; no system
power, affinity or kernel recording configuration was changed.

## Next execution

Continue the original native schedule at sequence2, retaining sequence1 and
both failed/postprocessing outcomes. Use64iterations, one warmup,3seconds of
sampling and the fixed gates: at least100samples,0.2tagged seconds, and at most
5% unresolved application-frame weight. After all eight valid profiles, select
only a stack-supported bounded candidate. Compare PR42/candidate with a fresh
24-process ABBA schedule and nine-fixture allocation/ownership checks; preserve
every rejected attempt. Runtime layouts, child scratch budget, vendor capacity
ladder and PR42 allocation/ownership gains remain binding.

New regression models currently pass:11stack,5PDB,25build recipe,10CPU
acceptance,11Unix/Windows case and6scratch ownership/boundary cases.
Final canonical archive, four new CI steps, one final review, Draft PR, exact-head
six-job CI proof and owned-scratch cleanup are still required.
