# Phase8 bounded growth/copy — final review record

Reviewed range: 07962559ade1c28fe1027c80a16e6ed9f266f57a..8cfdc3feb366539922dc228db54bf71f8e2dcece. One fresh gpt-6.2-astra/high read-only review; all findings and declined judgments graded before one Important TDD/full-suite fix pass; no re-review.

Critical: none. Four Important findings accepted and fixed. Two new Minors deferred, plus two PR42 carryovers.

The reviewer independently verified1576 raw hashes,346 paired metrics/133 increases, the actual prescribed order of106 interpreted process lifetimes, empty crate/vendor diff, and the prior clone-adapter heuristic example (0.002016–0.002049seconds across four parse profiles).

## Important corrections

| Finding | Verified correction |
|---|---|
| Native fresh preflight lacks ancestry/lock | native-identity6cases RED→GREEN; exact root and manifest lockA05 plus runtime→build→collector ancestry before output/launch. |
| Builder/direct workers bypass wrapper lease | isolation7cases RED→GREEN with independent PowerShell invocations; shared exclusive lease, validated borrowed handle and ownership-aware release. One GitHub-style exit-status case RED→GREEN prevents expected native failures leaking into passing CI tests. |
| Non-overlap check loses actual ABBA order | lifetimes5cases RED→GREEN reject swapped non-overlapping rows; audit assembles prescribed group/sequence order before checking intervals. Archived106 already satisfy it. |
| Test writers trust linked scratch ancestors | actual test-entrypoint2cases RED→GREEN for both fixture writers; fresh-owned ancestor guard before first write. |

Fix-pass verification:109 new protocol/resource/schema/isolation/archive models; new canonical audit; workspace/all-featureMarkdown/vendor78 and normal/all-featureClippy; format all GREEN. Six additional historical canonical audits and previous stack canonical audit passed. All original raw/source/environment/process records remain byte-identical. Only current-tool certificates were repinned. No recapture was required; the data already meet the stronger ancestry/lock/order rules. Root lockA05 and237 original sibling roots are preserved.

The final exact-head push+PR Windows/macOS/Ubuntu6-job/24-new-step attestation and guarded own-scratch cleanup are recorded in the Draft PR body, without a post-proof source commit.

## Rulings and costs

- Ruling: Continue existing checkout/inline and one final strongest review/Draft above43 — standing user workflow — cost if wrong: no worktree isolation or per-task independent review.
- Ruling: Experiment with segmented backing above16384actual slots/15inline tails; preserve logical capacity and fall back once to contiguous storage — old copy stacks dominate and density preallocation violates sparse bounds — cost if wrong: index indirection and fallback cumulative allocation can offset savings; fixed gates reject it.
- Ruling: Keep original growth fields as logical growth/base-relocation upper bounds and final capacity bytes, with independent allocator evidence — existing requested_capacity_bytes stores latestcap*48 — cost if wrong: coarse relocation is not physical copied bytes or per-function CPU.
- Ruling: Use fixed106workload schedule, separate profiling/counters and ordinary CPU, no threshold tuning after results — avoids pooling/selecting favorable attempts — cost if wrong: more processes and an operational rather than statistical conclusion.
- Ruling: Actual additional descriptor storage is400bytes on64bit, combined3984bytes with Children3584 — measured layout includes bool/alignment beyond initial416byte sketch — cost if wrong: stack budget could exceed4096; feature-on actual-type test enforces sum.
- Ruling: Keep output-test links and files until guarded plan cleanup — preserves every task-owned attempt while avoiding routine recursive deletes — cost if wrong: temporary disk usage.
- Ruling: Use PowerShell-native test/ledger and review-package equivalents because bundled skill scripts require unavailable Bash — preserve base ancestry, exact diff and retained command results — cost if wrong: weaker wrapper automation, mitigated by explicit guards.
- Ruling: Exclude the complete first98-process round after orchestrator accidentally overlapped CPU/control processes — preserve all raw outcomes and reason, rerun unchanged98 then native8 sequentially with an exclusive wrapper lease and audit target-lifetime overlap checks — cost if wrong: extra runtime/disk; no favorable selection or pooling.
- Ruling: Reuse byte-identified schema2 binaries built at candidateb462 under a descendant collector commit — require runtime→build-controller→collector Git ancestry and record both identities — cost if wrong: stale producers; frozen source/artifact/executable hashes and original collector pins remain mandatory.
- Ruling: Reject and restore all segmented-node runtime changes after both parse gates fail (−5.1852%/−11.4167%,0/3 wins), despite constructor/resource improvements — full parse is the acceptance target — cost if wrong: forego17–23% isolated constructor savings; one fixed experiment avoids threshold fishing.
- Ruling: Keep native category changes qualitative and identify index_mut as the new observed hot leaf, not exclusive bounds/cache CPU — independent ordinary CPU gates decide rejection — cost if wrong: exact per-instruction cause remains unresolved.
- Ruling: Normalize all comparison rows to a fixed nine-column publication schema after real canonical audit caught mixed producer property order — keep raw and values unchanged, reject missing/extra fields — cost if wrong: table formatting could hide schema drift; RED→GREEN three-case test plus canonical covers it.
- Final: Ruling: Do not judge future production maintenance of rejected segmented store as shipped runtime — its index/ownership/fallback evidence was reviewed, but final crate/vendor trees equalBASE — cost if wrong: a future revival needs a new maintenance review.
- Final: Ruling: Treat final-head6job/24step external CI as remaining delivery work after the read-only review — reviewer checked workflow additions and cannot attest future commits — cost if wrong: local evidence alone cannot establish remote final-head success; explicitly verify before completion.

## Deferred minors

- Final: minor (deferred): Older PR42 regression-fixture scratch cleanup remains carried forward.
- Final: minor (deferred): Older PR42 raw_files display-count clarity remains carried forward.
- Final: minor (deferred): StartSequence above group length currently permits a successful zero-work wrapper run; narrow input validation remains deferred.
- Final: minor (deferred): Multiple failed launches with pid/creation0/0 collide in lifetime uniqueness despite distinct run IDs; no failed launches in this archive.
