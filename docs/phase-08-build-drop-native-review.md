# Native build/drop final review

One fresh read-only reviewer (gpt-6.2-astra/high) reviewed base
5b73927f3ccd1235e023cae3b8c56f84df50aa4c through
b32f3d69424d4b16b1cab900ef0915ff37268916. All findings and both declined items
were graded before changes: no Critical, two Important and two Minor. There is
one Important fix pass and no re-review.

1. **Important — native post-completion failure replay.** Valid wire plus failing
   native coverage reproduced the original defect: the wire-only callback reported
   that the failed verification was no longer reproducible. Collection and replay
   now share ordered wire/native/ZIP-part validation. Native verification failure
   must reproduce the exact original reason. Five coverage/parts/reason cases pass,
   including both extraction and read-only ZIP membership checks.
2. **Important — all-attempt sequence and lifetime history.** An initial attempt
   at sequence48 could previously precede a complete run from1 without affecting
   the interpreted sequence. The regression observed that acceptance before the
   fix. Every attempt now has a frozen phase/cohort/sequence and UTC catalog time,
   including prelaunch rejection, uncreated child, failed and excluded work.
   New cohorts resume the first uninterpreted occurrence; within a cohort every
   completed occurrence advances actual work order. Interpreted coverage remains
   independently contiguous. Known launched lifetimes must close and precede the
   next catalog admission. Fourteen skip/retry/exclusion/timestamp/overlap/partial
   lifetime cases pass.

These changes affect validation/recovery after measurement. All110 original
captures succeeded, so their925 raw files,354 paired deltas,132 increases, nine
passing resource pairs and rejection verdict are unchanged. The candidate remains
restored to the native instrumentation baseline. Numeric tables are not retuned.

Deferred Minor findings:

- M1: the native comparison's source_digest property is absent from real result
  objects and compares as empty. Exact source length/digest are independently
  enforced in the wire parser; the model/property can be aligned later.
- M2: the ordinary collector retains an unreachable never-stage protocol branch.
  Removing it would improve maintenance clarity.

The reviewer declined final-head CI/attestation/cleanup because those follow this
review in the delivery sequence, and independent PDB reconstruction because it is
outside the documented certificate contract. Both are explicitly ruled on in the
ledger below. Delivery proof is attached to the PR after final-head CI, with no
post-proof source commit.

## Execution ledger

# SDD ledger — plan: docs/superpowers/plans/2026-12-09-build-drop-native.md

