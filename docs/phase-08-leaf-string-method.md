# Owned storage and leaf String measurement method

Windows64,PowerShell7.3+,Rust/Cargo1.90 and untracked lockSHA
A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87 are pinned.
On a fresh clone copy the archived Cargo.lock.snapshot to Cargo.lock and run
`cargo fetch --locked` once before offline builds. Verify the portable
VerySleepy0.91 installer/extractor and eleven executable/DLL hashes against the
original stack native-tools authority; extract into owned scratch without
installing globally. Keep its original PE/PDB basename beside the executable
alias consumer_native.exe. Verify original hashes,GUID+age and module bounds.

## Production operations and representation

The optional consumer-kernel exposes the actual CowStr-to-owned-String operation
and the actual leaf metadata-node construction, with no counters or labels.
The ordinary acceptance binary has no diagnostic feature. The separate
leaf-string-stack-labels feature enables the existing child/builder labels and
borrowed/inlined/boxed boundaries. Each consumes a distinct marker and output
reference after conversion to prevent tail elimination and identical-code
folding. Label perturbation is measured by separate native controls; it is not
subtracted to estimate exclusive CPU.

Old16-scope allocator API/CHILD,1 wire and prior archives remain compatible.
New native buckets partition the nearest valid project ancestors below the
build tag into child allocation/transfer/finish/push,three String input kinds,
String residual,leaf metadata,other metadata,leaf residual and other. Unknown
weight is retained. A label for an absent input kind is rejected; labelled
metadata-dense must observe Borrowed String. Zero sampled Boxed/Inlined weight
does not imply zero CPU. All nine frozen fixtures have no Inlined leaf input;
the unit tests establish its ownership semantics,not native performance.

The source authority independently walks raw parser events and encodes leaf
kind byte,start/end little-endian u32,content length little-endian u64 and UTF-8
bytes into FNV1a64. It checks all nine source counts,kinds,bytes and single/batch
digests against the CPU kernel and the public default-tree walk. Preparation
copies Boxed values as Boxed,including short values; normal CowStr clone could
change the representation to Inlined.

## Dedicated CPU window

String batches are mixed1MB1024/10MB128/metadata-dense16; metadata batches are
512/64/8. One separate small warmup,source/default-tree/raw-event proofs,input
copies,pre-owned metadata Strings and exact output reservation occur before
READY. GO runs only conversion or metadata-node construction and output stores.
END precedes independent leaf hashing; outputs remain live through PROOF/ACK.
Destruction stays outside the measured window. Modes,counts and capacity growth
are checked. LEAFCPU,1 has one20-field header,READY,END,PROOF,DONE. The reader
binds every source/class/leaf field and the observed one-window CPU envelope.

User+kernel process CPU is measured directly for each route,with work wall,
collector elapsed and peak retained. Per-leaf CPU/wall normalizes different
batches. These kernels include loop/store costs and use a different memory
context from full parsing; they are not an exact additive or subtractive
decomposition of one build. Windows CPU timer quantization can make small
differences coarse; publish the raw values and all three paired cycles.

Native build batches remain16/1/8,with3seconds/100 samples/0.2 tagged seconds/
5% unresolved,1second attach,90second deadline,1.5GB observed peak and5second
cleanup. Every loop/read wait enforces one-window state and guards. Every known
target/sampler lifetime must close before later admission. Keep exact failure
text,stable relocated identities,prelaunch snapshots and explicit reasoned
exclusions; no hidden retries or overwritten capture directories.
Archive admission and standalone failed-history validation both require the
kind-derived mode (cpu/allocation/growth) and the optimized policy, including
collector failures without verification sidecars. Missing, non-string and
case-mismatched identity fields are rejected before failure acceptance.

## Fixed study and reproduction

Dca87b2e13c956f327f7ac1007f2785cba0e013e1 precedes21 diagnoses. Candidate
Eae0dec41af563d0ff3741df01c3b10d44f17100b follows the committed hypothesis and
194 schedules:48 ordinary CPU,14 controls,36 resources,18 requests,72 direct
CPU and6 native. Direct CPU uses3 ABBA cycles per fixture/route. Ordinary parse
uses16 iterations,constructor32,warmup1. Ordinary CPU and all nine independent
resource budgets alone decide acceptance. Diagnostic results cannot override
the unchanged full-parse gate. Restore rejected runtime/tests exactly to D.

After preparing lock/cache/portable tools,use fresh owned paths:

```powershell
$d='ca87b2e13c956f327f7ac1007f2785cba0e013e1'
$e='ae0dec41af563d0ff3741df01c3b10d44f17100b'
$build='target/phase-08-leaf-string/builds/reproduction'
$profiler='target/phase-08-leaf-string/tools/sleepy/app/sleepy.exe'
./scripts/build-phase8-leaf-string.ps1 -Directory $build -DiagnosticBaseline $d -CandidateCommit $e
foreach($group in 'cpu','controls','diagnostics','requests','leaf-cpu','native') {
  ./scripts/capture-phase8-leaf-string.ps1 -BuildDirectory $build `
    -Directory ('target/phase-08-leaf-string/captures/reproduction-'+$group) `
    -DiagnosticBaseline $d -CandidateCommit $e -Group $group -Profiler $profiler
}
```

Initial diagnosis builds baseline-only kinds native-control,native,child-requests,
leaf-cpu,then collects diagnosis-native,diagnosis-requests,diagnosis-leaf-cpu.
Recovery starts at the first uninterpreted sequence in a fresh suffix cohort.
Explicit completed exclusions keep their original raw record and reason.

Canonical replay verifies independent raw membership/hashes first,then original
source/controller/tool/recipe/exact Cargo command,compiler/lock/artifact and
PDB/module certificates,wire/CPU/default-tree/leaf/source-class proofs,all-attempt
order/lifetimes,all tables/increases/verdict. The storage model CSV must match
the original D Git bytes and its independent backing arithmetic; the actual
model allocator test also runs in CI. Executables/PDBs/profiler caches are not
published; hashes/GUID+age certificates retain the established limit that the
original binary/PDB contents cannot be reconstructed offline.

```powershell
./docs/performance/2026-12-12-leaf-string/audit-evidence.ps1
```
