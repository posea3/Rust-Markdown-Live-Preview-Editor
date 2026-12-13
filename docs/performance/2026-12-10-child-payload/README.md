# Windows child Vec and leaf payload evidence — 2026-12-10/12

The 2–4-child materialization candidate is rejected. Median paired ordinary
parse CPU changes +2.877698%/−0.159744% at 1MB/10MB, with 0/3 and 2/3 favorable
cycles; constructor changes −2.307692%/+0.997009%, with 2/3 and 0/3 wins. All
nine independent resource budgets pass. Runtime and candidate-only test are
restored exactly to diagnostic baseline D. Complete-parser/editor speedup is
unestablished.

- Baseline D: 2301ffd3f4757cd20af374a45c7c0eae4e57b589.
- Candidate E: ffe356898b35b19f7e28cf250d3abcc230c36019, retained in Git.
- Diagnosis on December 10 precedes candidate selection: six valid native
  control/labelled and nine request profiles, plus one original failed native
  attempt. The execution service recovered on December 12; its separate
  comparison-environment.json records the 122 frozen comparison captures.
- There are 138 actual attempts/137 interpreted valid workloads. The first
  `No tagged workload stack` failure retains its exact catalog/sidecar error,
  raw sampler/profile and closed target/sampler lifetimes. A collector-only PDB
  basename fix restarts diagnosis at sequence 1 in a fresh cohort. No comparison
  failure, retry or exclusion occurs; diagnoses are not pooled into CPU gates.
- [raw.manifest.json](raw.manifest.json) and the independent repository
  [policy](../../../scripts/phase8-child-payload-inventory.json) pin 1,148 raw
  files. Original source/controller/tool hashes and build provenance stay fixed.
- [observations.csv](observations.csv) has 137 rows; [diagnosis.csv](diagnosis.csv)
  has 15; [requests.csv](requests.csv) has 432 rows across 27 detailed profiles.
- [native.csv](native.csv), [native-hot.csv](native-hot.csv) and
  [native-buckets.csv](native-buckets.csv) preserve all 12 successful native
  profiles, 120 hot rows and the nearest-project-ancestor partitions. Hot rows
  carry group/kind/sequence. Weights are diagnostic sampled QPC residence; heap/
  copy names are heuristics, not exclusive CPU or measured physical-copy bytes.
- [deltas.csv](deltas.csv) has 1,590 paired metrics: 72 ordinary CPU, 42 controls,
  180 existing resources, 1,152 detailed scopes, 72 candidate native and 72 separate
  control→labelled calibration fields. [increases.csv](increases.csv) retains all
  206 positive deltas. All 1,152 detailed scope fields are unchanged.
- [verdict.json](verdict.json) is reconstructed from raw work records. Unlabelled
  ordinary CPU and all nine independent resource budgets determine acceptance.

Run canonical replay in PowerShell 7.3+:

```powershell
./docs/performance/2026-12-10-child-payload/audit-evidence.ps1
```

Replay binds raw inventory before interpretation, source/controller/tool/recipe/
exact Cargo command, lock/artifact/module/PDB certificates, event/tree/wire/CPU
proofs, independent operation counts, original failures and all known closed
lifetimes. It compares every published table and verdict. Public evidence omits
executables/PDBs and profiler caches, retaining their original hashes and GUID+age
certificates; original binary/PDB contents cannot be reconstructed offline from
this archive. The local Windows deployment regression checks the real original
pairs before owned build scratch is removed.

The [report](../../phase-08-child-payload.md),
[method and reproduction commands](../../phase-08-child-payload-method.md) and
[prospective experiment](../../phase-08-child-payload-experiment.md) explain the
scope and unchanged gates. Leaf String CPU remains unresolved when its label is
elided; the candidate's fused work can migrate into child_finish_other. Neither
zero label weight nor lower individual buckets establish a component speedup.