Ruling: Continue inline on a stacked branch from PR47; persistent opt-out of questionnaires/worktree menus applies — no merge is authorized for this slice — cost: dependency on the unmerged PR47 stack.
Ruling: Native tags cover production builder consumption or last-owner AST destruction; preparation/proof/container cleanup remain outside — cost: prepared-input caches and batch wrappers differ from streaming parse, so ordinary CPU alone governs acceptance.
Ruling: Use bounded prebuilt batches to obtain drop stack coverage, retaining the 1.5GB guard and3-second sampler — cost: larger prepared working sets; do not treat native residence as exclusive CPU.
Ruling: Native PowerShell supplies ledger/test guards on Windows and one fresh strongest final reviewer checks the branch — cost: no independent per-task implementation review.
Task1: complete; guard/events tests RED missing helpers → GREEN, including swapped90/180 and unknown revisions. Consumer protocol27 + artifact23 + acceptance15 + recovery26 models pass. Canonical old consumer replay stays158/158/960, rejected,164 increases;1152 raw bytes unchanged. Constructor32 prose corrected to existing frozen schedule.
Task2 instrumentation: production batch ownership test RED missing functions → GREEN;14 protocol +10 artifact + build/drop route/producer cases pass. Portable sampler and11 x64 DLL/exe pins verified. Prior stack/growth/secondpass/consumer audits preserve original verdicts and raw bytes. Native attach wait1s is untagged; work results live through END/ACK.
Task2: complete; D428c105 four native profiles pass3sec/100 samples/.2 tagged/5% app unresolved and1.5GB peak. All app unresolved0. Candidate chosen only now: reuse root child capacity for bounded iterative snapshot destruction, recursive fallback when no spare slots. Prospective106 comparison schedule committed before implementation.
Ruling: Interpret project drop-glue samples through matched PDBs; Windows heap/copy/export names remain heuristics — no Unicode-case or exclusive CPU conclusion — cost: allocator-internal attribution remains approximate.
Task3: candidate E6eeac4017fd4fd0fb45f14e338633b1c309c905a frozen. Deep/spare-slot/fallback unit RED missing helper → GREEN; request-profiling Markdown suite and allocation-free/full-release test pass; native ownership test and combined-feature Clippy pass. Comparison106 in progress with no failure so far. New replay cohort model26 and native comparison/chronology14 RED missing APIs → GREEN; native coverage/PDB/PID/module/attach/lifetime/tag9 pass.
Ruling: Public native archive retains hashes and PE/PDB GUID+age certificates, excluding producer executables/PDBs and profiler caches — matches the prior archive contract and avoids binary redistribution — cost: replay cannot independently reconstruct PDB contents from those certificates.
Task3 CPU gate:48 ordinary captures complete. Parse CPU change +0.7874016%/+2.8877888%, one favorable cycle at each size. Constructor -0.9259259%/0%, two/one favorable cycles. Candidate rejected by fixed CPU gate; finish all native captures before exact runtime restoration. No gate tuning or second candidate.
Task3: all106 comparison and4 diagnosis captures completed, no failures/retries/exclusions. Restore rejected syntax.rs and candidate-only tests exactly to D428c105; candidate source/tests remain at E6eeac401 for reproduction.
Task3 evidence:925 immutable raw files/110 valid/12 native, no failed/retried/excluded captures. All9 resource budgets pass.354 paired deltas,132 increases retained. Replay initially exposed an overbroad policy-hash replacement touching a separate tool authority; policy-only updater regression4 RED missing helper → GREEN, raw bytes unchanged. Workspace tests/Clippy, consumer-kernel tests/Clippy all pass.
Pre-review full verification: workspace373 tests/38 executables and Clippy pass; consumer-kernel126 tests/20 executables and Clippy pass; native models/tags/protocol/artifact/start/comparison/cohort/coverage/pins all pass; new raw/table/verdict regressions12 and canonical110/12/132 pass. Old stack75/74/8, growth204/106/8, secondpass168/167/18 and consumer158/960 audits preserve all original raw bytes/verdicts. Runtime crates/vendor diff against D is empty.
Final review b32f3d6: grade BEFORE fixes — I1 Important: completed native child plus failing native verification is not reproduced by wire-only callback; I2 Important: failed/rejected/excluded cross-cohort occurrences and incomplete lifetimes can evade ordering. M1 Minor (defer): source_digest comparison is redundant/empty on real native results, while exact wire source verification protects identity. M2 Minor (defer): unreachable never-stage ordinary protocol branch is maintenance clutter. No Critical. One fix pass; no re-review.
Final: minor (deferred): M1 native comparison model has source_digest although real native results omit it; source identity remains independently checked by the wire verifier.
Final: minor (deferred): M2 unreachable never-stage branch in ordinary collector can be removed for maintenance clarity.
Final: Ruling: Require closed creation/exit lifetimes for launched attempts; permit PID0/creation0 prelaunch/start failures only with ordered catalog timestamps — incomplete child lifetime cannot certify serial execution — cost: a future ambiguous failure blocks publication until a separate cleanup proof is available, while all raw files remain retained.
Final: Ruling: Final-head CI, external attestation and cleanup remain after this review/fix pass as planned — no delivery claim before those checks — cost: integration or hosted-runner failures can still delay completion.
Final: Ruling: Do not reconstruct PDB bytes beyond the documented pinned hash/GUID certificate contract — production PDB was checked during collection and samples remain raw — cost: independent offline PDB reconstruction remains unavailable.
Final: fixed I1 — phase8-build-drop-review native-failure observed wire-only RED → GREEN;5 exact-reason/native-parts cases, shared collection/replay stages.
Final: fixed I2 — phase8-build-drop-review history observed accepted initial-skip RED → GREEN;14 all-attempt pending-sequence/catalog/lifetime/exclusion cases.
Task3: complete implementation and one fix pass. Final workspace373 tests/Clippy/fmt and consumer-kernel126 tests/Clippy pass; all native protocol/artifact/start/comparison/cohort/coverage/pins/review/raw/table/verdict tests pass, canonical110/12/132 stays unchanged. Two Minor findings deferred, two declined items explicitly ruled on. No re-review. Delivery requires final-head six CI jobs/24 steps and external proof before own-only cleanup.
