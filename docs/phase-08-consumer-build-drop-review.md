# Consumer/build/drop review and verification record

Native inline execution follows the standing user preference. The spec/plan are
in docs/superpowers/{specs,plans}/2026-12-09-consumer-build-drop.md. The new slice
is stacked on PR46; the base was not merged during this task.

Before independent review, full workspace tests and Clippy passed, as did full
consumer-kernel tests/Clippy, all-features consumer parity and fmt. The complete
stack/growth/secondpass/consumer PowerShell run emitted51 PASS summaries; all four
canonical audits passed, including the unchanged prior raw verdicts. The new
six model scripts cover117 cases. Root Cargo.lock remains untracked and has
SHA256 A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87.

Candidate E is rejected and all crates/vendor source is restored exactly to D
(git diff --quiet D -- crates vendor returned0). The archive fixes1152 raw files,
158 valid attempts,960 direct phase windows,366 deltas and164 increases. All nine
resource/storage pairs pass. No accepted CPU or whole-editor improvement is claimed.

Independent review is pending; its grades and disposition will be added before
final publication. CI proof and own-scratch cleanup will be attested externally
in the Draft PR body, without making a post-proof source commit.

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
