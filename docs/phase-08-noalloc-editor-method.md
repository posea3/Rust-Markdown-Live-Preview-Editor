# Allocation-free storage and actual editor CPU/memory method

Runtime baseline D is 55bf991b7b99da16b247eada909f850455667e01; the sole candidate E
is 51b4d8a2ebc24e268d4084d00e48e4edd0e68c4e. Prospective decision/schedules were
committed in b54acea2afcc4dc1787696467b72892f51c7a71f before candidate source.
The independent compiled model and serial allocator test keep all 11 link kinds,
all 15 inline UTF-8 bytes, source ownership, independent clones, Debug/Eq and
const kind access. Moving prepared reference storage adds zero requests.

The current study has 17 diagnoses then 152 comparisons, with every attempt
retained. CPU 48 uses three ABBA cycles per parse 16/constructor 32 at 1/10MB.
Headless controls 14,allocation/growth 36 and detailed16-scope request 18 runs
retain source/event/range/tree proofs and nine-fixture backing budgets.

Native totals use three ABBA cycles per 1MB edit/selection action: 24 fresh
processes,one sample and no warmup. Eight 10/100KB controls use three samples
after one warmup. Four 1MB stages runs remain diagnostic. Four native diagnosis
runs precede all comparisons. Actions,roles,diagnoses and controls remain
separate. There is one prospective memory-storage decision, not a second trial
of the previously rejected leaf String candidate.

The actual winit/cosmic-text/glyphon/wgpu producer stays at protocol 6. External
observer memory_observer_schema 1 adds memory.csv without altering native.csv,
frame/context/preparation proof or existing validators. UI-thread/process CPU
and producer wall time remain distinct. All source indexing,anchors,reservations
and first-refresh reuse are optimized,viewport 960×680,scale 1,scroll at top.
Commands are injected into the actual editor; OS keyboard/IME input,physical
photons,GPU VRAM,native 10MB/giant-line and other-platform performance are outside
these measurements.

For every root BEGIN/END and successful FRAME/RESET, the observer records owned
PID/creation,QPC begin/end,WorkingSet64,PrivateMemorySize64 and PeakWorkingSet64.
CPU snapshots precede memory queries; END is before fresh-reference validation.
FRAME/RESET memory follows reference proof and is reported separately. The
observer waits for complete stdout/stderr and a known target exit, preserving
their hashes and the runner creation/exit times. The first pre-handshake pipe
identity failure has an explicit original-source/error/lifetime certificate;
it never acquires an invented CPU or memory result.

These point working/private values include allocator caches and other process
activity. Private bytes are not a private-memory peak. Query bookends perturb
boundaries; empty,busy and sleep controls remain visible without subtraction.
Keep the 90s/1.5GB working-set/5s shutdown guards unchanged. The memory gate is
bounded nonregression on 1MB total pairs/medians: max(4MiB,5%) on startup/sample-END working/private and
whole-process observed peak. It does not establish process-memory reduction.
Native UI/process pair/median allowance is 31.25ms; lifetime CPU allowance is
max(31.25ms,5%). Ordinary CPU contexts require median paired change<=0 and at
least two of three nonworse cycles,ties allowed. The old 3% parse speedup flag
is reported independently. Any failure restores D production/test assertions.

The archive pins the lock,original source/controller/tool hashes,Cargo artifact
origins and matched recipes,all schedules/catalogs/attempts and original results.
Read-only replay validates old CPU proof in guarded owned copies. The raw
inventory and current policy independently reconstruct tables,all increases and
the decision. Neither successful original CPU outputs nor previous archives
are rewritten by replay.

## Reproduction

Use Windows 64-bit, PowerShell 7.3+ and Rust/Cargo1.90. Prepare the pinned lock and Cargo
cache using the repository's existing fresh-clone guidance before offline
builds. Preserve an existing lock; the expected SHA256 is
A05B34B30AC526A89236F5839A5E460E205F55DD9EA4E22ACCEED924EAB86B87.
Use a clean committed checkout containing D and E. Every output path must be
fresh. Run these commands directly in PowerShell:

```powershell
$diagnostic = '55bf991b7b99da16b247eada909f850455667e01'
$candidate = '51b4d8a2ebc24e268d4084d00e48e4edd0e68c4e'
./scripts/build-phase8-noalloc.ps1 -Directory target/phase-08-noalloc-editor/repro-headless -DiagnosticBaseline $diagnostic -CandidateCommit $candidate
./scripts/build-phase8-editor-memory.ps1 -Directory target/phase-08-noalloc-editor/repro-editor -DiagnosticBaseline $diagnostic -CandidateCommit $candidate
./scripts/capture-phase8-noalloc.ps1 -BuildDirectory target/phase-08-noalloc-editor/repro-editor -Directory target/phase-08-noalloc-editor/repro-editor-total -DiagnosticBaseline $diagnostic -CandidateCommit $candidate -Group editor-total
./docs/performance/2026-12-13-noalloc-editor/audit-evidence.ps1
```

Headless groups use the headless build directory. Remaining editor groups are
editor-controls and editor-stages. For a failed collection keep its directory
and resume the pending sequence in a fresh directory with -StartSequence. The
fixed 17/152 original study and new reproduction outputs have separate paths.
The producer protocol is 6 and the external memory version 1; this wrapper has no
Protocol override. Current production may be restored to D after a rejected E;
the immutable E revision remains available for reproduction.
