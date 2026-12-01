# Slice12 Windows parse latency evidence

Captured2026-12-01 Asia/Seoul. [Report, adverse observations and remaining work](../../phase-08-parse-latency.md). No production CPU tuning is retained: three candidates failed the declared normal gate. This archive does not establish a historical code-caused slowdown or native latency acceptance.

cohorts.csv declares107accepted runs in exact execution order. raw-captures.csv binds 324 original timing, stage-log and process files to their declared cohort and position, including the excluded run; its own hash is pinned in validation.json. All 107 primary timing captures have distinct hashes. This prevents replay between repeated-binary positions; it does not retroactively establish an independently timestamped execution order. environment-factorial.json pins instrumentation commit2b42e91,84common source files, lock, compiler/host, one physical build source path, four declared syntax policies and frozen normal/stage/pipeline executable identities. environment-inline/outline/cgu1.json describe throwaway candidates; syntax-outline.rs preserves the outlined candidate. environment-output.json pins batch-output instrumentation b31a1f3and a single binary shared by both output modes. No binaries are published or independently claimed bit-reproducible.

Kernel raw records are kernel.csv/kernel.log/process.csv. Derived latency-timings.csv, latency-summary.csv and latency-identity.json are regenerated after complete validation. Schema1has between-sample output; schema2declares batch/between mode. A failed process, tail or reanalysis cannot leave a completed summary. Stage intervals remain separate from outer diagnostic calls and normal timings. CPU observations are process-wide, include untimed setup and verification, and may be unavailable explicitly. process-observations.csv includes a counter-relative wait residual using a31.25ms margin; it is not an exact CPU or scheduling attribution.

The main factorial uses20samples/2warmups, balanced four-policy positions, and separate roles. Controls use10/2and10MBscale3/1. Normal full-pipeline ABBA uses the unchanged harness, NoLayout/Obsidian/ConcealInactive,5samples/1warmup,90s/1.5GB guards and200mssettle. Focused kernels use prepared edited snapshots; they do not include document/transaction setup or projection/layout.

unaccepted.json names the one raw completed process whose postlaunch affinity was not proven before samples. It is deliberately excluded from completed cohorts and cannot produce a summary. Earlier postlaunch-pinned observations are retained with their original context. New inherited-affinity runs verify the created child's mask and original/restored launcher masks. All adverse and failed-candidate observations stay published.

Use PowerShell 7.3 or later (.NET 7+) in a full Git checkout containing both source commits. The audit entry point declares this floor and the identity helper checks version and TarReader capability before reading an archive:

```powershell
& docs/performance/2026-12-01-parse-latency/audit-evidence.ps1
& scripts/tests/phase8-parse-latency-eol.ps1
& scripts/tests/phase8-parse-latency-models.ps1
& scripts/tests/phase8-parse-latency-audit.ps1
& scripts/tests/phase8-storage-order.ps1
```

For read-only review, copy this archive and pass `-Directory <copy> -Repository <repo>`; the audit regenerates derived files. It verifies exact schedule/membership, 99 source/16 current tool/324 raw capture pins, declared source transforms, frozen-binary references, per-frame source/syntax/layout identities, all recorded stage partitions and sample counts, CPU/pin provenance and the excluded trial. Every full-pipeline CSV row and stage marker is consumed in order, observed elapsed/peak guards are bounded, and all pipeline summaries are recalculated from validated samples. Full-pipeline edited digests match the kernel. Missing/duplicate/reordered/corrupt records, replayed captures, false pins, incorrect stage sums and non-restored affinity are rejected. Aggregate success files are invalidated before validation; new outputs are staged and the completion marker is published last, with partial outputs removed on publication failure. CI fetches complete history.

To recapture the initial factorial, check out2b42e91, restore Cargo.lock.snapshot as root Cargo.lock, and run scripts/build-phase8-parse-latency.ps1 with a fresh directory under target. The four syntax policies are reconstructed by Get-Phase8LatencySyntax; other sources share one fixed path. Use scripts/profile-phase8-parse-latency.ps1 and the manifest settings, and the unchanged profile-phase8.ps1 for pipeline rows. Later candidates are declared syntax/Cargo changes against the same base. Output-mode runs use b31a1f3and `--between-sample-io` only for the between mode. Use fresh output directories; keep capture-time identities separate from current reanalysis tool pins in validation.json.

The implementation does not change dependencies, default SIMD, grammar, node size, source ownership or the production storage policy. Broader GPU/input/IME, exact/foreign heap and downstream-host performance require their own measurements.

The constructor diagnostic is now independently checked: all40 ordered observations, round/position rotation,200000calls, positive durations and successful release completion. Its unchanged raw log and b31a1f3 benchmark source are pinned. constructor-summary.csv excludes rounds0/1 and reproduces the four medians. This remains a microkernel estimate, not exclusive native CPU attribution.
