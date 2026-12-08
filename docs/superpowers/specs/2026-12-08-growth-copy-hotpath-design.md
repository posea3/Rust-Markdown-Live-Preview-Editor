# Phase8 growth/copy hot-path design

Continue above DraftPR43/head07962559ade1c28fe1027c80a16e6ed9f266f57a;
existing checkout/inline, one final fresh strongest reviewer, one Important/Critical
TDD/full-suite pass, new Minors deferred. Draft above43/no merge. Exact final-head
push+PR Windows/macOS/Ubuntu6jobs/24newsteps externally attested before guarded
own cleanup. Own target/phase-08-growth-copy-hotpath. Preserve all older raw,
source/environment evidence, sibling roots and root Cargo.lock
A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87.

Fix two requested PR43 minors first: explicitly label copy shares as a symbol-name
heuristic including clone/iterator-adapter false positives; provide safe, exact
frozen55e83419e987c37d5762ba9847c6e614bb3536c6 builder/CPU/allocation command trio
without staging/committing or replacing canonical evidence.

## Approaches and calls

Previous cold reservation/inlining failed both CPU gates and was reverted.
Input-density preallocation conflicts with sparse/single-line allocation bounds.
Choose a bounded segmented node store at actual capacity growth: Vec below16384
slots, then15 inline Vec descriptors. Preserve the128-initial and midpoint/power2
logical capacity ladder, stable TreeIndex values, Node48/Metadata88/OpenNode56,
public normal/const/value/ownership APIs, Rust1.90 and PS7.3/.NET7+. No unsafe,
new dependency, default SIMD, product release config or system setting changes.
This is the implementer's experimental choice, not an asserted improvement.

Each later segment allocates only the difference between old and new logical
capacity, leaving existing nodes at their addresses. Indexing uses a first-Vec
fast path and power-of-two/midpoint address mapping. The normal extra descriptor
storage plus existing3584-byte child scratch must stay<=4096 on64bit. No heap
directory. After exhausting15 tail descriptors, rebuild once into a contiguous
Vec at the same target capacity and retain the original contiguous policy for
later growth. This fallback may request additional cumulative bytes; bound its
temporary live slots by old+target and disclose it. Test scaled boundaries rather
than allocating hundreds of MB just to trigger fallback. Clone retains Vec's
owned-value behavior; pop, mutation, reuse and drop must preserve every element.

Existing growth census fields retain their meanings: logical growth calls,
address-change/live-relocation upper bounds, and final requested capacity bytes
(the existing field stores final capacity*node size, not a cumulative sum). The
sum of live node backing across segments must equal the reported capacity bytes.
No physical-copy-byte or exclusive per-function CPU claim. Allocator requests/
bytes are independently measured; symbol profiles use separate opt3/debug1
producers and symbol-name category heuristics.

## Experiment and acceptance

Freeze baseline07962559 versus candidate after TDD/full verification. Reuse
schema2 compiler/target/release/tool/PDB identity and owned ancestor/link guards,
with new task-specific entry points; do not weaken old collectors or authorities.
Keep normal CPU, allocator/growth diagnostics and native sampling separate.

Fixed CPU schedule before capture:1MB then10MB, parseN16 thenconstructorN32,
three ABBA cycles each (baseline,candidate,candidate,baseline), one warmup:
48processes. Seven other fixtures get one baseline/candidate parseN16 pair:
14small/control observations, not statistical evidence. Nine fixture pairs use
allocationN1/warm1 and growthN1/warm0:36processes. Eight separate native profiles
cover baseline/candidate x1MB/10MB xparse/constructor, N64/warm1,3seconds; existing
>=100samples/>=0.2taggedseconds/<=5%unresolved application weight gates apply.
Total106workload attempts if all complete, plus any failures/retries retained.
No compiler/sampler concurrent with normal CPU batches. No historical pooling.

Accept only>=3% median paired-cycle ordinary parse CPU reduction at BOTH sizes,
>=2/3 favorable cycles each; constructor must not have median CPU regression and
must favor candidate in>=2/3cycles at both sizes. Nine fixture allocation requests/
bytes, project backing/String censuses and vendor logical retained slots cannot
increase. Syntax/source proofs stay exact; combined scratch<=4096. All observed
CPU user/kernel/total, work wall, collector elapsed, peak and native-category
increases remain published even on acceptance. These are operational gates, not
statistical/whole-editor claims. Reject/revert unsupported candidates and preserve
their complete data. Do not tune thresholds after observing results in this slice.

## Evidence and delivery

Publish immutable task-only source/recipe/lock/tool/binary/PDB identities, original
wire/process/CPU/profile data, failed/recovered attempts, independent fixed raw
inventory, complete comparisons and every positive delta. Old protocols and
captures remain unchanged; only current-tool/derived certificates may repin if
the shared implementation changes. Four new cross-platform CI steps: Growth copy
protocol regressions / Growth copy acceptance models / Growth copy archive
regressions / Growth copy canonical evidence audit. Document remaining Phase8
acceptance/integration work. Collect exhaustive rulings/costs and deferred minors
in the final report before own scratch deletion; keep the checkout for PR work.
