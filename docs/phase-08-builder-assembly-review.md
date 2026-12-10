# Builder assembly final review

One fresh read-only gpt-6.2-astra/high reviewer examined base
6de412a92ed5961efd80c6e1ffbd808c4171b2fb through
970b6790cc13d0c9fdcb0d13593395d3a27194ca. It independently replayed all133
captures/tables and the rejection verdict, and checked the exact runtime/test
restoration at that review head. All findings and seven declined items were
graded before any fix: no Critical, six Important, one Minor. One Important fix
pass follows; there is no re-review and no new performance candidate.

1. **Important: command versus recipe.** A contradictory codegen-units override
   passed before the fix. Builder and checker now share complete command
   construction, and admission/replay compare every argument against validated
   recipe, paths, example and kind. The13 real builds and six mutations each
   supply91 command/recipe/artifact cases.
2. **Important: unstarted sampler recovery.** The collector's real started=false
   shape omits PID/creation. A dedicated raw-lifetime decoder validates started
   and exit fields together, normalizes only proven unstarted records to zeros,
   and requires every known sampler to close. Twelve raw target/sampler-start
   failure, reconstructed history and known-lifetime cases cover this boundary.
3. **Important: duplicate READY and instant-output guards.** One window is now
   enforced before launch/ACK; the first sampler handle cannot be replaced by a
   duplicate READY. Both collectors check guards every iteration and read wait,
   preserving the malformed line before transition rejection. Eleven window and
   deadline/memory/shutdown cases cover the state/guard helpers.
4. **Important: exact operation attribution.** Reducing a real child-finish and
   matching total operation passed before the fix. Every scope now matches an
   independently verified fixture event/depth table, including raw event digest.
   A separate Rust walk checks all nine fixture rows; a20-quote semantic case
   asserts16 shallow/6 deep pushes and16 finishes against production counters.
   Four wire mutations/positive cases cover exact finish/depth/event binding.
5. **Important: excluded completion publication.** The archiver accepts an
   explicit reasoned exclusion file, preserves it as raw evidence and in policy
   attempts, and feeds only interpreted occurrences into preliminary gates.
   Unknown/duplicate decisions and duplicate included CPU samples fail. Five
   decision/replacement/gate cases exercise the same helpers used by archival.
6. **Important: relocated failure replay.** A missing native archive reproduced
   a genuine path-dependent OpenRead error and failed replay before the fix.
   Original catalog/sidecar errors remain verbatim; stable validation identities
   replace only the capture directory and retain the relative member/reason.
   Four collection-versus-archive and identity/original-error cases pass.

The operation table and collection/replay metadata changed after measurement;
original source/controller/tool hashes, all1,068 raw files,954 paired metrics,
all133 increases and the rejection verdict remain unchanged. The extra Rust
validation assertions are diagnostic tests; production source remains exactly D.
Final-head CI/external proof/cleanup are subsequent delivery steps, attested on
the PR without a post-proof source commit.

Deferred Minor:

- M1: native-hot.csv has no kind/sequence column for labelled versus unlabelled
  diagnosis rows; a consumer must currently infer identity from row order.

## Execution ledger

