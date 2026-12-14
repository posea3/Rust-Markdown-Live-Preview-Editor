# Storage and whole-editor review record

This record preserves all decisions and their costs before removing the owned
workspace. The task starts at PR51 head
`e9b0869551b73e9df6f4209e62c71c957f113544`. D is
`55bf991b7b99da16b247eada909f850455667e01`, E is
`51b4d8a2ebc24e268d4084d00e48e4edd0e68c4e`, and exact four-file restoration is
`04d30e190911d5d063284318397e6432006dfa46`.

Restored default Rust verification passes 373 tests / 43 executables, with two
existing ignored tests; combined-feature verification passes 111 / 9, with one
existing ignored test. Workspace/all-feature Clippy and fmt pass. Candidate E
had separately passed 374 default tests and the production packing regression.
The feature-only model retains zero extra packing requests and all ownership,
kind, value and layout contracts. Whole-source runtime paths match D exactly.

The sealed study reconstructs 170 attempts / 169 valid, 17 diagnoses then 152
comparisons, 40 valid editor runs, 616 memory points, 432 request rows, 3,351
deltas and all 752 increases. E is rejected; nine resource budgets and 72 primary
editor bounds pass, while the fixed 10MB CPU conditions fail. No second
candidate, speedup or overall process-memory reduction is claimed.

One fresh whole-branch read-only review and its grading/fix record are appended
before delivery. Final-head CI and own-only cleanup are externally attested
after the final source commit, avoiding a post-proof source commit. No merge is
authorized by this task.

## Every ruling and its cost

1. Continue the authorized inline design/menu opt-out on codex/phase-08-noalloc-editor above unmerged PR51 — cost: stacked PR dependency and no per-task independent review.

2. Preserve owned public Strings, child slices, metadata const reference access, clone/range/Debug/Send+Sync without unsafe/dependencies — cost: do not adopt raw-buffer/arena or smaller-Sso changes that add requests.

3. Prefer folding link kind into reference text storage while keeping the existing15-byte inline threshold — why: reduces metadata layout without shrink/copy/extra-request paths — cost: more private variants and getter matches; actual layout/CPU must be measured.

4. Defer40-byte node/metadata-carrier designs — they require hidden child slots or relocated headers and can increase rich-node backing or mutation allocations — cost: no child-header reduction this slice.

5. Extend only the external native observer memory sidecar; keep the production protocol6 producer unchanged — cost: observation version/provenance must be independently bound and memory query bookends perturb wall/CPU boundaries.

6. Treat this as a memory-storage acceptance experiment: prospective ordinary CPU median<=0 with2/3 nonworse cycles,all9 resource budgets,plus whole-editor CPU/memory bounds; publish the previous3% CPU-speedup criterion separately — cost: an accepted storage reduction may not establish speedup; previous rejected verdicts stay unchanged.

7. Native CPU guard uses the existing31.25ms counter allowance and memory nonregression uses max(4MiB,5%) on observed process memory; private observations are points,not peaks — cost: small process-memory regressions may remain inside the declared bound; exact allocator bytes remain a separate strict gate.

8. First native diagnosis failed before handshake because new observer pipe prefix differed from unchanged producer Config::parse requirement — corrected collector-only prefix with5 RED-to-GREEN cases,retained failed cohort/native process/runner stderr and exact blank-suffix catalog error. D55bf runtime remains fixed;controller repair does not change runtime/archive sources — cost: one extra failed diagnosis attempt and source-bound failed-history certificate required.

9. Add a new allocation census reader with explicitly variant-bound88/80-byte layouts before the candidate;old88-byte reader/source and historical validators stay byte-identical — cost: duplicate proven wire validation must remain audited;all count/value/request/retained gates preserved and metadata bytes must strictly fall for boxed fixtures.10 RED-to-GREEN allocation census cases pass.

10. Keep native acceptance on the primary1MB total pairs/medians exactly as implemented in pre-candidate b54acea;small controls and staged roles remain separate diagnostics without pooling or subtraction — cost: no acceptance claim for small/staged/native10MB populations;all their observed increases remain visible. The fixed CPU48 and nine-resource gates are unchanged. Two invalid build CLI invocations rejected before target launch are preserved as command logs,not counted as formal workload attempts.

11. Reject the sole E51b4d8 candidate after all152 comparisons:9 resources pass and native72 primary bounds pass,but10MB parse/constructor median paired CPU changes are positive(~+0.51%/+0.42%)with only1/3 nonworse cycles each. Restore all4 production/candidate-only test files exactly to D55bf;retain E in Git — cost: proven137920/1379296 requested metadata-byte savings at1/10MB are not shipped,no second candidate.1MB edit median UI/process delta+23.4375ms is inside31.25ms bound,selection0;these are bounded nonregression measurements,not speedup claims.

12. Reuse only immutable full-Git-object certificates during repeated offline editor replay;measurement files and every captured hash/value remain freshly checked — why: avoid repeated identical31-tool/source Git subprocesses across40 editor runs and CI — cost: a few MiB of scoped certificate memory. Missing reuse parameter RED,then repeated real-native decoding and original-file byte-preservation tests must pass;this changes no formal capture,metric or gate.

13. The first archive finalization rejected an exact integral Decimal aboveInt32 because scale(.0000) survived string conversion;observed6479082600.0000 reproduces RED,then canonical numeric formatting preserves value and passes2 integral/fraction models GREEN. Raw CSV canonical rules and every metric/gate remain unchanged. Resume only an unsealed stage by hash-equal readback,never overwrite raw files;exclude the active creator log. Its original empty staging snapshot remains archived,with the closed failure log separately retained — cost: one extra archival attempt,not a benchmark rerun.

Additional plan correction: three diagnosis groups plus seven comparison groups total ten, not nine. The interface count was corrected before collection; all 17/152 slots and thresholds stayed fixed.
