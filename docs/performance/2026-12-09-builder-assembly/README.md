# Windows builder assembly evidence — 2026-12-09

The single-child finalization candidate is rejected. Median paired ordinary parse
CPU changes−0.781250%/+2.199662% at1MB/10MB, with2/3 and0/3 favorable cycles;
constructor changes0%/+0.408998%, with0/3 and1/3 favorable cycles. All nine
independent resource budgets pass. Runtime and candidate-only test are restored
exactly to diagnostic baseline D; this is not an accepted whole-parser speedup.

- Baseline D:1b2abc6524a27ee55b4f17edcd59e265bfe2484a.
- Candidate E:4181c1f6562f69330331ca3c4cbab18585a885a3, retained in Git.
- 13 diagnosis captures precede candidate selection:4 native control/labelled and9
  request profiles.120 prospectively frozen comparison captures follow. All133
  are valid; no failed/rejected/retried/excluded occurrence is hidden.
- 1,068 raw files are independently pinned in
  [raw.manifest.json](raw.manifest.json) and the repository's separate
  [policy](../../../scripts/phase8-builder-assembly-inventory.json).
- [observations.csv](observations.csv) has133 rows; [diagnosis.csv](diagnosis.csv)
  has13; [requests.csv](requests.csv) has216 scope rows across27 profiles.
- [native.csv](native.csv), [native-hot.csv](native-hot.csv) and
  [native-buckets.csv](native-buckets.csv) preserve all8 native profiles, hot
  symbols and disjoint nearest-project-ancestor weights. QPC residence is
  diagnostic; label perturbation and system heap/copy classification are not
  exclusive CPU or measured copy bytes.
- [deltas.csv](deltas.csv) has954 paired metrics:72 ordinary CPU,42 controls,
  180 existing resources,576 builder scopes,42 candidate native and42 separate
  label_calibration fields. [increases.csv](increases.csv) keeps all133 positive
  deltas. [verdict.json](verdict.json) is reconstructed from raw records.

Run the checked-in replay from PowerShell7.3+:

```powershell
./docs/performance/2026-12-09-builder-assembly/audit-evidence.ps1
```

Replay verifies raw membership/hashes, source/controller/tool/build identities,
CPU/wire/event/tree proofs, native coverage/module/PDB certificates, scopes and
all-attempt catalog/lifetime order, then compares every published table and
verdict. Original executables/PDBs and profiler caches are omitted; pinned hashes
and GUID+age certificates remain, so offline reconstruction of PDB contents is
not provided. The raw native archive contains its original parts and sampler
records. Known child/sampler lifetimes must close before later admission.

The [report](../../phase-08-builder-assembly.md),
[method and reproduction commands](../../phase-08-builder-assembly-method.md) and
[prospective experiment](../../phase-08-builder-assembly-experiment.md) explain
the hypothesis, scope limits, feature separation and unchanged acceptance gates.
Current-tool certificates may be repinned separately; raw bytes, original
collector hashes, schedules and numeric evidence remain immutable.
