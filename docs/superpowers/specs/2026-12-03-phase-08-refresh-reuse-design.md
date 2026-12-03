# Phase8 reservation-only refresh reuse design (Slice16)

Continue from Draft34/e383864 in the existing checkout with native inline execution, one final fresh whole-branch review, one Important/Critical RED→GREEN/full-suite pass, a Draft above34 and exact-head six-job push/PR CI. These are established execution preferences; technical choices below are the implementer's calls within the requested slice.

## Goal and constraints

Measure the second live refresh after widget reservations change, then reuse its unchanged parse/projection/caret-stop work while preserving display, mapping, reflow, composition and invalidation behavior. Slice15's corrected optimized stage pair0 still has two parse/projection/caret-stop builds per edit and359.375ms live-refresh UI CPU. Those inclusive observations motivate this work but are not this slice's matched baseline.

Preserve root untracked Cargo.lock A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87, every historical raw byte, Rust1.90 and PowerShell7.3/.NET7+. No new dependencies, unsafe Rust, public parser/core API, default SIMD, release recipe, global tracing, power or affinity changes. Source, selection and composition are owned by the existing one-session native host; this does not introduce a cache transferable between independent sessions.

## Approaches and ownership

1. Transfer the current live frame, retaining its owned projection and caret stops, and rebuild only reservation/composition display overlays when the original keys are unchanged. Capture reflow-before while the old overlay still exists. This is the chosen narrow approach: no new shared ownership or retained parser tree.
2. Share an immutable parsed/projection basis through Arc between old/new frames. This simplifies before/after coexistence but adds an allocation and broad field refactoring to every rebuild.
3. Cache parser/projection work across edits or background tasks. This requires new revision reconciliation and is outside this reservation-only slice.

The reuse guard requires exact document revision, SelectionSet and CompositionKey equality, a valid Projected projection and different normalized reservations. Session edits, Undo, selection/reveal changes and simultaneous composition changes fall back to a full build. Existing composition-only behavior remains separate. Equal normalized reservations retain existing unchanged behavior.

Take the eligible frame out of state before rebuilding its display. Compute a same-source ReflowAnchor and old display offset from its projection/stops/old overlay; after replacing reservations/key and rebuilding overlays, compute the new display offset. Composition overlays preserve the existing absence of reflow. On any reconstruction error leave frame=None, matching the full-build failure contract. On success restore the frame. Asset/viewport changes still recompute reservations, overlays, buffer and layout as needed; no geometry/source cache is added.

## Protocol5 attribution

Keep preparation=indexed and anchor_layout=optimized for both policies. The hello, capture and observed metadata bind refresh_reuse=baseline|optimized. Initially only baseline is exposed; add optimized with the candidate. Formal protocol identity remains bound to the hashed frozen native source handshake. Historical protocols1/2/3/4 remain strict and separate; new data cannot be relabeled to omit the policy or extra work.

Keep the protocol4 CPU scope hierarchy: each live_refresh contains either the ordered six parse/scan/blocks/delimiters/projection/caret_stops scopes and overlay_build, overlay_build alone, or no children. Add five mutually exclusive deferred work groups after the existing nine: refresh_build, reservation_rebuild, reservation_reuse, composition_reuse, refresh_unchanged. Each records calls and inclusive helper wall, with units=0. They run only within their own active live_refresh parent and measured root; total role emits14zero rows. No per-refresh or per-widget IPC is added inside a timed root. Root end acknowledgement precedes semantic/reference/context work and diagnostics.

In stage mode, the five call counts sum to live_refresh scopes. refresh_build+reservation_rebuild equals each of the six parser-stage counts; those plus reservation_reuse+composition_reuse equals overlay_build count. All five helper walls together fit their enclosing live_refresh wall and enclose its direct parser/overlay child walls, with1us allowance. Baseline cannot emit reservation_reuse; optimized cannot emit reservation_rebuild. Validate exact14row order, cardinality, identities, zero/overflow/parent/wall relationships and mapping/reset proof. Retain nine original anchor work checks unchanged through a shared row validator; their protocol4 file entry point remains strict.

The report separates first/second refresh CPU scopes and branch helper wall, rebuild/reuse counts and remaining work. It never sums inclusive CPU and helper wall. Post-timing reference retains a fresh full-build baseline frame through display/widget/offset proof; it never invokes reuse. Existing caret/source/display/reservation/viewport/scroll/reset peer checks remain mandatory.

## Experiment, acceptance and delivery

One committed clean frozen executable serves both policies, with existing optimized anchor algorithms fixed. Capture sequentially with no concurrent builds/tests: four10KB/100KB total controls (3samples/1edit warmup), then two reversed blocks × total/stages × baseline/optimized at1MB (1sample/0edit warmups). Preserve all12outcomes. Guards stay90s/1.5GB/5s shutdown grace; do not selectively replace outcomes or pool producers/roles.

Retain the normal optimization only if all12processes complete with exact current/reference and logical-peer proofs, both total-role UI CPU pair savings exceed31.25ms and median total-role UI CPU reduction is at least10%. Both stage pairs must also exercise the target: equal positive fresh-build counts, equal positive baseline reservation-rebuild versus candidate reservation-reuse counts, no opposite-policy branch and no composition reuse. This ties the measured benefit to the requested path; differing natural render activity can make the gate fail. Otherwise remove the normal default change and report the failed gate. Report host/scenario, small controls and counter granularity, transient memory/ownership costs and limitations. Internal insertion/present return does not establish OS keyboard/IME input, pixels, physical presentation, GPU duration, scheduler causes or universal gains.

New archive ownership uses its own marker and fixed destinations before invalidating any derived output. Source, binary, lock, current tools and every raw outcome are pinned separately. Copy-based regressions consume verbatim markers/tool pins and run before any direct reanalysis of the same source. Expected failing subprocesses preserve the CI caller's exit code; owned hidden marker fixtures use Force.

Test literal output/mapping/reflow against a fresh full build and differentially across reservation add/change/remove/A→B→A, Unicode/CRLF/duplicate ranges/affinity boundaries, stale revision/Undo/selections, preedit/commit/cancel, rejected reconstruction, asset-like reservation changes, resize/scroll and native surface retries. Verify default/all/native/static/vendor/public/docs and old/new portable archives. After one final review/fix pass, publish a Draft above34, verify both exact-head CI runs and all six jobs/new steps, record external results in its body, collect every ruling/minor and remove only target/phase-08-refresh-reuse.
