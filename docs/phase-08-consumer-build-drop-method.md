# Reproduce direct consumer/build/drop evidence

Requires Windows64, PowerShell7.3+, the pinned untracked root Cargo.lock and the
existing offline Cargo cache. Fresh clones must obtain the exact lock snapshot
and prepare dependencies online before using `--offline --locked`; do not
regenerate the lock or substitute another dependency resolution. See the archived
Cargo.lock.snapshot and environment.json. Controllers require a clean tracked
checkout and full source SHAs. The owned root is target/phase-08-consumer-build-drop;
all output subdirectories must be fresh and have unlinked ancestors. Collectors
share the existing exclusive repository capture lease. They retain failed starts,
partial output and post-completion verification failures with catalog status.

```powershell
$baseline='5633f097317d0b7155ffd88d0ad8a96b1c49f1d6'
$candidate='a0410a31c4a66db6b51a0c90c640239965c6a5ed'
./scripts/build-phase8-consumer.ps1 -Directory target/phase-08-consumer-build-drop/reproduce-build -DiagnosticBaseline $baseline -CandidateCommit $candidate
./scripts/capture-phase8-consumer.ps1 -BuildDirectory target/phase-08-consumer-build-drop/reproduce-build -Directory target/phase-08-consumer-build-drop/reproduce-cpu -DiagnosticBaseline $baseline -CandidateCommit $candidate -Group cpu
./scripts/capture-phase8-consumer.ps1 -BuildDirectory target/phase-08-consumer-build-drop/reproduce-build -Directory target/phase-08-consumer-build-drop/reproduce-stages -DiagnosticBaseline $baseline -CandidateCommit $candidate -Group stages
```

Use groups `controls` and `diagnostics` for the14 controls and36 resource captures.
For baseline diagnosis build `-Variants baseline -Kinds consumer` and capture
`-Group diagnosis`; it is a separate12-process cohort, not part of the comparison.
A failure stops the group immediately. Keep the directory; resume to a fresh
suffix directory using `-StartSequence N` for the actual failed occurrence.
StartSequence rejects zero, negative and count+1. A completed prefix stays in the
catalog. Archive replay checks full interpreted sequence coverage, duplicate IDs,
real lifetime uniqueness, serial process lifetimes and every source/tool pin.

The consumer protocol begins with CONSUMER,1 and a canonical run ID, PID, fixture,
route, iterations, source byte count/digest, options36254, raw event/end counts and
event/tree digests. For each numbered iteration READY/GO precedes the work;
END/ACK precedes the per-tree PROOF. DONE terminates the process. The parent
records user/kernel100ns CPU counters and monotonic observer ticks at both
boundaries, updates live peak memory, and sums only disjoint matching windows.
There is one prepared event vector and one owned tree at a time. The whole-process
90-second deadline (initial diagnosis180),1.5GB observed peak and5-second shutdown
guards apply. Source prep, event decoding, fingerprints and build-tree destruction
are outside build CPU. Drop preparation and input buffers remain outside drop CPU.

The example's Instant measures work wall only. Observer wall includes handshake
latency; process CPU includes protocol overhead and Windows counter quantization.
User/kernel CPU may be zero in an individual window and is never fabricated from
wall time. CPU sums are phase observations, not instruction-level exclusive
attribution and not values to subtract from another producer's full parse CPU.

The canonical audit reads only the archived raw wire/CPU/process/build/tool
certificates and reconstructs tables and the gate verdict. It validates raw
membership and hashes before parsing; source bytes are reconstructed with Git,
not assumed from the current checkout. Numeric consistency fingerprints do not
replace exact Rust semantic/range/fallback tests. Historical experiments remain
separate immutable authorities.
Metric scope: collector_elapsed_ns on consumer stage rows is the sum of the matched observer windows; on ordinary CPU/resource rows it is the whole collector elapsed duration inherited from PAYLOAD. Comparisons stay within the same producer/route; these columns are not pooled or subtracted across routes.
Final reader hardening: the first READY to last END span includes all preparation gaps and must fit process/collector envelopes. Every known workload lifetime, including failed/excluded attempts, is checked in frozen phase/cohort/sequence order. Preflight rejection is an explicit rejected row with prelaunch.json, original error and available manifest snapshot in a fresh directory; it has no invented child outcome. Artifact validation requires the frozen build context and binds package/src paths to --manifest-path and the executable to --target-dir.
Deferred validation completed: constructor uses32 iterations (parse/stages/controls16), matching the original schedules. Raw-event option/count/end/digest proofs now normalize and compare across diagnosis, ordinary CPU, stages and controls. The90/180-second consumer deadline is bound to the captured controller revision by reading its pinned Git collector source and requiring the declared/enforced deadline constants to agree.
