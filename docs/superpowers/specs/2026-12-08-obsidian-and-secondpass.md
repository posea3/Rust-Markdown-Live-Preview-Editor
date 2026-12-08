# Obsidian integration and second-pass CPU design

User authorizes review of external ff95f64d10f58f64be1a0b2cd7faf4da35b1eda6
above integrated main0bbddccc4eee87eb2844815f116bcdfe0a28c450, integration of
valid fixes into main, then two deferred capture fixes and the next Phase8 slice.
Use existing checkout/inline implementation without approval menus. Root lockA05
and unrelated work/siblings remain unchanged. Own scratch is
target/phase-08-contiguous-secondpass. No unsafe/dependency/system changes.

## Main integration

Preserve the external commit. Keep genuine literal-opener recovery and one-line
wiki parsing, but restore outside-opener pairing with literal closers, consume
wiki delimiters monotonically and cache line boundaries. A deterministic test
counts logical searched prefixes (test-only, not physical bytes/CPU), covering
ordinary and nested wiki runs inside/outside code. Math protection is Obsidian
specific; the published generic MarkdownText/AllSource contract remains intact.
Verify a real tab/list absolute-range failure on the base algorithm; space-only
cases that already passed are not a credited fix. Preserve diagnostics for
complete protected candidates where the existing core filter provides them.

One fresh strongest pre-main reviewer has graded four Important findings;
fix them with RED→GREEN and full-suite verification, defer Minors, no re-review.
Create a reviewable PR, verify exact-head CI, merge only this reviewed change,
then check integrated main CI before the next objective. Do not rewrite the
external branch. Record all judgments/costs and reviewer declines.

## Capture fixes and performance

StartSequence must be1..group-count and fail before output or workload launch.
Run IDs remain unique for all attempts; PID/creation identity applies only when
a process exists, so multiple failed starts with0/0 are retained independently.
Tests must reproduce both defects before implementation. Preserve all prior raw
source/environment/process evidence; current-tool/derived certificates alone may
repin when shared helpers change.

Freeze the corrected integrated main as the new performance baseline. First
inspect continuous node access and event/second-pass profiles; separately record
constructor, event consumption, consumer/build/drop and complete parse costs.
Do not infer exclusive CPU by subtracting unrelated batches or wall clocks.
Choose one bounded candidate only after diagnosis, then write its prospective
capture plan/gates before normal comparison. Keep ordinary feature-off CPU,
allocator diagnostics and native sampling separate. Require exact syntax/source
proofs and non-increasing retained/allocation budgets over nine fixtures; accept
only >=3% median complete-parse CPU reduction at both1MB/10MB with >=2/3 favorable
ABBA cycles, and no constructor median regression. Reject/revert otherwise.
No pooling, threshold fishing, default SIMD or whole-editor speedup claims.

The performance objective has one fresh strongest final review, one Important
TDD/full-suite fix pass, deferred Minors, Draft PR/no automatic performance merge,
exact-head push+PR six jobs and all new steps checked externally before guarded
own-only cleanup. The separately authorized correctness PR is merged first.
