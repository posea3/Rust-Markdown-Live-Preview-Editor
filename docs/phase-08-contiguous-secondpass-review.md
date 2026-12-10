# Obsidian integration and second-pass review ledger

The external correctness objective received one independent pre-main
`gpt-6.2-astra/high` read-only review. Its four Important findings were graded
before one TDD/full-suite correction pass, then PR45 and integrated main passed
all required CI. No re-review was used. See obsidian-scanner-review.md.

The separate performance objective uses one final strongest independent review
before its Draft PR. Implementation was inline in the existing checkout.
Review findings and every declined-to-judge item must be graded before edits;
one Important/Critical TDD/full-suite pass is allowed; new Minors are deferred.
No second review, second performance candidate or threshold tuning.

## Rulings and costs before final review
Ruling: Review external fix against latest integrated main0bbddccc before accepting it; preserve original ff95f64 and rootlockA05 — user explicitly authorizes valid fixes to main — cost if wrong: a review error reaches main, so reproduce and gate merge on independent review/full CI.

Ruling: Use existing checkout and inline implementation; mandatory independent review for the external main-integration objective and one final fresh strongest review for the separate performance objective — established workflow and before-main skill requirement — cost if wrong: two reviews add time but keep main integration reviewed before subsequent work.

Main-review: Ruling: Preserve the caller precondition that syntax/document snapshots refer to the same document — unrelated same-revision/length inputs are outside valid use — cost if wrong: mismatched UTF-8 boundaries remain unprotected against invalid callers.

Main-review: Ruling: Do not grade synthetic protected boundaries splitting an ASCII delimiter as a current product regression — parser-produced spans do not split these delimiters — cost if wrong: custom malformed syntax requires a separate validation contract.

Main-review: Ruling: Keep pre-existing overlapping escaped delimiter/triple-bracket/attribute-separator/alias-only behavior outside this integration — no new compatibility commitment — cost if wrong: those grammar limitations remain.

Main-review: Ruling: Keep empty list-marker and broader Obsidian/multiline-highlight grammar outside this integration — prior behavior retained — cost if wrong: unsupported edge grammar remains unchanged.

Ruling: Restore the generic scanner protection contract and apply math guarding inside Obsidian only — external branch changed all third-party defaults without an opt-in — cost if wrong: Obsidian owns an extra filter while custom scanners remain responsible for math decisions.

Ruling: Prepare the independent capture fixes while integrated-main CI runs, after verifying its tree exactly equals the six-job-tested correctness head — main integration is complete and no performance capture/final delivery proceeds until main CI passes — cost if wrong: a main CI failure requires revisiting preparatory changes before measurements.

Ruling: Treat logical TreeIndex counters as perturbing diagnostics, not physical loads or CPU evidence; collect a separate15-process diagnosis cohort before choosing a candidate and a fresh152-process comparison after freezing it — avoid diagnostic/CSE bias and reused baseline selection — cost if wrong:167 planned processes and additional builds take longer, and a source-level access reduction may still fail the ordinary CPU gate.

Ruling: Retain diagnosis-access/access-01 as a failed verification attempt (live short child completed but observed_peak=0); exclude it from interpreted cohorts and restart the complete9-run access diagnosis in a fresh directory after READY/END live observation RED→GREEN — avoid inventing missing memory provenance — cost if wrong: one extra process and a controller-only corrective commit, while original raw failure remains visible.

Ruling: Select only end-node item borrowing after completed9+6 baseline diagnosis; OffsetIter::next is the largest event-tag leaf group and baseline shared reads/ends predict3 logical requests saved per emitted end — compiler coalescing can remove the physical benefit — cost if wrong: the fixed152-process comparison rejects the candidate and ordinary handling is restored, with no second candidate or threshold tuning.

Ruling: Reject E after the fixed152-process comparison: parse reductions1.50%/1.41% miss3% at both sizes, and1MB constructor worsens1.83% with only1 favorable cycle; all9 resource pairs pass — preserve the prospective gate rather than chase thresholds — cost if wrong: a possible small CPU benefit is forgone; restore ordinary end handling/test to D while keeping E and all data reachable.

Ruling: Resume metadata export after an active-log copy lock by checking existing bytes and adding absent files, without rerunning measurements — preserve complete fixed cohorts and1431 partial-export bytes — cost if wrong: extra hashing takes time; active assembly logs are not workload evidence and are skipped.

Ruling: Delete only owned target/phase-08-contiguous-secondpass after exact-head CI/new-step proof is attested externally; preserve rootlockA05, all original siblings and all historical/new raw archives — established source-freeze/ownership workflow — cost if wrong: unrelated files could be affected, so verify resolved paths, ownership markers, link boundaries and original sibling presence before/after cleanup; no post-proof source commit.

## Deferred main-review Minors

- Dedicated suppressed-wiki diagnostic kind/range contract after a stray opener.
- Duplicate Obsidian protected-range traversal/allocation/sort.
- Narrow is_protected_kind crate visibility if still internal-only.

## Final performance review

Read-only gpt-6.2-astra/high review of e1832f199b267cfc534a7138c94a3f611d0b2f30 complete. No Critical; four Important accepted, two new Minors deferred. All findings and all seven declined judgments were graded before the single fix pass. No re-review.

