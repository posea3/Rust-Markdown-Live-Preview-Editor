# Windows owned storage and leaf String evidence — 2026-12-12

The single owned metadata inlining candidate is rejected. Median paired ordinary
parse CPU changes +3.937008%/+2.857143% at 1MB/10MB, with 0/3 and 1/3 favorable
cycles; constructor changes +1.851852%/+2.120891%, both 0/3. All nine independent
resource budgets pass. Runtime and candidate-only test are restored exactly to
diagnostic baseline D. No complete-parser or whole-editor speedup is established.

- Baseline D: ca87b2e13c956f327f7ac1007f2785cba0e013e1.
- Candidate E: ae0dec41af563d0ff3741df01c3b10d44f17100b, retained in Git.
- There are 215 attempts/215 valid workloads: 21 diagnoses precede candidate
  selection and 194 prospectively scheduled comparisons follow it. No failed,
  rejected, retried or excluded capture occurs. Diagnoses are not pooled into
  ordinary CPU acceptance.
- [raw.manifest.json](raw.manifest.json) and the independent repository
  [policy](../../../scripts/phase8-leaf-string-inventory.json) pin 1,694 raw files,
  16 builds, nine ordered cohorts and all original source/controller/tool hashes.
- [observations.csv](observations.csv) has 215 rows; [diagnosis.csv](diagnosis.csv)
  has 21; [requests.csv](requests.csv) has 432 rows from 27 allocator profiles.
- [leaf-cpu.csv](leaf-cpu.csv) preserves all 78 direct operation CPU windows with
  source CowStr census, actual work counts, source/event/default-tree/leaf proofs,
  raw process CPU/wall/peak and per-leaf normalization. [leaf-summary.csv](leaf-summary.csv)
  gives the six route/fixture summaries of three paired ABBA cycles. Different
  batch sizes and loop/storage context prevent exact subtraction from full build
  CPU. These kernels do not override ordinary acceptance.
- [native.csv](native.csv), [native-hot.csv](native-hot.csv) and
  [native-buckets.csv](native-buckets.csv) preserve 12 native profiles, 120 hot rows
  and all 12 nearest-project-ancestor buckets. Hot rows carry group/kind/sequence.
  Weights partition sampled QPC residence; copy/heap classes are heuristics,
  not exclusive CPU or measured physical-copy bytes. Zero label weight is not
  zero CPU. All nine fixtures have zero Inlined leaf inputs.
- [deltas.csv](deltas.csv) has 1,752 paired metrics: 72 ordinary CPU, 42 controls,
  180 resource, 1,152 allocator scope, 81 candidate native, 81 control-to-labelled
  calibration and 144 direct CPU fields. [increases.csv](increases.csv) retains
  all 236 positive deltas. All 1,152 detailed scope fields are unchanged.
  [verdict.json](verdict.json) is reconstructed from raw
  work records using only ordinary CPU and all nine resource budgets.
- [storage-model.csv](storage-model.csv) matches the original D design rows.
  The concrete owned Box-slice model changes the 64-bit node layout 48→40 bytes,
  but adds shrink requests in 8/9 fixtures, so production Vec remains. Projected
  backing savings are not an optimized production-tree or CPU measurement.

Run canonical replay in PowerShell 7.3+:

```powershell
./docs/performance/2026-12-12-leaf-string/audit-evidence.ps1
```

Replay binds raw membership/hashes before interpretation, original source,
controller, tools, recipe, exact Cargo command, compiler, lock/artifact and
PDB/module certificates, source/event/tree/leaf/wire/CPU proofs and closed known
target/sampler lifetimes. It reconstructs every published table and verdict.
Executables/PDBs/profiler caches are omitted; original hashes and GUID+age remain
certificates, and original binary/PDB contents cannot be reconstructed offline.
The local Windows deployment regression checks the actual original pairs before
owned build scratch is removed.

The [report](../../phase-08-leaf-string.md),
[method and reproduction commands](../../phase-08-leaf-string-method.md),
[prospective experiment](../../phase-08-leaf-string-experiment.md) and
[compatible storage design](../../phase-08-owned-storage-design.md) explain the
scope, ownership constraints and unchanged gates. Integrated editor acceptance,
further compatible representation work and unmerged stack integration remain.
