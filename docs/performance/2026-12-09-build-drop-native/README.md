# Windows native build/drop evidence — 2026-12-09 KST

Four baseline diagnosis profiles precede the frozen106-process comparison:
48 ordinary CPU,14 controls,36 resource and8 native captures. All110 attempts
completed; no failed, rejected, retried or excluded occurrence was discarded.
The925 raw files listed in raw.manifest.json are immutable and independently
pinned by scripts/phase8-build-drop-inventory.json. The audit recomputes every
table and verdict from raw source/build/controller/wire/CPU/process/sample inputs.
It also cross-checks recorded result, stack and sample sidecars.

The single bounded iterative snapshot-drop candidate fails ordinary parse CPU
acceptance and is restored exactly to baseline runtime. Its Git source and tests
remain available for reproduction. Native batch CPU/wall and QPC stack residence
are diagnostic; they are never subtracted from full parse CPU. Heap/growth/copy
names are overlapping symbol heuristics, not physical-copy or exclusive-CPU proof.

Raw sampler ZIP and extracted parts,11 executable/DLL identity certificates,
loaded module bounds and PE/PDB GUID+age certificates are retained. Producer
executables/PDBs, portable profiler binaries and its temporary cache are omitted.
Replay verifies their pinned certificates and does not reconstruct PDB contents.
The environment snapshot was observed during comparison, not before every run.

See [the report](../../phase-08-build-drop-native.md) and
[method](../../phase-08-build-drop-native-method.md) for scope and commands.
All positive paired deltas are retained in increases.csv. Exact Rust
semantic/range/ownership tests complement consistency fingerprints.

```powershell
./docs/performance/2026-12-09-build-drop-native/audit-evidence.ps1
```