Final-review grade Important1 accepted: genuine collector/start failures have no verification.json; distinguish them from post-completion verification failures and preserve actual capture/process identity, including independent0/0 starts. TDD before implementation.
Final-review grade Important2 accepted: match resumed catalog rows by frozen sequence, retain successful prefixes of failed cohorts with actual outcomes, and validate explicitly interpreted coverage across cohorts; no relabeling/pooling.
Final-review grade Important3 accepted: require exactly one original requested producer target before legacy artifact normalization/delegation; mutation test must fail first.
Final-review grade Important4 accepted as diagnosis/report completeness: node/event/constructor evidence exists, separate consumer/build/drop CPU does not. Mark decomposition partial and document only existing direct-tag/sample bounds; keep direct consumer/build/drop as explicit remaining Phase8 work, no inferred subtraction or new speed claim.
Final-review minor (deferred): shared failed-attempt identity helper accepts the first empty run ID; published IDs populated, successful wire parser checks32lowerhex; shared growth failure-path format validation remains future work.
Final-review minor (deferred): inherited backing gate requires exact string/child census equality and is stricter than documented nonincrease; published nine equality pairs also satisfy nonincrease; align generic gate/docs in a separate change.
Ruling: Bound physical-load/exclusive-function/consumer CPU judgment to logical counters, aggregate batches and tagged residence — reviewer cannot establish stronger quantities — cost if wrong: physical/exclusive consumer attribution remains for a separate direct measurement, and decomposition is explicitly partial.
Ruling: Do not infer whole-editor/cold-edit/other-machine/population speedups from one prepared-snapshot host and a failed gate — reviewer declined broader generalization — cost if wrong: editor/native acceptance and cold/incremental work remain unmeasured.
Ruling: Treat fingerprints/counts as consistency checks, not collision-free equality on every large fixture — reviewer confirms exact regressions only on tested inputs — cost if wrong: theoretical fingerprint collisions remain outside the proof.
Ruling: Limit activity isolation claims to captured lifetimes, lease code and labeled host snapshot — reviewer cannot attest unrelated/unrecorded machine activity — cost if wrong: cache/scheduling or unrecorded host interference may affect measured values; no broader causality claim.
Ruling: Use retained binaries/records for this one read-only review, not a fresh rebuild or benchmark rerun; empty RED logs cannot prove their original error text — root separately ran fresh suites and nonempty budget RED is retained — cost if wrong: original host-only errors are not independently replayed by the reviewer.
Ruling: Root must verify six exact-head jobs/new steps, Draft state and guarded cleanup after this review — reviewer correctly declined future delivery state — cost if wrong: delivery remains incomplete until those external checks pass; no post-proof source commit.
Ruling: Keep earlier completed correctness/performance objectives outside the final performance review — their separate source reviews/data remain — cost if wrong: prior findings are not re-audited here, while main PR45 has its own independent review and9 verified jobs.

## Single Important fix pass

Important1: collector/start failures without verification.json now validate their
available capture/process IDs and actual collector error, including independent
0/0 starts. Post-completion verification failures retain their distinct replay
check. Important2: resumed catalog rows match frozen sequence numbers, successful
prefixes retain completed status, and explicit exclusion reasons plus unique,
ordered interpreted coverage prevent silent relabeling/pooling. Important3:
original target, package and executable identity are checked before normalization;
legacy-producer/wrong-executable regressions were RED and are now GREEN.

Important4 is corrected as a scope/completeness statement, not a fabricated
measurement: constructor/node/event diagnosis is measured; separate consumer/
build/drop CPU remains unchecked in the original decomposition requirement. Only
full-parse and raw-event tags and sampled SyntaxNode drop leaf residence are
available (0.1249529/0.1846764 seconds baseline1MB/10MB). Those are not exclusive
consumer/build/drop CPU. No new measurement is added to the fixed cohorts.

The two final-review Minors above remain deferred. No shared empty-run-ID helper
or inherited backing-equality rule was changed. No re-review is performed.

Final local verification after the one fix pass: full workspace/all-featureMarkdown tests, both Clippy suites/format, vendor69+2,160 new protocol/recovery/acceptance/archive cases and all three canonical audits GREEN. All1457 raw bytes and516 delta/199 increase rows/verdict unchanged; only current-tool certificates and derived included_in_comparison column updated. Six exact-head jobs/new-step attestation and own-only cleanup are post-source delivery checks recorded externally in the Draft PR, with no post-proof source commit.

## CI portability correction

Ruling: Scope the live peak-working-set regression to Windows64, matching formal build/capture guards; macOS CI failed because .NET OSX ProcessInfo does not populate peak working set — source-backed platform mismatch, not altered measurement data — cost if wrong: Unix does not run this Windows-only live memory subtest, while portable protocol/artifact/recovery models and canonical audits remain required on all3OS. Preserve failed runs871/872; verify a new exact source head without re-review.
Both macOS jobs at head17eca04 failed the READY peak-memory assertion; other jobs were cancelled by matrix fail-fast (one PR job had already passed all four new steps). Production capture is Windows64-only. The live-child regression now has that same explicit scope. This is a CI portability correction after the single review/fix pass, not a new review or performance candidate. Original1457 raw bytes, numeric tables and verdict remain unchanged.

Primary implementation: https://github.com/dotnet/runtime/blob/v9.0.0/src/libraries/System.Diagnostics.Process/src/System/Diagnostics/ProcessManager.OSX.cs (CreateProcessInfo populates resident WorkingSet, not peak working set).
Failed source jobs: https://github.com/posea3/Rust-Markdown-Live-Preview-Editor/actions/runs/48051311621/job/147425441799 and https://github.com/posea3/Rust-Markdown-Live-Preview-Editor/actions/runs/48051360118/job/147425606148.
