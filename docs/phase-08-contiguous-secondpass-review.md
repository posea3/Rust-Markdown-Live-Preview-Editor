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

Pending one fresh review after local verification; this is not a completion claim.
