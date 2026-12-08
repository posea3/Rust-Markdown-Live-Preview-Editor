# Phase8 native stack CPU — final review record

Reviewed range: `057ca429330ead690cbc0bb4fd21f1faafda8a62..79cb1d88ea21c835b8dbddd2f16a36b56d3338a4`. One fresh gpt-6.2-astra/high read-only review. All findings/declines were graded before one Important TDD/full-suite fix pass; no re-review.

Critical: none. Important: six accepted and fixed. Minor: two new deferred, plus two PR42 carryovers.

| Important finding | Verified correction |
|---|---|
| Sampler launch/cleanup can bypass target cleanup | Launch state and isolated sampler cleanup, unconditional target cleanup/outcomes; unstarted/racing/throwing cases and a real READY-blocked child pass. |
| Existing links redirect fresh writes | Task-specific fresh-output/ancestor assertion at all six writing entry points; actual wrapper link redirection reproduces RED then rejects GREEN. |
| Windows checkout/ownership aliases fail | Platform comparison through public assertion and owned cleanup; actual Windows aliases RED→GREEN; tokens remain exact. |
| GPL text absent beside copied sources | Official18326-byte license is copied verbatim, with source notice and fixed inventory; absent-license contract RED→GREEN. |
| Unpinned profiler can launch | Preflight pins the x64 executable and all11 executable/DLL files; changed executable/DLL/extra-module cases reject. |
| Compiler/profile/target can drift | Fresh schema2 records actual pinned Rust/Cargo hashes/version/host, target/settings; environment/config drift and overflow checks reject. Actual normal and symbol Windows builds pass. |

Fresh fix-pass verification: full workspace/all-featureMarkdown/vendor69 tests, normal/all-featureClippy,160Windows protocol/resource/lifecycle/shutdown models, six historical canonical audits and new canonical audit all pass. Normal runtime diff versus PR42 is empty. Root lockA05 is preserved. Actual fresh schema2 build proof is archived under `checks/fresh-guard-builds`; these builds add no measured workload.

The final-head push+PR Windows/macOS/Ubuntu6-job/24-new-step attestation and owned-scratch cleanup are recorded externally in the Draft PR body, without changing the tested source head.

## Rulings and costs

- Ruling: Continue existing checkout/inline and one final strongest reviewer/one major pass/Draft above42 — standing workflow — cost if wrong: no isolation/per-task independent reviews.
- Ruling: Prefer a controlled-PID portable native sampler over kernel-wide ETW on this non-elevated host — target-only data/least privilege and no other sessions changed — cost if wrong: user-mode samples/inline resolution may limit allocator-internal attribution.
- Ruling: Keep symbol builds separate from feature-off CPU and reproduce three ABBA cycles before causal claims — last single batches and unchanged constructor already show variation — cost if wrong: more producers and no statistical/whole-editor claim.
- Ruling: Interpret VerySleepy QPC interval weights as sampled thread-stack residence, not exact/exclusive CPU; gate phase tags and pair with independent normal CPU — native sampling suspends/resumes target and affects timing — cost if wrong: heap/copy CPU attribution remains qualitative where off-CPU/inline frames cannot be separated.
- Ruling: First native attempt retained failed; remove unobservable temp-file readiness and send GO after profiler start, requiring actual tagged coverage instead — initial3.016s profile sampled only READY, wx temp did not appear in requested TEMP — cost if wrong: initial attach time can reduce eligible samples and trigger rejection. Keep original stack_cpu_profile.pdb basename beside byte-identical aliased exe to resolve matching PDB; GUID+age remains mandatory. Retry8 schedule/gates unchanged and retained separately.
- Ruling: Treat this as a code-generation-only experiment, use the already-failing fixed CPU acceptance gate and existing value/index/capacity/allocation properties rather than inventing a semantic failure — runtime behavior is intended identical and implementation-mirroring tests are disallowed — cost if wrong: no new independent semantic test specific to the outlining; full suites and nine-fixture census must protect it.
- Ruling: Generate the final review package with equivalent native PowerShell guards because bundled Git has no Bash — verify full BASE ancestry/nonempty range and include commit list/stat/net diff — cost if wrong: helper guard parity relies on this explicit native check.
- Final: Ruling: Reverted cold-reservation code is not judged as shipped runtime — final normal source diff is empty and rejected evidence remains — cost if wrong: no maintainability verdict for a future revival.
- Final: Ruling: Do not invent another optimization merely to meet the CPU gate — fixed experiment permits rejection and current candidate fails — cost if wrong: another viable optimization remains undiscovered.
- Final: Ruling: Do not infer statistical/whole-editor/exact-function CPU or copy bytes — separate batches and QPC stack residence are the actual observations — cost if wrong: users get a deliberately limited performance conclusion.
- Final: Ruling: Retain contemporaneous binary/PDB hashes and GUID/age certificates without promising byte-identical rebuilds — module ranges/source identities are verified and full binaries are excluded — cost if wrong: independent binary reconstruction is weaker than shipping full producers.
- Final: Ruling: Reject existing linked ancestors but do not claim protection from hostile concurrent link/file replacement after validation — no adversarial filesystem lock protocol is in scope — cost if wrong: a concurrent attacker can race preflight.
- Final: Ruling: Treat reviewed Git revision plus independent pinned policy as archive trust anchor — coordinated validator/policy replacement changes that anchor — cost if wrong: no protection against a malicious replacement of both code and authority.
- Final: Ruling: Accept the read-only reviewer reserve on mutation/Rust/historical regeneration — executor fresh115models/fullRust/sixhistorical audits provide verification — cost if wrong: those runs have no independent second execution by reviewer.
- Final: Ruling: Preserve/document upstream sampler behavior rather than redesign scheduler/symbol service — target tool identity, cleanup and redistribution are fixed locally — cost if wrong: upstream sampling limitations persist.
- Final: Ruling: Complete authenticated publication, exact-head6jobs/24steps and guarded cleanup after review — pending delivery is explicitly sequenced — cost if wrong: local verification alone does not prove remote delivery until checked.
- Final: Ruling: Preserve two earlier PR42 deferred minors outside the two requested fixes — no unrelated legacy fixture sweep or raw_files display change — cost if wrong: those minor inconveniences remain.
- Final: Ruling: Defer wholesale PowerShell/typography reformatting — it does not change measurements or fix identified effects — cost if wrong: style/maintainability polish remains.

## Deferred minors

- Final: minor (deferred): Copy residence classification includes clone/iterator-adapter names; explicit symbol-name-heuristic wording remains future polish.
- Final: minor (deferred): Rejected-candidate reproduction command trio is not in the concise guide; frozen SHA/recipes are preserved in evidence.
- Final: minor (deferred): Carry over PR42 successful regression-fixture auto-cleanup; existing older test fixture roots are not swept.
- Final: minor (deferred): Carry over PR42 unchecked verdict.raw_files display count; immutable raw byte authorities remain checked.
