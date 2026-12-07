# Phase8 grapheme traversal and reveal grouping costs

Continue above Draft PR37/head4b5727bf0cd8a2ec388a8a37cc1a3e2d3b3154d0.
First make stages.csv columns deterministic and correct the prior CI tense.
Then measure the extra grapheme pass and reveal grouping in the actual host,
optimize measured work, and deliver a Draft above37 with exact-head CI.

## Approach

Reuse the windowless real LivePreviewState host and its separate ordinary CPU
and stats_alloc binaries. New wire protocol2 binds the new baseline policy,
detail scopes, numeric work counters and reveal retained capacity. Protocol1 and
native6 remain strict, with historical raw/source/environment pins intact.
The new baseline means PR37: exact grapheme pre-count, clone-free widgets and
the existing BTreeMap grouping. It must not silently select the prePR37 policy.

Executor choices under the standing inline/no-repeat-gates preference: compare
single-pass growing caret storage followed by compaction against the exact
pre-count, and sorted owner/delimiter entries with exactly sized group Vecs
against BTreeMap grouping. Shared-source APIs and public storage representation
changes add scope and are unnecessary. A scalar-count upper-bound reservation
can inflate giant combining lines, so it is not the default candidate.
Select the smallest candidate only after frozen baseline attribution; ledger
its transient-allocation/extra-sorting tradeoffs before implementation.

## Instrumentation and semantics

Feature-only detail observation splits caret preparation/materialization/
compaction and grouping's BTree or assign/sort/collect work. Numeric thread-local
counters record actual grapheme passes/bytes, emitted boundaries, owner lookups,
groups and delimiter capacity; these are logical work, not inferred CPU/heap.
Total mode has no nested handshakes. Inclusive stages are never summed twice.
Normal builds have no observer/counter lookup or runtime policy field.

Preserve group IDs, owner order, stable equal-range delimiter ordering, earliest
unowned fallback, SourceVisible/conceal/reveal/composition behavior, Unicode/CRLF,
empty/giant-line behavior, exact mapping/both affinities and Undo/Redo. A fresh
legacy/reference frame runs after root END. Source-changing edits still prepare
freshly. Retained reveal/caret/widget/display capacities are checked separately
from allocator requests and process peaks. No new packages, unsafe code, normal
core/parser APIs, default SIMD, release-recipe or system power/tracing changes.

## Evidence and delivery

Preserve rootCargo.lock A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87
and1588 earlier raw+162 PR37 raw+267 retained diagnostic files and all captured
source/environment pins. Current-tool pins may follow validator changes;
derived output may regenerate. New raw archives get Git -text before staging.
Owned roots/links/case-sensitive ancestry, newline-preserving logs, terminal
successful Cargo builds, allocation minima/inclusive bounds, all logical-state
proof agreement, lifetimes/CPU bounds and one atomic pair authority remain.

Capture separate complete12process CPU/allocation schedules, fixed guards90s/
1.5GB/5s, four10KB/100KB controls3samples/1warmup then reversed1MB total/stages
baseline/optimized blocks1sample/0warmup. Retain every attempted outcome without
replacement, censored acceptance or role/kind pooling. Keep a normal candidate
only if both allocation total pairs reduce requests and bytes, source/logical
work matches and retained capacities do not increase, and total CPU increases
at most31.25ms per pair and medians. CPU speedup additionally requires both
savings strictly>31.25ms and median reduction>=10%. Disclose every stage/wall/
transient/peak regression, not just the gate. Native6 bounded mapping smokes are
separate from the matched windowless CPU experiment.

Use the existing checkout/branchcodex/phase-08-grapheme-reveal-costs and only
target/phase-08-grapheme-reveal-costs scratch. One final fresh whole-branch
review, grade all findings/declines first, one Critical/Important TDD/full-suite
pass, defer minors/no re-review. Runtime/reference fixes repeat affected full
schedules while preserving originals. Push Draft above37/no merge; verify final
SHA push+PR threeOS sixjobs/four new named steps24results. Save external proof in
PR body without changing tested head. Collect all rulings/costs and deferred
minors before deleting only owned scratch after absolute/plan/no-link checks;
preserve all legacy target siblings/root lock.
