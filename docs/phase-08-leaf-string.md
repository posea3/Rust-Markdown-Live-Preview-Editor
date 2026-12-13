# Phase 8 — owned storage and leaf String CPU

The owned metadata inlining candidate misses the fixed complete-parse CPU gate.
Median paired parse CPU increases 3.94%/2.86% at 1MB/10MB; all nine independent
resource budgets pass. The permanent result is the compatible storage cost
design and separate String/metadata measurement, with no claimed parser or
whole-editor speedup.

## Owned storage contract and measured design

Public child slices, metadata references, owned nonempty Strings, clone
independence, ranges,Debug and fallback behavior remain. The concrete recursive
Box-slice model reduces the64-bit node header48→40 bytes, but adds8621/86207
shrink requests at mixed1MB/10MB. Eight of nine independent request budgets
would regress. Keep production Vec. The [compatibility/cost design](phase-08-owned-storage-design.md)
and [all nine model rows](phase-08-owned-storage-design.csv) distinguish projected
backing savings from actual model allocator calls; they do not claim an optimized
production AST or CPU speedup.

## Leaf attribution before candidate selection

Dca87b2e13c956f327f7ac1007f2785cba0e013e1 supplies21 valid diagnoses:6 native
control/labelled,9 allocator fixtures and6 operation CPU kernels. A post-call
marker preserves String frames and distinguishes borrowed/inlined/boxed code
against tail elimination and identical-code folding. Labels and counters stay
separate, and neither appears in ordinary CPU acceptance builds.

|Labelled input|Tagged residence (s)|Borrowed String|Boxed String|Leaf metadata|
|---|---:|---:|---:|---:|
|mixed-1mb,batch16|0.5288341|0|0.0020327|0.0061619|
|mixed-10mb,batch1|0.3004205|0|0|0.0040676|
|metadata-dense,batch8|0.5902363|0.1614942|0|0.2694603|

Borrowed String is27.36% of metadata-dense tagged residence; metadata is45.65%.
These are disjoint sampled QPC partitions, not exclusive CPU. All six native
diagnoses have zero unresolved application residence. All control→labelled CPU,
wall,peak and weight changes are retained separately; single-pair differences
cannot establish exact instrumentation overhead or physical-copy traffic.

The independent source census finds mixed leaf inputs entirely Boxed
(4310/43103 at1MB/10MB), so converting them transfers ownership without a new
String request. Metadata-dense has250000 Borrowed one-byte inputs and250000
String allocations. All nine fixtures have zero Inlined leaf inputs; synthetic
tests exercise those ownership semantics without claiming Inlined performance.

|Baseline dedicated operation|String batch|String CPU ns/leaf|Metadata batch|Metadata CPU ns/leaf|
|---|---:|---:|---:|---:|
|mixed-1mb|1024|14.1613|512|106.2097|
|mixed-10mb|128|14.1603|64|113.2824|
|metadata-dense|16|58.59375|8|109.375|

Even with zero observed10MB Boxed String weight, its dedicated process records
positive conversion CPU. A missing sampled label is not zero cost. Direct
kernels call the production conversion and metadata construction operations;
they include their loop/output stores and use different batches. They do not
form an exact additive/subtractive decomposition of full-build CPU. The initial
single processes and Windows CPU-timer quantization limit precision; the fixed
comparison repeats three ABBA cycles per fixture/route. Direct peaks are below
649MB under the unchanged1.5GB guard.

Preparation preserves exact CowStr representation: normal cloning of a short
Boxed value would turn it into Inlined. Inputs/output capacity/default-tree and
leaf proofs are prepared before READY; conversion or metadata construction alone
runs inside the window, outputs stay live until ACK, and hashing/destruction are
outside. Source/options/raw events/default tree plus independently encoded
leaf kind/range/UTF-8/count/digest are bound to every direct result.

## Single candidate and fixed comparison

