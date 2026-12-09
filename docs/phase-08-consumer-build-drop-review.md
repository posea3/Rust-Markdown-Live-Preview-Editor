# Consumer/build/drop final review record

## Final independent review and one fix pass

One fresh read-only reviewer examined a2a063e3bdd6a5258eeb3a66890d7c0ac4484b41.
Grades were recorded BEFORE code changes: no Critical, four Important, three
Minor, and four explicitly ruled-on “Declined to judge” items. No re-review was
requested. The four Important findings each had an observed RED and GREEN case:

1. Inter-window gaps: a one-hour gap in a short process was accepted before the
   fix; first-READY/last-END span now fits collector elapsed and process lifetime.
2. Frozen execution chronology: swapped lifetimes and overlapping failed or
   excluded attempts now reject. Replay uses frozen phase/cohort/sequence order;
   it no longer sorts process times into an apparently valid order.
3. Preflight rejection: absent/rejected build inputs now have an explicit rejected
   catalog row, unique identity, original error and available manifest snapshot
   in a fresh prelaunch directory. They invent no child capture or lifetime.
   Replay distinguishes rejected input from failed child start; a complete retry
   suffix preserves both the rejection and its successful measurements.
4. Original artifact identity: all producers require the frozen build context.
   Package/source paths bind to --manifest-path and the executable binds to
   --target-dir/target/release/examples. Consistently foreign checkout records and
   foreign executable paths reject; positive fixtures now identify the real owner.

The raw1152 files and all numerical comparisons remain unchanged. The derived
observations are now in the prospective chronological phase order. The original
117 models gain11 review regression cases (128 in total); all four Important
findings are verified by their RED→GREEN records and the subsequent whole suite.

Three Minor findings are deferred: constructor iteration prose16 vs actual32;
normalized event-proof comparison across diagnosis/CPU/stages (the current108
proofs independently agree); controller-specific90/180-second guard binding
(the current captures use the correct generation). No measurement rerun is
warranted by these existing data.

Final rulings and costs are copied from the execution ledger below.

## Execution ledger

# SDD ledger — plan: docs/superpowers/plans/2026-12-09-consumer-build-drop.md

## Rulings I made
Ruling: Continue inline in the existing checkout on a stacked codex branch; persistent user opt-out of design questionnaires and workspace menus applies. Cost: PR depends on unmerged PR46.
Ruling: Prepared events feed the actual generic production builder. Consumer/build covers event draining, range validation, metadata and tree construction. AST destruction has its own last-owner window. No cross-batch subtraction. Cost: per-iteration handshakes and warmed prepared-input caches differ from streaming full parse; ordinary parse remains the acceptance authority.
Ruling: Native PowerShell replaces skill Bash ledger helpers on Windows. No implementation delegation; one fresh strongest reviewer at the final gate. Cost: Windows equivalents must supply the ledger/test guards, and independent review comes at the end.

## Deferred minors
None yet.
Task 1: complete (1552259..601339f; tests: identity 16 + retained comparison 19 + resource model 12; historical canonical audits stack 75/74/8, growth 204/106/8 and secondpass 168/167/18 retain all verdicts and increases).
Task 2: direct CPU diagnosis complete at 5633f09: 12/12 captures, 192 nonoverlapping windows, protocol 21 and artifact 22 models; consumer-kernel full crate plus all-features parity and Clippy passed.
Ruling: Use direct process user/kernel CPU windows for this consumer/build/drop request; no new native stack capture is needed to label these phases. Prior native evidence is not relabeled as exclusive CPU. Cost: range-validation attribution remains a code-based hypothesis until the prospective candidate experiment.
Ruling: Correct the prose control iteration count to16, matching the frozen schedule function and prospective CSV; use the existing90-second guard for standard PAYLOAD producers before comparison. Diagnostic consumer captures used180 seconds and remain unchanged. Cost: both documented controller generations must be checked on replay.
Archive derivation: first export used the pre-pin in-memory reader and rejected POLICY_HASH. Reloaded the pinned reader before replay; current-tool certificate repinned for that fix. All copied raw bytes and manifests were preserved unchanged.
Task 3 implementation: 158/158 valid workloads, 960 direct windows, 1152 immutable raw files; 366 deltas/164 increases. CPU gate rejected E; all nine resource/storage pairs pass. git diff --quiet D -- crates vendor returned0 after exact restoration. Whole workspace tests and Clippy passed; final model/canonical verification in progress.
Task 3: implementation complete (a0410a3 restored to D; tests: workspace test/Clippy, consumer-kernel full test/Clippy, all-features consumer parity, fmt, all stack/growth/secondpass/consumer PowerShell scripts → 51 PASS reports and four canonical audits green; no error records). Final independent review and six-job CI gate remain.

## Final review grading BEFORE fixes
Final: Important1 accepted — omitted inter-window gaps admit spans beyond lifetime; add first READY to last END envelope.
Final: Important2 accepted — sorting times loses schedule association; validate every known lifetime in frozen group/cohort/sequence order, including failed/excluded attempts.
Final: Important3 accepted — preflight rejection has no capture.json; preserve explicit rejected catalog outcome and available provenance, then support a legal retry.
Final: Important4 accepted — same foreign package can impersonate producer; bind package/src paths and executable to recorded manifest/target directory.
Final: minor (deferred): Constructor prose says16 while frozen schedule uses32; measured schedule is authoritative and no rerun is needed.
Final: minor (deferred): Normalize raw-event proofs across diagnosis, ordinary CPU and stages; current108 proofs independently agree.
Final: minor (deferred): Bind90/180-second consumer guards to their controller generation; actual archived guards match.
Final: Ruling: Native instruction attribution and whole-editor performance remain outside this direct-phase campaign — no such claim is made — cost: finer stacks and integrated editor acceptance remain.
Final: Ruling: External CI/publication follow the read-only review — executor verifies exact final head and24 new step successes — cost: local verification alone cannot establish delivery.
Final: Ruling: Reviewer sampled the1152 raw files through independent pins/replay, chronology and proof checks instead of manually reading every byte — commit and policy are trust anchors — cost: independent manual byte interpretation is not established.
Final: Ruling: build_prepared source must fit Document limits — hidden adapter documents it and measured producer constructs Document first — cost: callers violating that precondition can panic.
Final: fixed Important1 — one-hour inter-window-gap RED→GREEN; span bounded by life and collector.
Final: fixed Important2 — swapped/failed/excluded lifetime cases RED→GREEN; all known attempts kept in frozen order.
Final: fixed Important3 — missing-manifest rejection/retry RED→GREEN; rejected provenance has no invented capture/process.
Final: fixed Important4 — consistently foreign checkout RED→GREEN; original manifest/package/source/target-dir binding mandatory.
Final fix-pass suite: workspace + consumer-kernel tests/Clippy, all-features parity, fmt, 55 PowerShell PASS reports and all four canonical audits passed. No re-review. All1152 raw files,158 captures,960 windows and366/164 comparisons remain unchanged.