# SDD ledger — plan: docs/superpowers/plans/2026-12-09-builder-assembly.md
Ruling: Continue inline on a stacked branch from PR48 with the persistent questionnaire/worktree-menu opt-out — no merge is authorized — cost: dependence on the unmerged PR48 stack and no per-task independent implementation review.
Ruling: Remove the invented source comparison field; retain exact fixture/source/options checks in the wire parser — real native results have no source_digest property — cost: source identity has one authoritative wire check rather than a redundant comparison.
Ruling: Use separate non-inline symbol labels and allocator scopes, plus an unlabelled native control — per-event CPU timers would dominate this workload — cost: native residence is diagnostic and label call boundaries perturb code generation.
Ruling: Partition nearest labelled ancestors into disjoint native buckets, leaving unclassified weight as other; keep heap/copy names heuristic — matched PDBs cannot make QPC residence exclusive CPU — cost: allocator-internal attribution remains approximate.
Ruling: Use13 baseline diagnoses then one prospectively frozen120-process comparison and unchanged ordinary CPU/resource gates — cost: more evidence collection and no second candidate in this slice if the gate fails.
Ruling: Keep public native hash/GUID certificates instead of executable/PDB/profiler cache contents, and require closed known lifetimes for certification — cost: independent PDB reconstruction is unavailable and an ambiguous failure may block publication while raw records remain retained.
Pre-flight: Task1 wire proof/model shape must stay compatible with old sidecars (remove a fake model field, do not add result fields). Task2 diagnostics feed Task3 replay through explicit scope order/kind/feature mappings. Native and allocation artifacts require disjoint exact feature lists. No shared runtime changes before the candidate diagnosis.
Task1: complete — real native/model proof shape regression RED invented source_digest → GREEN;13 comparison cases,14 protocol/source rejection cases and ordinary collector syntax/single-window framing pass. Canonical PR48 replay remains110 attempts/110 valid/12 native/132 increases with925 raw bytes unchanged. Only the derived current-tool certificate was repinned. Unreachable branch removal uses existing protocol coverage rather than a test that mirrors deleted code.
Task2 instrumentation: request-scope API test RED missing exports → GREEN; real tree/fallback/ownership values and exact8-row reconciliation pass, including all-feature coexistence. Native protocol17 and nearest-project-ancestor/other/schedule10 cases RED missing module → GREEN. Exact feature/origin/debug separation21, start-bound21 cases pass. Label-only/default builds and combined-feature Clippy pass. Portable sampler installer/extractor/11 x64 executable-DLL pins verified without installation.
Task2: D1b2abc6524a27ee55b4f17edcd59e265bfe2484a frozen before native/request diagnosis; no runtime optimization selected yet. Diagnosis build variants native-control/native/builder-requests use separate exact features, shared physical source/cache and original consumer_native PDB provenance.
Task2:13/13 diagnosis captures completed (4 native control/labelled +9 requests), no failed/retried/excluded pilot. Child-finish35% sampled residence and72% requests identify the next hotspot; metadata-dense leaf payload500000/500023 requests stays documented. Candidate chosen only now: one-child nonspilled Vec finalization specialization, preserving all allocations/representations and other paths; prospective120 comparison frozen before code.
Ruling: The canonical deep controls use12 quote levels and all nine fixtures have zero depth16+ deep-push scope counts; retain deeper semantic tests but make no depth16+ performance claim — cost: deep-tail performance remains outside this measurement cohort.
Task3 candidate: single-child owned payload/buffer reuse test RED missing finish_single → GREEN; default Markdown all-target, all-feature library/request scope tests and combined-feature Clippy pass. Candidate changes only nonspilled1-child finalization; other/legacy paths unchanged.
Validation refinement before comparison capture: synthetic protocol model had allocator activity in an uncalled deep scope. Corrected model and added no-op scope regression RED accepted impossible counts → GREEN; actual9 diagnosis records already satisfy the stronger rule and remain unchanged. Runtime D/E and prospective schedule unchanged; only metadata validation controller advances.
Replay model progress: recovery/raw framing32, native/request arithmetic17, completed-native-failure5 and all-attempt history16 pass. Added RED accepted open sampler lifetime → GREEN; known sampler exit also bounds the next catalog admission. No tracked measurement source changes during comparison captures.
Task3 CPU gate:48/48 ordinary captures complete. Parse change -0.78125%/+2.1996616%, favorable2/0; constructor0%/+0.408998%, favorable0/1. Fixed gate rejects candidate. Finish every prospective resource/request/native capture before exact runtime/test restoration; do not tune or select a second candidate.
Documentation precision pending capture end:12 refers to quote levels, not maximum total AST depth; the authoritative observation is zero depth16+ child-push operations. Clarify the tracked prospective prose after the capture lease ends; no schedule, source or acceptance change.
Task3 resources: all36 existing resource captures complete; independent9-fixture semantic/allocation/retained/storage comparison passes. All18 builder-request comparison captures complete. Finish the4 native profiles; no tracked changes or extra candidates.
Task3: all120 comparison +13 diagnosis captures complete, no failed/rejected/retried/excluded capture. Candidate runtime and candidate-only test restored exactly to D1b2abc6; E4181c1f remains in Git. Twelve quote levels are now described precisely; no schedule or measurement changed.
Task3 replay: all133 attempts valid,8 native profiles,27 request profiles/216 scopes,1068 immutable raw files,954 deltas/all133 increases retained. Candidate rejected and buffered runtime/test restoration exact to D; all576 paired request fields unchanged. Workspace test/Clippy, all-feature assembly tests, separate labels/request feature Clippy and fmt pass. New protocol18/origin21/sequence21/buckets10/comparison17/recovery32/native9/pins4/failure5/history16/archive12 pass; canonical replay matches every table/verdict. Archive registration initially rejected split diagnosis groups; corrected derived cohort registration without changing copied raw bytes.
Compatibility: fresh historical stack75/74/8/80, growth204/106/8/133, secondpass168/167/18/199, consumer158/158/960/164 and native110/110/12/132 audits all pass. No historical raw/numeric table changed.
Final review970b6790: grade ALL findings and declined items BEFORE any fixes. No Critical. I1 Important: command can contradict frozen Cargo recipe; certify actual command/path/features once. I2 Important: actual started=false sampler failure loses zero identity; validate raw started/exit and normalize proven unstarted only. I3 Important: duplicate native READY can orphan first sampler; enforce state before launch/ack and deadline every iteration in both collectors. I4 Important: exact builder operation attribution underdetermined; independently bind depth/push/finish counts including deeper semantic input. I5 Important: archive drops completed exclusion decisions, so replacement publication breaks; preserve explicit reasons and interpreted gate inputs. I6 Important: path-dependent IO error prevents relocated failure replay; retain original reason but compare stable failure identity/member. All six enter ONE RED→GREEN fix pass, no re-review.
Final: minor (deferred): M1 native-hot.csv omits kind for control/labelled diagnosis rows; downstream consumers must infer build identity by row order. Add kind or sequence in a later slice.
Final: Ruling: Depth16+ performance remains unclaimed; nine frozen fixtures have no deep pushes while deeper semantics will be asserted in the operation regression — cost: deep-tail performance remains unmeasured.
Final: Ruling: Do not infer absolute label overhead, exclusive component CPU or physical-copy bytes from native residence/calibration — a reasonable user gets explicitly diagnostic weights — cost: those costs remain unresolved without different measurements.
Final: Ruling: Retain the public hash/GUID/module/sampler certificate contract without reconstructing original binaries/PDBs — collection checked the original pair — cost: offline independent PDB reconstruction remains unavailable.
Final: Ruling: Keep the single prospectively frozen Windows candidate and do not collect alternative candidates or other hosts in this slice — cost: no accepted speedup and host generality remains unknown.
Final: Ruling: Integrated editor speed, remaining Phase8 acceptance and Phase9 readiness stay separate; reports explicitly do not claim completion — cost: whole-editor benefit and release readiness remain unestablished.
Final: Ruling: Accept the reviewer's use of executor Rust/historical-audit evidence; those commands ran fresh and passed here, and the reviewer independently checked runtime restoration and new canonical replay — cost: historical/Rust validation has no second independent execution.
Final: Ruling: Draft PR, six exact-head jobs/24 steps, external proof and guarded cleanup follow the review/fix pass and must be observed before delivery — cost: hosted integration failures can still delay completion.
Final: fixed I1 — contradictory archived codegen-units command RED accepted → GREEN;91 exact command/recipe/artifact cases across13 real builds.
Final: fixed I2 — missing raw sampler decoder RED → GREEN;12 actual unstarted target/sampler shapes, reconstructed failed history and closed known-lifetime cases.
Final: fixed I3 — missing one-window/always-on guard helpers RED → GREEN;11 duplicate/out-of-order/instant-output deadline/memory/shutdown cases. Production collectors call transitions before launch/ACK and retain offending lines.
Final: fixed I4 — real child-finish plus total decrement RED accepted → GREEN;4 exact fixture event/depth/operation cases. Independent Rust event-depth walk verifies all9 frozen fixture rows;20-quote production assertion16 shallow/6 deep/16 finish.
Final: fixed I5 — missing explicit archival exclusion/gate helpers RED → GREEN;5 exclusion/replacement/preliminary-gate cases; shared actual publication path retains raw decision/reason and all attempts.
Final: fixed I6 — relocated missing profile.sleepy RED nonreproducible → GREEN;4 stable-relative-member and original-error cases across separate collection/archive directories.
Task3: complete implementation and ONE fix pass, no re-review. Final workspace373 tests/39 executables, all-feature100 tests/3 executables, separate-feature Clippy and fmt pass. All new protocol18/origin21/start21/buckets10/comparison17/recovery32/native9/pins4/failure5/history16/archive12 and final127 cases pass; deferred real-source model13/protocol14 pass; canonical133 valid/8 native/27 request/all133 increases unchanged. All production source equals D, all raw/numeric files equal review head. One Minor remains deferred; all seven declined items ruled on. Delivery still requires final-head6 jobs/24 steps and external proof before own-only cleanup.
