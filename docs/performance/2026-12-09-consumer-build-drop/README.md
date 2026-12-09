# Windows consumer/build/drop evidence — 2026-12-09 KST

The12-process diagnosis is separate from the146-process prospective comparison.
Raw build, source, collector, CPU, process and wire certificates are immutable.
`raw.manifest.json` lists their exact bytes; scripts/phase8-consumer-inventory.json
is the independent fixed policy. Derived tables and verdict.json are recomputed
by `audit-evidence.ps1`, including every positive delta in increases.csv.

Ordinary full parse rejects the only candidate; stage CPU is diagnostic, not a
subtractive exclusive estimate. No new native profiles were captured. The
candidate source remains in Git for reproduction; runtime code is restored to
baseline D after measurement. See ../../phase-08-consumer-build-drop.md and
../../phase-08-consumer-build-drop-method.md for interpretation and commands.

Stage collector_elapsed_ns sums matched observer windows; ordinary PAYLOAD rows
use total collector elapsed time. Comparisons stay within the same route/kind.
FNV fingerprints establish consistency alongside exact Rust parity/range tests.

```powershell
./docs/performance/2026-12-09-consumer-build-drop/audit-evidence.ps1
```
