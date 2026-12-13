# Owned storage and leaf String final review

A single fresh-context reviewer inspected the whole branch from
`ef682a20706ab565d28bb80df9904acd7bb1e3ac` to
`5c38659265209decd76f9fed4c27a7098a1e6d90`, read-only. No second reviewer or
re-review was dispatched. The source runtime and candidate-only test had already
been restored exactly to D in `a2a71532271af1184c284a94d7799a03339eecd4`.

## Findings, grading and one fix pass

The reviewer found zero Critical, one Important and zero Minor issues. Every
finding and all eleven declined behaviors below were graded before any fix.
I1 remains Important by its effect: a replay user reasonably expects a failed
attempt to retain the exact scheduled work identity.

I1: failed collector histories without verification could bypass kind-derived
mode and optimized-policy checks. A leaf-cpu/string failure with allocation mode
and baseline policy was accepted. All215 current captures completed successfully,
so their results were unaffected. The real failed-admission regression observed
RED (`Accepted failed-history leaf-cpu/mode`), then73 mode/policy/kind cases passed
GREEN after adding the shared check to archive admission and the standalone
failed-verification function. Original raw files, manifest, inventory, runtime
and candidate history were not rewritten or recollected.

Post-fix verification passes: workspace373 tests/42 executables (2 existing ignored),
combined-feature110/8 (1 existing ignored),workspace/label-only/all-feature Clippy
and fmt;543 PowerShell cases including the73 new failure-admission cases and two
actual deployment pairs;canonical replay215/215,1752 deltas and236 increases.
Logs:post-review-rust.log and post-review-ps.log in the owned workspace. These
checks complete the one fix pass; no re-review or second candidate follows.

No Minor was identified or deferred. The final-head CI, Draft PR and guarded
cleanup are externally attested after the final source commit; the plan's final
delivery checkbox intentionally stays externally attested to avoid a post-proof
source commit. No merge is authorized.

## Every ruling and its cost

The first ten lines are execution decisions, followed by the eleven behaviors
the reviewer declined to judge. Each retained decision and its cost is carried
from the owned ledger in order; no declined behavior is silently dropped.

- Continue inline with the persistent design/menu opt-out on a separate branch stacked on unmerged PR50 — cost: dependence on PR50 and no per-task independent review.
- Preserve public owned Strings, slices and metadata references without unsafe/dependencies/lazy getters — cost: compact/interned/arena representations are constrained.
- Measure Box-slice header savings and actual shrink requests before a production representation change — cost: storage design may legitimately retain Vec if budgets fail.
- Use input-kind non-tail labels plus independent String/metadata CPU kernels; do not subtract QPC weights — cost: labels perturb diagnostics and kernels do not establish integrated editor speed.
- Ruling:21 diagnosis/194 comparison, one prospectively selected candidate and unchanged ordinary CPU/resource gates — cost: collection time and no second candidate this slice.
- Distinct post-call label markers prevent tail elimination and identical-code folding — cost: added label perturbation; feature-free CPU remains acceptance authority.
- Before D freeze, set direct metadata batches512/64/8 versus String1024/128/16 to bound retained input+node+metadata memory under1.5GB — cost: route CPU requires work-count normalization and cannot be subtracted.
- Reuse consumer-kernel for label-free direct CPU entry points and register the native/request producer copies in Task1 so Cargo feature gating remains valid — cost: no separate kernel feature name and slightly broader Task1 source scope.
- Use the specification-owned target/phase-08-leaf-string workspace and native PowerShell ledger/verification equivalents for this Windows checkout — why: preserve the exact declared ownership/cleanup boundary — cost: task/brief/checklist bookkeeping is explicit rather than Bash-helper enforced.
- Dispatch the required single fresh read-only final reviewer with inherited model and fork_turns=none — why: the collaboration API forbids a model override without an explicit user request — cost: no explicit strongest-model selection, while preserving independent context and one-review scope.
- Retain production Vec rather than ship Box-slice — public ownership stays compatible and8/9 request budgets fail — cost: projected backing savings are not delivered.
- No second candidate in this slice — preserve prospectively frozen selection and gates — cost: accepted CPU optimization remains future work.
- Keep integrated editor/concurrency/incremental/render/IME/accessibility acceptance explicitly pending — this study claims standalone diagnostics only — cost: editor behavior still needs acceptance.
- Report process CPU and sampled residence without exclusive CPU/physical-copy/unique-cause claims — those quantities are not established by these observations — cost: exact causal attribution remains unresolved.
- Keep Inlined performance unclaimed — all9 source fixtures have zero Inlined inputs while synthetic ownership semantics are tested — cost: performance of real Inlined inputs remains unknown.
- Limit performance conclusions to this Windows64 hardware/fixture study — cross-host CI verifies correctness,not generalized speed — cost: other hardware/OS performance remains unmeasured.
- Publish original EXE/PDB hashes and GUID certificates without binary/cache contents — preserve the declared archive boundary and explicit offline-reconstruction limit — cost: independent original binary inspection is unavailable offline.
- Use live successful captures plus deterministic failure/exclusion/resume models; no additional live fault-injection captures — the final review is read-only and the frozen study is closed;I1 receives RED-to-GREEN model coverage — cost: real collector-fault environments retain residual coverage limits.
- Review unchanged prior tools/studies through the contracts used here — preserve old source/raw and avoid unrelated scope — cost: unrelated legacy behavior is not comprehensively revalidated.
- Treat six exact-head jobs,24 new steps,Draft PR stacking and external read-back as pending mandatory delivery gates — complete them before claiming delivery;no merge — cost: delivery remains incomplete until all gates close.
- Execute guarded own-root cleanup only after external proof/read-back — verify ownership,no links,9750 raw files,244 original siblings and lock before/after — cost: deletion must stop if any preservation/ownership check differs.
