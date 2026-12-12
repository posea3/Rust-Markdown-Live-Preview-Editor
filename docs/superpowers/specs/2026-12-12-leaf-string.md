# Owned storage design and leaf String CPU attribution

Continue from unmerged PR50 head ef682a20706ab565d28bb80df9904acd7bb1e3ac on
codex/phase-08-leaf-string. Preserve the existing inline execution/menu opt-out.
No merge is authorized. Keep all previous raw evidence, source history and lock.

## Contract and approaches

Keep `children() -> &[SyntaxNode]`, `metadata() -> &SyntaxMetadata`, owned public
Strings, independent clone ownership, values/ranges/Debug/fallbacks and Send/Sync.
No unsafe code, dependencies, shared nonempty Strings, lazy allocating getters or
replacement indexed public tree. Existing diagnostic APIs/wire/archives remain.

Compare private Box-slice child backing with current Vec: measure the concrete
layout and allocator effects of converting exact/slack backing across nine real
fixtures. Smaller headers do not justify extra shrink requests. Inline recursive
nodes have infinite size; boxed per-node/Vec headers add requests; shared arenas
or compact String views violate the existing reference/ownership contract. Keep
the production representation unless every independent request/backing budget
passes. This slice delivers a concrete compatibility/cost design, not a promised
representation replacement.

For String attribution, replace the disappearing diagnostic tail wrapper with
borrowed/inlined/boxed boundaries that perform observable post-call consumption
only under a new label feature. Preserve residual String and all other weights.
Separately measure the actual production conversion operation and metadata-node
construction in dedicated feature-only CPU kernels; do not infer one by
subtracting wall/native weights. Default builds have no labels/barriers/counters.

## Measurement

Use Windows64, PowerShell7.3+, pinned Rust/Cargo1.90 and lockSHA
A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87.
Native controls/labels keep mixed1MB16/10MB1/metadata-dense8,3seconds/100 samples/
0.2 tagged seconds/5% unresolved,1second attach,90second deadline,1.5GB peak and
5second cleanup. Match original PE/PDB basename, bytes/GUID+age, tools/modules,
source/controller/recipe/exact Cargo arguments and closed known lifetimes.

Direct CPU string uses mixed1MB1024, mixed10MB128 and metadata-dense16 batches;
metadata uses512/64/8 to keep retained node+box+input backing below the unchanged
memory guard. Report actual work counts and per-leaf CPU alongside raw CPU;
the routes have different batch sizes and are never compared by subtraction.
Prepare exact CowStr representation copies and output
capacity before READY; measure only production work; retain outputs until ACK;
validate source/options/events/default tree and independently expected leaf
values/ranges/counts/digests. Boxed short values must stay Boxed when copied.
One warmup uses a separate small batch. CPU kernels have no labels/counters.

Freeze instrumentation D before21 intended diagnoses:6 native controls/labels,
9 existing detailed allocator fixtures,6 direct CPU routes (3fixtures x2routes).
After complete diagnosis choose ONE evidence-grounded candidate and freeze194
comparison captures BEFORE its code:48 ordinary CPU,14 controls,36 resources,
18 requests,72 direct CPU (3 ABBA cycles per3fixtures x2routes) and6 native.
Keep every failed/rejected/excluded/retried attempt and exact error/lifetime.
Do not pool diagnosis, hide increases, tune thresholds or try a second candidate.

Acceptance remains >=3% median paired ordinary parse CPU reduction at BOTH mixed
sizes with>=2/3 favorable cycles each; constructor median nonregression and>=2/3
wins; all nine independent semantic/source/allocation/retained/storage budgets
nonincreasing. Direct kernels/native/scopes are diagnostic and cannot override
the complete-parse gate. Restore rejected runtime and candidate-only tests
exactly to D, preserving candidate Git source.

## Delivery

Own only target/phase-08-leaf-string with a fixed owner/marker/sibling snapshot.
Archive all raw/source/tool/PDB certificates and schedules; canonical replay
reconstructs every table/verdict and all positive deltas. Keep independent leaf
representation/count authority, strict malformed wire/guards/feature/command/
failure/exclusion/relocation models. Add four named CI steps. One fresh read-only
final reviewer; grade all findings and declined items before one Important/
Critical RED-to-GREEN fix pass; defer new Minors. Commit/push a Draft PR stacked
on PR50 while unmerged, verify six exact-head jobs/24 new steps and external
proof before guarded own-only cleanup. No post-proof source commit or merge.
