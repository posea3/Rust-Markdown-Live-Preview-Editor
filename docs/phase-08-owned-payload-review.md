# Owned payload final review and decisions

The single fresh read-only review compared5528920a89ebac4b2811bf47e7b2f4d0e913ed1b
with6e7122bb3bc04d53e83781b25a8abf7f0b7ddd1d. It found no Critical/runtime defect,
two Important diagnostic issues and four Minors. Every finding and every
declined-to-judge line was adjudicated before edits. One Important TDD/full-suite
pass followed; no re-review was requested.

## Important corrections

1. User/kernel CPU and collector elapsed were missing from the published subset.
   RED: the fresh reader lacked those fields. GREEN: exact components, flat-total
   component increases and collector elapsed increases are checked. Existing raw
   data expands costs245/203→301/244; no measurement is replaced or rerun.
2. Failure cleanup could block on parameterless WaitForExit/stderr completion.
   RED: bounded completion seam absent. GREEN: seven cases exercise shared deadlines,
   original failure preservation, explicit unknown exit data and actual streamed
   bytes. The collector writes partial stderr as received and never synchronously
   drains a pending stderr task without a remaining deadline.

## Deferred Minors

- Fresh offline clone reproduction still omits lock-snapshot/cache preparation.
- The scratch-root prefix is case-insensitive even on a case-sensitive filesystem;
  both current callers use exactly target.
- Successful regression suites leave their owned fixture copies for later cleanup;
  final cleanup covers this run, while repeated future local tests can accumulate.
- verdict.json raw_files is a display count not separately checked by publication
  audit; the independent fixed raw inventory remains enforced.

## Verification and delivery

The full workspace/all-target tests+Clippy, all-feature Markdown tests+Clippy,
cost-profile/prior exact-allocation suites and vendor68copy/74SIMD pass after
the Important fixes. PowerShell protocol26,admission20,review3,shutdown7,
archive21 and scratch6Windows pass; canonical126process/1440raw-file audit passes.
Normal Rust producer source remains exactly the final5fc1d2781f4ec4de957caa97497dd0b3caba33d8
tree; only diagnostics/derived publication/docs changed. Historical1–5 audits
passed. Root lock stays unchanged/untracked; prior data/source/environment
content was checked against base Git, with named raw manifests byte-checked.
The PR body records final-head six-job/24step success and cleanup after they
actually complete, without changing the tested head. These post-commit
checkpoints are externally attested rather than rewritten into this tree.

## All rulings and costs

- Ruling: Continue existing checkout/inline and one final strongest reviewer/one major TDD pass/Draft above41 — standing user preference — cost if wrong: no isolation/per-task independent review.
- Ruling: Prefer finite empty/scalar constants and bounded16frame scratch over public sharing/arena/density growth — preserve owned public values/const API and memory limits — cost if wrong: nonempty String and deeper Vec/box costs remain.
- Ruling: Use standalone normal-feature-off CPU and separate allocator/detail/census producers instead of a new editor protocol — measured source families need not alter historical1–5 meanings — cost if wrong: no new overall editor CPU claim, more independent producer auditing.
- Ruling: Keep growth outlining optional and preserve every original observation — arithmetic/copy source changes alone do not establish CPU benefit — cost if wrong: growth CPU remains if data rejects the change.
- Ruling: Use PowerShell ledger/log/package/cleanup equivalents for unavailable Bash helpers — existing Windows inline workflow — cost if wrong: manual parity verification required.
- Ruling: Recover the normal collector postprocessing error without rerunning valid timed work — preserve original failure catalog and exact recovery controller — cost if wrong: two explicit controller histories require audit rather than one uninterrupted schedule.
- Ruling: Reject first candidateA42 as failing the predeclared deep-wide bytes gate, keep every original observation; prospectively repeat full42 finalcandidate after a bounded8→12→16 spill midpoint for new depths8–15 — no post-hoc gate relaxation — cost if wrong:126 rather than84 timed processes, extra disclosure of rejected candidate and wide-frame growth CPU. Requests never exceed former paragraph4/8/16 ladder; >=16 resumes geometric growth, fallback>=16depth unchanged.
- Ruling: Do not attempt a speculative growth outline from inclusive wall/pointer bounds — ordinary unchanged constructor algorithm itself has higher final1MB/dense batch CPU, so these controls do not isolate allocator/copy CPU — cost if wrong: possible growth-helper CPU savings remain deferred to stack profiling; report all increases and cpu_speedup_claim=false.
- Ruling: Accept Important1 missing user/kernel CPU and collector elapsed positive deltas — measured components can increase when total stays flat, so publish every component and separately labeled collector elapsed from original raw — cost if wrong: wider tables/updated increase counts, no exclusive/overall CPU inference.
- Ruling: Accept Important2 failure cleanup can block on unbounded WaitForExit/stderr — share a finite cleanup/drain deadline, preserve original failure and explicitly mark unavailable exit data — cost if wrong: process/stream state may remain unobserved after deadline, so retain failed evidence instead of inventing completion.
- Ruling: Defer Minor fresh-clone lock/cache prerequisites — standing one-major-pass policy — cost if wrong: fresh offline builders still need the archived lock/cache preparation knowledge.
- Ruling: Defer Minor case-sensitive TARGET sibling acceptance — current callers spell target exactly and never sweep existing roots — cost if wrong: a future explicit differently-cased root on Unix can pass prefix validation.
- Ruling: Defer Minor successful regression-suite fixture roots — final owned workspace cleanup handles this run; no second minor-fix pass — cost if wrong: repeated future local test runs accumulate archive/scratch fixtures until manually cleaned.
- Ruling: Defer Minor unchecked published verdict.raw_files — fixed independently pinned raw inventory remains protected — cost if wrong: a changed display count in verdict.json is not rejected although raw authority remains intact.
- Ruling: Accept set-aside public ownership redesign/allocator-internal stacks/statistical or new whole-editor-native-IME measurements as later work — current scope reports bounded allocations and coarse CPU honestly — cost if wrong: remaining boxes/Strings and exclusive copy CPU are not resolved in this slice.
- Ruling: Accept set-aside older unrelated diagnostic-root cleanup outside ownership — preserve existing siblings/failures — cost if wrong: older unrelated temporary roots remain on disk.
- Ruling: Treat set-aside fresh six-job/24step proof and final cleanup as REQUIRED pending executor work, not dropped scope — finish after fix/verification — cost if wrong: cannot claim completion until remote proof and ownership-safe cleanup succeed.
