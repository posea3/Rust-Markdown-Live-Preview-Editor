# Windows contiguous-node/second-pass evidence

This fixed archive has1457 raw files and168 captured workload attempts: one
retained failed verification plus167 valid (15 diagnosis/152 comparison), including
18 native profiles and27 logical-access runs. It is separate from earlier data.
No diagnosis observation is reused as a comparison baseline.

The candidate is rejected: complete-parse paired CPU reduction is1.503759%/1.406121%
at1MB/10MB, below3%;1MB constructor regresses1.834862%. All nine resource/backing
pairs pass. Logical end-node shared requests fall by exactly3 per emitted end,
but that does not prove fewer physical loads or accepted CPU speedup. Ordinary
end handling is restored; the rejected candidate remains reachable by its Git ID.

[Method and prospective cohorts](../../phase-08-secondpass-method.md),
[results/replay/remaining work](../../phase-08-contiguous-secondpass.md).
The fixed policy is `scripts/phase8-secondpass-inventory.json`; it pins original
bytes, runtime/build/controller IDs and current tools. The reader reconstructs
all tables/verdict from source pins, wire/process/CPU records, raw event proofs,
native profiles and PE/PDB certificates. Host metadata is a labeled snapshot,
not per-attempt telemetry. Original executable/PDB bytes are not published.

```powershell
./docs/performance/2026-12-08-secondpass/audit-evidence.ps1
```

`observations.csv`, `access.csv`, `native.csv`, `native-hot.csv`, `deltas.csv`,
`increases.csv` and `verdict.json` are derived and checked exactly. All516 deltas
and199 positive deltas remain, including diagnostic time and memory increases.
Native weights are QPC residence, not exclusive CPU; copy/growth groupings are
name heuristics. FNV digests/counts are consistency checks rather than
collision-free equivalence proofs. The first short access process completed but
failed its memory provenance guard; its raw failure is retained, not relabeled.

`checks/` preserves original test/controller console files and source context.
Some PowerShell terminating errors were emitted directly by the host, leaving
empty RED files; those empty files are not full error transcripts. The nonempty
Rust budget RED/GREEN files and frozen candidate source support that regression.
`checks/freeze-archive.ps1` is an original export-controller snapshot, not a script
to run from its archived path. An open assembly-log copy interrupted export;
all1431 partial-export bytes were verified unchanged on resumption. Measurements
were neither repeated nor excluded for that export-only interruption.
