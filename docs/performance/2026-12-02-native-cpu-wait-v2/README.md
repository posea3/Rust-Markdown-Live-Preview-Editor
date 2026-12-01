# Slice13 corrected native Windows CPU/wall evidence — protocol2

Captured2026-12-02 Asia/Seoul. [Report and limits](../../phase-08-native-cpu-wait.md). Actual winit/cosmic-text/glyphon/wgpu insertion/redraw/render/present-return path, internally driven; not OS keyboard/IME or physical-presentation acceptance.

Producer89b7d302563515e1028633a67efc94275c847dba; frozen executable SHA25696CCCCEAB0BCA12BF075AED90E90BCEF106E5560190D424758C7CD18D6D6C931. environment.json pins320producer files, recipe, compiler/host and dependency lock; validation.json separately pins18current reanalysis tools. The build reads Cargo's compiler-artifact executable path. Every formal capture carries an identical, hash-bound frozen build-manifest.json. No executable or bit-identical rebuild claim is published.

Eight fresh sequential processes: four10KB/100KB controls (3samples/1edit warmup), then four balanced1MB first edits (1sample/0edit warmups). All finish naturally within90s/1.5GB. No concurrent builds/tests ran during capture. Startup/restoration/verification/settling are outside measured edits. These are not warmed multi-edit native acceptance results.

Each cohort retains10raw files: capture.json, metadata.json, process.json, native.csv, frames.csv, stderr.log, stdout.log, .native-profile-run, contexts.csv and build-manifest.json. raw-captures.csv binds all80files to run/order, and its hash is pinned. frames.csv includes fresh known-source reference hashes and20actual successful reset presents; contexts.csv contains68before/frame/reset caret/selection/viewport/scale/scroll/reservation records. Reference projection shares production rules and observed reservations, not the observed display/cache. All semantic/reference checks occur after root end acknowledgement. Every reset present, including the last, gates advancement/exit.

Use **PowerShell 7.3 or later (.NET 7+)** and a complete Git checkout:

```powershell
& docs/performance/2026-12-02-native-cpu-wait-v2/audit-evidence.ps1
& scripts/tests/phase8-native.ps1
& scripts/tests/phase8-native-provenance.ps1
& scripts/tests/phase8-native-v2-audit.ps1
& scripts/tests/phase8-constructor-latency.ps1
```

For read-only review copy this directory, then audit with -Directory <copy> -Repository <repo>. The audit invalidates root and all per-run derived outputs first. It validates source/lock/build manifest, full raw membership/order, owned PID/window/UI thread, lifetime/end-point CPU consistency,80ms controls, stage parent/order/retries, fresh run binding, known-source display/context/reset proofs, guards and GPU/Fifo context. Derived intervals/summary/verification and root comparison/process-observations/scope-gaps/verification are regenerated; root completion marker is last. Direct scopes plus gaps partition each root's reported UI CPU.

To recapture, check out the producer commit and restore Cargo.lock.snapshot to root Cargo.lock. Run scripts/build-phase8-native.ps1 -Directory <fresh-frozen-directory>, then scripts/profile-phase8-native.ps1 -Binary <frozen-native-host.exe> -BuildManifest <frozen-environment.json> -Directory <fresh-cohort> with each declared fixture/role/count from cohorts.csv. Preserve every failed/adverse attempt in a separately identified cohort/archive. Actual capture requires Windows/native GPU/window; portable validation and C# compilation run on all CI platforms. AllowDirty is explicitly unbound development-only and is rejected by formal archive validation.

CPU brackets include IPC boundary work and accounting granularity. Inclusive categories are not additive. The31.25ms allowance yields counter-relative residuals, not exact wait-stack attribution. The two total-only1MB observations are13.587/13.637s wall and13.438/13.469s UI CPU. No application speedup or historical Slice11 cause is established.

The [original protocol1 archive](../2026-12-02-native-cpu-wait/README.md) retains all16old processes, including8censored90s runs. Its pre-end projection check and missing reset/context/reference proof make it exploratory. Its immutable raw data are reproduced only through a gated legacy extractor; protocol1/2 timings are not pooled.