Candidate Eae0dec41af563d0ff3741df01c3b10d44f17100b exposes the existing owned
metadata classification/boxing body and CommonMetadata classifier through
inlining across the pinned16 codegen units. Constant variants can fold their
classification and avoid call/temporary overhead. The native with_metadata label
boundary stays. Metadata construction exceeds conversion CPU in the dedicated
kernels, while public owned storage prevents removing nonempty String ownership.
This is one candidate; no unsafe/dependencies/public layout or allocation
semantics change. Its owned-move/canonical-empty regression observed RED before
the helper existed, then full default/all-feature/Clippy GREEN.

The [prospective experiment](phase-08-leaf-string-experiment.md) commits194
comparison captures before code:48 ordinary CPU,14 controls,36 resources,
18 requests,72 direct CPU and6 native, after21 diagnoses. Ordinary parse16/
constructor32 and unchanged complete-parse/constructor/nine-resource gates alone
decide acceptance. Direct/native/scope improvements cannot override that gate.
Every increase and failed/rejected/retried/excluded history stays visible.

|Ordinary CPU gate|Median paired CPU change|Favorable cycles|Gate|
|---|---:|---:|---|
|parse,1MB|+3.937008%|0/3|fail|
|parse,10MB|+2.857143%|1/3|fail|
|constructor,1MB|+1.851852%|0/3|fail|
|constructor,10MB|+2.120891%|0/3|fail|

All nine resource budgets pass without relaxing requests, retained backing or
semantic/source proofs. The whole-parse CPU result rejects E regardless of
isolated kernel or native changes. These measurements establish a regression
under this build/fixture protocol, not a unique microarchitectural cause.

The dedicated kernels give the following median paired CPU changes. These
diagnostic improvements do not reverse the complete-parser regression.

|Fixture|String conversion|Favorable cycles|Metadata node|Favorable cycles|
|---|---:|---:|---:|---:|
|mixed-1mb|−9.090909%|2/3|−6.25%|2/3|
|mixed-10mb|−7.692308%|2/3|−5%|2/3|
|metadata-dense|+3.571429%|0/3|−3.703704%|2/3|

String conversion source is unchanged by E, yet its direct results also vary.
This underlines the loop/layout/context and timer limitations; it does not
establish a unique cause or exclusive component CPU savings. All1152 paired
allocator-scope fields are unchanged. No second candidate or tuned gate follows.

The [immutable evidence](performance/2026-12-12-leaf-string/README.md) retains
1694 raw files across16 builds and9 ordered cohorts:215 attempts/215 valid,
with no failed/rejected/retried/excluded captures. It reconstructs1752 paired
metrics and all236 positive deltas. There are78 direct CPU profiles,12 native,
27 allocator profiles/432 scope rows and120 hot rows with group/kind/sequence.
The normalized direct event-proof reader was corrected during publication with
a real-wire regression RED→GREEN; no capture or original raw manifest changed.

The rejected runtime and candidate-only test are restored exactly to D in
syntax.rs,metadata_storage.rs and metadata_storage_tests.rs. E remains in Git.
Feature-free production storage and String conversion remain at the baseline;
the opt-in kernels, source authority, labels and storage cost design remain.
The [single final review](phase-08-leaf-string-review.md) found one failed-history
mode/policy admission gap. Its real failed-collector regression observed RED,
then73 kind/mode/policy cases passed GREEN after strict admission was added.
The215 successful captures and their immutable originals remain unchanged.

## Remaining Phase 8 work

The rejected runtime and candidate-only test are restored exactly to D; E
remains in Git for reproduction. A different representation still needs public
ownership/slice compatibility and all nine request/backing budgets; a smaller
header by itself is insufficient. Inlined-input performance, exact component
CPU in a complete build and concurrent/integrated editor latency/memory remain
separate acceptance work. This slice does not complete Phase8 or the Phase9
library gate, and does not authorize a merge. Remaining integration also covers
background/incremental parsing and reconciliation, incremental projection,
block-height/viewport/layout caches, giant-line behavior, native/IME and
accessibility acceptance, and integration of the unmerged Phase8 stack. These
need their own editor-level measurements and acceptance.
