# Metadata assembly, transfer, clone and drop CPU

Date: 2026-12-14 (Asia/Seoul). Parent c21e37e1adc12c1e8876d4cc7324f8b39e60d463.

## Intent and authority

Continue Phase 8 by separating metadata costs before trying one production optimization. The user authorized implementation, Windows collection, commits, a new PR and exact-head CI. Preserve the established native execution method and opt-out from design/execution menus and additional worktrees. Use a new codex branch in the existing normal checkout. PR52 is open/unmerged; target its branch until main includes its exact tree. No merge is authorized.

## Approach and limits

Use dedicated Windows process CPU windows on actual production operations. Parser/source/tree proofs, input preparation, exact output reservation, warmup and result hashing stay outside READY/END. Retain every original attempt and increase.

Four routes: assemble calls the production tag/leaf metadata constructors with representation-preserving prepared parser inputs; transfer moves owned metadata records into a reserved output without cloning; clone executes the public deep owned metadata clone; drop clears metadata-bearing zero-child production nodes while retaining the outer Vec. The latter three use independently checked prepared values. Transfer is a diagnostic ownership-move model, not an estimate of compiler memcpy bytes in a full parse. Clone is a separate consumer operation, not a claim that ordinary parsing clones metadata. Routes include their iteration/output stores and cannot be added or subtracted to obtain an exclusive decomposition of a full parse.

Alternatives: per-node clocks would perturb the tiny operations; native sampling alone cannot resolve absent small frames or physical copied bytes. Reuse process CPU bookends and source/build/lifetime authority, adding a small opt-in production entry point rather than changing ordinary instrumentation. Full parse and constructor builds remain feature-free. No unsafe code or new dependency.

## Contracts

Keep public Strings/slices, const metadata/kind/range getters, Debug/Eq, independent clones, all link kinds, Unicode/NUL/15–16-byte boundaries, common/static values and fallback behavior. Keep production node/layout and all nine independent allocator/retained-backing budgets. No shared nonempty payload, smaller inline threshold or extra allocator request.

Prepared parser CowStr copies preserve Borrowed/Inlined/Boxed, including short Boxed values. Match full tag ranges and preorder to the default tree. A reference-parser authority independently encodes selected metadata kind/range/fields and source representation census; wire and default-tree proofs must agree. Empty/no-metadata inputs and invalid routes are checked. Drop must destroy all node payloads without dropping the retained outer buffer; clone must retain independence after source drop; transfer must preserve ownership without allocator activity.

CPU build: consumer-kernel only, no labels or allocator counters. Request build: new optional metadata-profiling plus existing stats_alloc. Windows64, PowerShell7.3+, Rust/Cargo1.90, lockSHA A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87. Freeze exact release/offline/locked/target/profile/compiler/feature/command and source/binary/tool identities. Clear inherited child environment. Keep 90s process / 1.5GB observed working-set / 5s shutdown guards, canonical wire state and closed PID/creation/exit lifetimes. Reject empty IDs, wrong modes/policies, duplicate/out-of-order markers and mismatched source/proofs; retain all failures and reasons in fresh owned paths.

## Diagnosis and prospective decision

Collector version metadata-cpu-v1 also binds raw stdout completion, a bounded128-line control queue and1MiB stdout ceiling. A stopped parser continues draining raw bytes; overflow/decoder/drain errors remain explicit invalid attempts. Process/stderr/stdout cleanup shares one5s deadline. Build extraction ignores Git PAX metadata while rejecting links/traversal/reparse paths. Integer capture fields, PowerShell minimum, collector version, mode and process completion are cross-checked before measurement admission.

Freeze diagnostic baseline D after feature/protocol/model tests. Diagnosis: 16 direct CPU profiles (four routes on mixed1MB, mixed10MB, metadata-dense, metadata-scalars), nine four-route allocator profiles, four ordinary CPU controls =29 valid if no failure. Initial direct batches: assemble/clone64,8,4,64 respectively; transfer/drop128,16,8,128. A diagnosed guard failure may require a recorded collector/batch repair before candidate selection, never hidden exclusion or post-candidate tuning.

Inspect diagnosis, record one causal hypothesis and freeze the complete comparison schedule BEFORE production candidate E. Comparison:48 ordinary CPU,14 small/adversarial controls,36 existing independent resources,18 four-route request profiles,48 targeted assemble CPU profiles =164. Direct assemble uses three ABBA cycles per diagnostic fixture, ordinary CPU three ABBA cycles per size/route with parse16/constructor32 and one warmup. No second candidate in this slice.

CPU optimization acceptance is the existing stricter CPU gate: at least3% median paired ordinary parse reduction at BOTH1MB/10MB with at least2/3 favorable cycles; constructor median nonregression and at least2/3 favorable cycles; all nine independent source/semantic/allocation/retained/storage budgets nonincreasing. Dedicated kernel changes cannot override complete-parse gates. Publish raw user/kernel/total CPU, work/collector wall, peaks, requests and all positive deltas. Restore rejected production/candidate-only assertions exactly to D while retaining E in Git.

## Delivery

Commit original raw bytes with -text attributes in place BEFORE staging schedules/raw, seal membership/hash inventory and verify actual committed Git blobs. Replay exact source/tool/build/lock/protocol/lifetime/schedule/resource gates and every published table offline. Preserve all previous raw archives and the untracked user lock.

One fresh read-only whole-branch reviewer, then grade every finding/declined item before one Important/Critical RED→GREEN fix pass and green full suite; no rereview. Preserve all rulings and their costs in the committed review record and final evidence. Draft PR with fresh Windows/macOS/Ubuntu push and PR CI, exact head/attempt and every new step verified. No source commit after final CI proof. Executor receipts/logs stay inside a separate project delivery folder; never copy potentially sensitive logs to shared Public Documents. Guard any cleanup with exact task ownership, normalized boundaries/no links, prior siblings/lock/raw hashes and an external-to-task-root receipt.

Broader editor latency, native10MB/giant-line, OS keyboard/IME/accessibility, other platforms, incremental/background parse, viewport/layout and Phase9 acceptance remain separate; no overall editor improvement is claimed from these kernels.
