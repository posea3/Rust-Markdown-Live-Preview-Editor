# Native growth/copy CPU evidence

The [report](../../phase-08-stack-cpu-costs.md) explains the method and limits.
This archive preserves75 workload attempts/74 valid observations, including8
valid native profiles, one failed native capture and one postprocessing recovery.
The separate controlled capability probe is excluded from those workload counts.

`reproduction` contains24 pre42/PR42 ordinary CPU processes. `candidate-cpu`
contains24 fresh PR42/candidate processes, and `candidate-allocation` contains18
one-parse allocation/census processes. `native` contains8 valid original ZIPs,
their exact text parts and process/sampler/CPU identity. `native-failed` preserves
the failed READY-only attempt. `records` preserves original schedules/catalogs,
including the failed postprocessing catalog. No raw input was replaced on recovery.

The candidate is rejected:median CPU reductions−1.49%/−1.96%, one favorable
cycle of three for each size; the gate requires3% on both and2/3 favorable cycles.
All9 allocation/request/ownership/backing pairs stay identical. The normal parser
runtime is restored to PR42. `deltas.csv` contains196 paired metrics;
`increases.csv` preserves all80 positive deltas. Native weights are overlapping
stack-residence categories, not exact/exclusive CPU or physical copied bytes.
The categories match symbol names:the copy heuristic includes`clone` and can
match cloned iterator adapters without a memory-copy frame. The report records
this approximation and provides the safe frozen-candidate command trio.

`builds` pins14 producers, Git source-file identities, original Cargo artifact
records/feature recipes, binary/PDB hashes and matching PE/PDB debug identities.
`collectors` preserves selected original source snapshots; full Git history is
still required. `native-tools.json` pins official download/tool versions and
executable/DLL hashes; tool binaries, benchmark executables and PDBs are excluded.
`checks` retains preparation/verification logs and postprocessing/approval events.

`raw.manifest.json` is checked against the independent fixed
`scripts/phase8-stack-inventory.json`, whose SHA256 is pinned in the auditor.
All raw paths/bytes, original source/recipe and current tool identities are checked.
Derived tables/verdict are independently recomputed, including row order, typed
booleans and exact decimal percentages. Run from a checkout with full Git history:

```powershell
./docs/performance/2026-12-07-stack-cpu/audit-evidence.ps1
```

Original absolute paths in the controlled target/PDB records identify the actual
Windows producers. The profiles have no minidump and contain only the controlled
benchmark process's sampled stacks. Sampling perturbs timing; use the separate
debug0, feature-off CPU schedules for ordinary latency observations.
