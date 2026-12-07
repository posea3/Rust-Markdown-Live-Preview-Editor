# Phase 8 first-refresh source preparation and invalidation

Continue Slice 16 above Draft PR35/head4e6ec827af9c1a0a0548e1536a711675b5e92a54. Correct the development-diagnostic preservation wording. Measure semantic source preparation and invalidation in the first live refresh, then eliminate repeated preparation when only selection/reveal changes at the same source revision.

## Scope and approaches

The host currently prepares a DocumentSnapshot, syntax, extension scan, blocks and delimiters on every frame-key miss. Source preparation is independent of selection, but projection/reveal and caret stops are not. Text edits must prepare the new revision. Slice16 already reuses the projection for reservation-only changes.

Executor choice under the standing inline/no-repeat-gates preference: retain one owned PreparedSource bundle per existing session owner and revision, then rebuild projection/stops/overlays for selection changes. This avoids public core/parser APIs and AST clones/extra Arc allocation. Keep the current full-build reference independent. A borrowed-source API would change the core/parser boundary; incremental parsing/background work needs a larger revision-reconciliation design. Both remain separate work.

The bundle owns DocumentSnapshot, SyntaxSnapshot, ExtensionSet/ExtensionSnapshot, BlockSnapshot and DelimiterSnapshot. Validate current revision, source byte length and parsed status. Projection uses build_with_current_extensions against the bundle's scanner configuration. The host's Obsidian scanner factory and dialect are fixed; no cross-session or dynamic-registry cache sharing is introduced. Keep only one bundle; release a stale revision before preparing its replacement, while retaining the old projection only as needed for reflow. Source data is retained by value, with no cloned tree or new shared basis Arc.

On any refresh error invalidate frame and prepared source. Do not retain source for a raw-fallback projection. Undo/Redo and source changes invalidate by monotonically changing revision. Selection/reveal, affinity and temporary composition must produce the same display/widgets/mapping/reflow as fresh preparation. Existing reservation/composition reuse stays separate.

This measures preparation of semantic artifacts, not isolated rope-flattening allocation counts. Instrument snapshot acquisition, source checks, preparation, reuse and release. Individual source.text copies remain inside their existing phases; do not invent per-copy CPU evidence.

## Native protocol6

Both policies fix preparation=indexed, anchor_layout=optimized and refresh_reuse=optimized. Add observed first_refresh=baseline|optimized and action=edit|selection identities to hello, capture and metadata. An edit inserts x at source0 and resets with Undo; a selection action moves the caret0→1 without editing text and resets to0 without Undo. Both must render/verify reset before another action or done. Fresh references use known original/edited source and expected caret; source/cache state is never the reference.

Keep existing CPU stages. Allow a live refresh's direct children to be six full stages+overlay, projection+caret_stops+overlay, overlay only, or none. Historical graphs remain strict by default. Preserve original14ordered work groups, append source_prepare,source_reuse,source_release,source_snapshot,source_check,refresh_projection (20rows,11columns). The six refresh branches sum to live-refresh count; full preparation matches parse/scan/blocks/delimiters, preparation+projection-only matches projection/caret stops, and those plus reservation/composition reuse match overlay. Validate separate structural-class wall bounds and unchanged total-role zero work.

Source check counts every full/projection-only frame construction. Source prepare/snapshot count full preparations; reuse counts projection-only builds. Byte units identify the input document, not allocated bytes. Baseline releases each prepared bundle within the build. Optimized startup retains it, a source edit releases the previous revision before preparation, and same-revision selection reuses it. Release measures the fully prepared bundle, not partial construction cleanup. Deferred timers stay inside the root/live parent, include no per-call IPC and are reported only after root-end acknowledgement. Account for nested/inclusive helpers without adding them.

## Experiments and gates

One clean committed executable serves both policies. Capture a complete12-process schedule separately for action=selection and action=edit: four10KB/100KB total controls (3samples/1edit warmup), then two reversed blocks × total/stages × policies at1MB (1sample/0edit warmups). Guards90s/1.5GB/5s stay fixed. No concurrent builds/tests, replacements, producer/role/action pooling or censored acceptance.

Selection is a warm-revision workload: startup/reset establishes the prepared source before the measured caret change. Retain the normal optimization only if all12complete, each total-role saving>31.25ms, median reduction>=10%, and both stage pairs prove matching positive projection/stops builds with baseline preparations versus optimized reuse, no optimized source preparation in the measured selection frame. Report cold/source-changing behavior separately.

The separate edit experiment must complete all12 with fresh preparation in the first refresh under both policies. Validate matching projection/frame work, proper old-revision release and no stale cache hit in that first refresh. Other same-revision refreshes in the root may reuse legitimately. Require each total pair and the medians to avoid a UI CPU increase greater than31.25ms; this is an explicitly separate non-regression control, not a relaxed speedup gate. If either gate fails, remove the normal cache default and preserve/report every outcome.

Measure peak/lifetime memory and CPU; cache retention may increase memory and teardown cost. No universal wall, allocation, OS IME, pixel, GPU-duration or physical-presentation claim. Archive both complete experiments separately with unique ownership, source/binary/lock/current-tool/raw bindings and exact action identities. Protect raw bytes with Git -text before staging. Old source/raw/environment pins never change; only current-tool pins may follow validator edits.

## Delivery

Native inline execution in the current checkout and one codex branch; own scratch target/phase-08-first-refresh. Preserve untracked rootCargo.lock SHA256 A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87 and all1324historical raw pins. No dependencies/unsafe/public normal core-parser API/defaultSIMD/release/global tracing/power/affinity changes.

One final fresh whole-branch reviewer; sort Critical/Important/Minor/declined before one TDD/full-suite fix pass, no re-review. Runtime/reference fixes require a full new affected experiment with old outcomes retained. Commit/push/Draft above35, no merge, verify exact final-head push+PR threeOS sixjobs/fournewsteps each. Record external proof in PR body without changing tested head. Collect every ruling/deferred minor, then remove only owned scratch with boundary/ledger/no-link checks; preserve legacy target siblings and root lock.
