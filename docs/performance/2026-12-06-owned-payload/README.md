# Owned payload canonical evidence

126 retained Windows64 timed processes:42 baseline,42 rejected candidateA,
42 final candidate. No timed attempt is pooled or replaced. One successful
normal child's collector postprocessing error is retained in
`baseline/catalog.initial-failed.csv`; the separate recovery controller/log
records the remaining17children without rerunning that successful child.

Source commits:

- baseline: `f0d77895f7180d4babab8b58004e70ea565a90c8`
- candidateA: `ccd7c9049d3d3c29471009116ff5ebaa5f6ccc37`
- final: `5fc1d2781f4ec4de957caa97497dd0b3caba33d8`

1440 raw files are pinned by raw.manifest.json and the independently pinned
scripts/phase8-owned-payload-inventory.json. All18frozen executable identities,
Cargo artifacts/features, source/recipe/collector pins, lock snapshots and
environment records are included; executables are excluded from Git. Git
history contains all three producers. No bit-identical rebuild is asserted.

`observations.csv` contains all three experiments, `deltas.csv` compares both
candidates separately with baseline, and `regressions.csv` retains every
positive user/kernel/total CPU, collector elapsed, work-wall/observed-peak/request/byte cost delta without thresholds.
`verdict.json` records final allocation acceptance and no CPU speedup claim.
CandidateA remains rejected by the unchanged deep-wide byte gate. Live Strings,
metadata boxes/vectors and four depth bins are separate from inclusive detailed
conversion/parse allocation counters. Legacy NoLayout samples contain seven
load and eight edit stage walls, without an enclosing total or CPU measurement.

Run from the repository, with full Git history and PowerShell7.3/.NET7+:

```powershell
./docs/performance/2026-12-06-owned-payload/audit-evidence.ps1
```

Audit verifies fixed identities and ordered126process membership, all72kernel
source/syntax proofs and CPU envelopes,27detail re-extractions, String/live
retention gates, rejected-A verdict and every published observation/delta/
regression row. Successful recomputation removes only its newly marked GUID
scratch; failed diagnostics retain their evidence. Historical1–5/native6
protocol meanings are unchanged. Final-head six-job/24new-step proof is added
to the PR body only after those jobs finish.

See [the report](../../phase-08-owned-payload-costs.md) for every fixture's
allocations, ordinary CPU, constructor/growth walls, normal/detail load/edit
parse walls, process peaks, limitations and remaining Phase8 work.
