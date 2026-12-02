# Phase8 source-anchor and layout/reservation design (Slice15)

Continue from Draft33/e92040a in the existing checkout and inline workflow, with one final fresh whole-branch review and one Important/Critical RED→GREEN/full-suite pass. Publish a Draft above33 and verify the final head's six push/PR OS jobs. These execution preferences carry forward from the user's authorized continuation; the implementation choices below are the implementer's calls.

## Goal and constraints

Correct the two explicitly requested Slice14 report items: witness coverage is one geometry-loop visit per widget, with a shared immutable lookup in five consumers; present the four10KB/100KBcontrol medians and31.25ms quantization caveat. Then measure source-anchor mapping, layout and reservation internals, retaining a production optimization only after a complete matched native experiment.

Preserve root untracked Cargo.lock A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87, every historical raw byte, Rust1.90 and PowerShell7.3/.NET7+. No new dependencies, Rust unsafe, parser/default SIMD/release recipe/global tracing/power/affinity changes. Internal insertion/present return does not certify native OS input, IME, pixels, physical presentation, scheduler causes or other machines/workloads.

## Evidence and approaches

Slice14 indexed stage pair0 records about1242.812ms anchor-map helper wall,2250ms layout-refresh UI CPU and812.5ms reservation UI CPU. Inclusive regions must not be summed. Inspection finds repeated reservation-vector freshness comparisons, linear reservation-offset conversion, reservation-to-widget searches, repeated insertion into display text and per-table/callout source flattening. These are hypotheses, not measured attribution.

Approach1: host-local immutable ownership/ordered lookup and per-operation source reuse, preserving projection/caret/layout behavior. Approach2: persistent geometry/layout caches, requiring additional revision/selection/composition/viewport/asset invalidation. Approach3: change public projection or parser algorithms first. Choose1 only for bottlenecks confirmed by baseline probes: it changes the least ownership state;2 and3 remain later work.

Potential candidates, subject to measurements: constant-time reservation identity while preserving value-equivalent cache reuse; binary reservation-offset lookup with exact Before/After boundaries; first-match-preserving widget reservation lookup and single-pass newline construction; one lazily flattened source per reservation collection. Keep the original algorithms available only for native baseline comparison and independent post-counter references. No render index or source cache survives its immutable operation lifetime.

## Protocol4 and probe contract

Record the owned process's actual exit FILETIME after exit, with creation identity checked, outside every measured root. Read capture timestamps as raw JSON strings to preserve fractional precision. New archives use actual creation/exit endpoints for non-overlap and CPU/lifetime bounds; historical endpoints are not reconstructed. A failed query or incoherent wall clock cannot certify a new capture.

Retain the Slice14 display-line index in both policies. Protocol4 adds anchor_layout=baseline|optimized to capture/metadata/hello and fixes preparation=indexed. Initially expose baseline only. Root end acknowledgement still precedes every semantic/reference/context evaluation and diagnostic output. Every final reset present gates next/done. No per-widget pipe message.

Split layout_refresh into live_refresh, optional reflow-before, display copy, optional buffer update/reflow-after, caret mapping, optional shaping/viewport restore, caret geometry and IME-area scopes. live_refresh may contain the ordered six parser scopes plus reservation-overlay construction, composition-only overlay construction, or no children. Reservation-overlay construction has match and splice children. widget_reservations has collect and commit children. First render text preparation and valid surface retries remain mandatory/ordered.

preparation.csv retains its11-column wire shape. Each root frame emits nine ordered work rows then its mapping proof: anchor_map, anchor_cursor, anchor_runs, map_check, map_endpoint, map_reservation, map_composition, reservation_source, overlay_lookup. Four map sub-timers run only inside the render anchor_map scope and are sequential/inclusive within it. map_check/map_reservation units describe reservation entries presented to the operation, not claimed element comparisons; endpoint/composition/map/runs units are zero. reservation_source records actual flatten calls/bytes; overlay_lookup records baseline widget comparisons or candidate index visits/lookups, with explicit different unit labels. Total role emits nine zero rows. Reset emits only proof. Bounds tie each work group to its own enclosing phases; do not add parent and child times.

The actual geometry-loop witness is hashed after timing. Its reference uses legacy source mapping and reservation overlay behavior for the changed host algorithms, alongside an independent streaming LF cursor reference and current shaped buffer. Fresh expected display also uses baseline reservation construction. Production projection/caret rules and shaping remain shared and are identified as such. Full source/display/caret/viewport/scroll/reservation/reset checks remain required.

Historical protocol1/2/3 readers, graphs and raw archives stay distinct and strict. New data cannot be relabeled to omit mandatory fields/work/proof. New archive ownership uses its own marker and fixed schedule paths, before any invalidation, so an old archive or unrelated directory is never cleanup authority. Current tools and frozen producer/raw identities remain separate.

## Native acceptance and delivery

One committed, clean frozen feature-enabled executable serves both policies. Sequential capture without concurrent builds/tests: four10KB/100KB total controls,3samples/1edit warmup; eight1MB processes in two reversed blocks × total/stages × baseline/optimized,1sample/0edit warmups. Preserve all adverse outcomes. Guards90s/1.5GB/5s shutdown grace remain unchanged. No selective rerun/promotion or producer pooling.

Retain the combined optimization only if all12processes complete with matching logical-point context/source/display/widget proof, both total-role UI CPU pair savings exceed31.25ms, and median total-role UI CPU reduction is at least10%. Otherwise remove unproven default changes and publish the failed gate. Report small controls, nested observations, source/work units, allocation/ownership tradeoffs and remaining costs; do not infer warmed or universal gains.

Validate Unicode/affinity/reservation boundaries, duplicate range/first-match order, selection/composition/history/asset/viewport transitions, stale identity and value-equivalent reuse; strict scope/work/identity/order/guard/rollback/downgrade models; real native smokes and matched archive; default/all/native/static/vendor/public/docs and existing portable suites. One fresh final review; one major-finding TDD/full-suite pass; defer only new minors. Record exact-head hosted CI in PR body, collect all rulings/minors, then delete only target/phase-08-anchor-layout.
