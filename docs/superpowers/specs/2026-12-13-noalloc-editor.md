# Allocation-free metadata storage and whole-editor verification

Continue from PR51 head e9b0869551b73e9df6f4209e62c71c957f113544 on
codex/phase-08-noalloc-editor. Preserve the established inline/menu opt-out.
PR51 is Draft/unmerged: stack on it; no merge is authorized. Preserve all prior
source/raw, the untracked lock and original target siblings.

## Storage contract and selected design

Keep public owned Strings, children() slices, const metadata() references,
clone independence, values/ranges/Debug/fallbacks and Send+Sync. No unsafe,
dependency, lazy getter, shared nonempty payload or smaller inline threshold.

Vec-to-Box slices add shrink requests. A compact node with metadata carrier
children or a relocated Vec header can increase rich-node storage/mutation
requests. Defer those designs. Instead fold SyntaxLinkType into the private
reference-text representation: one inline variant retains kind plus all15
UTF-8 bytes and length; eleven heap variants encode kind in the discriminant
and move the existing Box<str>. Destination/title storage stays identical.
This aims at reference24,link72,metadata80 bytes instead of24/80/88 on64bit,
without a new allocation or change to any public String/slice/reference API.
These sizes require a concrete compiled model, not an assumed Rust ABI.

First deliver a feature-only model with every corresponding metadata field,
an independent legacy layout, all11 link kinds, inline/heap/Unicode/NUL/empty/
reserved-capacity/source-drop/clone/const-kind tests, serial allocator proof
of zero packing requests, and nine real-fixture box/byte cost rows. Freeze
the diagnostic baseline D before any formal captures or candidate source.

## Native process memory observation

Keep the actual winit/cosmic-text/glyphon/wgpu protocol6 producer unchanged.
A separately versioned, source/hash-bound external observer adds memory.csv;
old CPU/wall/frame/context/mapping/work records and their validators remain.
Read working set, private bytes and OS peak working set at each root begin/end
and each successful frame/reset proof. Record owned PID/creation identity and
QPC begin/end around each memory query, bound to native root/frame membership.
Memory end occurs after the CPU end snapshot and before fresh-reference work;
frame/reset points occur after reference verification and are reported separately.
Private bytes are point observations, not a private-memory peak. Working set
and private bytes include allocator caches and other process activity; GPU VRAM
and photon/OS-keyboard/IME latency are not established. Query bookends perturb
wall/CPU boundaries; retain busy/sleep/empty controls and do not subtract them.

Use Windows64,PowerShell7.3+,Rust/Cargo1.90 and lock SHA256
A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87.
Keep native90s/1.5GB/5s guards,960x680/top-scroll/indexed/optimized anchors,
reservation reuse and first-refresh source reuse. Separate edit/selection and
total/stages; require actual presents,resets,known-source fresh references and
closed owned target lifetimes. Native1MB uses1sample/0warmups;10/100KB controls
use3samples/1warmup. Native10MB/giant-line/platform acceptance remains separate.

## Frozen study and prospective acceptance

After D collect17 diagnoses:9 existing allocation profiles,4 headless ordinary
CPU contexts (parse16/constructor32 at1/10MB),4 native1MB edit/selection total/
stages. Retain every failed/rejected/excluded/retried attempt and original error.
Then select ONE candidate only if model/request evidence supports it. Before
candidate code freeze152 comparisons:48 CPU (three ABBA cycles per4 contexts),
14 headless controls,36 resource rows,18 detailed request profiles,24 native
1MB total processes (three ABBA cycles per action),8 small native controls and
4 native stage diagnostics. Do not pool roles/actions/diagnosis or retune gates.

This is a memory-storage candidate, not a replay of the previous CPU-speedup
experiment. Accept only if every nine-fixture request/retained/source/semantic
budget is nonincreasing and metadata bytes strictly fall where boxes exist;
all four ordinary CPU contexts have median paired process-CPU change<=0 and
>=2/3 nonworse cycles (ties allowed). Report the old>=3% parse speedup gate
separately without changing any previous verdict or claiming speedup from a
memory-only pass. Native edit AND selection total pairs/medians must keep UI
and process CPU increase<=31.25ms. Startup and lifetime CPU remain visible;
lifetime CPU increases must stay within max(31.25ms,5%). Native startup-end,
sample-end working-set/private and whole-process observed peak pair/median
increases must stay within max(4MiB,5%), under the unchanged1.5GB guard. These
are bounded process-memory nonregression checks, not proof of memory reduction.
Report every increase,including post-reference frame/reset memory. Any gate
failure restores candidate runtime/test/layout assertions exactly to D; retain
E in Git. No second candidate in this slice.

## Evidence and delivery

Own only target/phase-08-noalloc-editor, owner/marker/snapshot bound. Archive
original builds,source/controller/tool/recipe/lock certificates,all histories
and measurements; replay legacy native CPU proof only in owned copies so raw
success outputs are never overwritten. Independent raw inventory and current
policy reconstruct every table,all increases and verdict. Add four named CI
steps. Complete local full checks,one fresh read-only whole-branch review,grade
every issue/declined item,one Important/Critical RED-to-GREEN fix pass;defer new
Minors and preserve every ruling/cost. Commit/push Draft PR,verify6 exact-head
jobs/24 new steps,external proof/read-back,then guarded own-only cleanup with
all8 prior archives/9750 raw files,244 siblings and lock preserved. No post-proof
source commit or merge.
