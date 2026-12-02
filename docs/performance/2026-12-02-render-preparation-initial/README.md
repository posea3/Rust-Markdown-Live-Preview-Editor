# Slice14 initial native preparation experiment — failed completeness gate

All12 originally scheduled processes from2026-12-02 are retained here, including the90s-censored `native-1-stages-legacy`. Producer `e2e268c27b8a9d79527ce4f3a7616b5cae6ba0f2`, frozen binary SHA256 `3036467957670F0135738CF928D16BF39BFBF170815A7D2A037C28645E5ACE16`. This archive has11complete processes and one incomplete process, so **optimization_accepted is false**, regardless of the complete total-role pairs. It is not pooled with the [replacement experiment](../2026-12-02-render-preparation/README.md).

The censored process reached an edit end and its mapping proof, but has no restored-frame/reset proof. Its90.096s observed process lifetime and66.703s UI execution do not establish a particular wait or timeout cause. The initial verifier recomputed every selected cursor, including the known expensive legacy prefix scan, after timing. The replacement producer instead captures actual widget cursor/geometry outputs during preparation and hashes/compares them against the independent streaming reference after the end acknowledgement. It reruns the entire unchanged12-process schedule with unchanged90s/1.5GB guards and10%/31.25ms acceptance criteria. No censored result is promoted or replaced in this archive.

`raw-captures.csv` pins all132raw files; `environment.json` pins326producer sources, the recipe, lock and binary identity. Current reanalysis tools are separately pinned in `validation.json`. Derived results can be regenerated with PowerShell7.3/.NET7+ and a complete Git checkout:

```powershell
& docs/performance/2026-12-02-render-preparation/audit-evidence.ps1 -Directory docs/performance/2026-12-02-render-preparation-initial
```

This directory's `audit-evidence.ps1` delegates to the current shared auditor. The `.native-preparation-archive` ownership marker is required before cleanup; only fixed schedule output destinations are invalidated. Both archives retain their own producer/raw identities. Root completion markers certify reproducible analysis, including the failed optimization gate; they do not turn an incomplete process into an accepted measurement.
