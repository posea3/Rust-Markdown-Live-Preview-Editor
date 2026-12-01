# Slice13 native Windows CPU/wall evidence

Captured 2026-12-02 Asia/Seoul. [Report and causal limits](../../phase-08-native-cpu-wait.md). This is the actual winit/cosmic-text/glyphon/wgpu editor, internally driven through its normal insertion/redraw/render path. It is not OS keyboard/IME acceptance or physical presentation latency.

Producer commit: fd723d845ed5408d97cee0b982b89f05a45c2621. One frozen executable (SHA256 DE52EE5987C774D761AEC0F39CD0C1E5A06F52671F90B09CC943664072ED8699) serves both runtime roles. environment.json pins 315 producer source files, compiler/host, recipe and dependency lock. Capture-time sources remain separate from the 13 current reanalysis tools in validation.json. No executable or bit-identical rebuild claim is published.

cohorts.csv lists 16 fresh processes in execution order. The original four controls use 3 samples/1 edit warmup; eight original 1MB runs have the same protocol and hit the 90s guard. Four added, balanced confirmations use 1 first edit/0 edit warmups and finish naturally under the same guard. Undo/restoration, startup, verification and settling are outside edit intervals. These are different contexts and are not pooled as warmed multi-edit acceptance.

Each cohort preserves eight original files: capture.json, metadata.json, process.json, native.csv, frames.csv, stderr.log, stdout.log and its run marker. raw-captures.csv binds all 128 files to their declared run/position; its own hash is pinned. The observer verifies named-pipe client PID, window ownership and UI-thread creation identity before sampling. CPU brackets include boundary work and accounting quantization; inclusive nested intervals must not be summed. Residuals are relative to observed counters, not scheduler/wait-stack attribution.

Use **PowerShell 7.3 or later (.NET 7+)** in a complete Git checkout:

```powershell
& docs/performance/2026-12-02-native-cpu-wait/audit-evidence.ps1
& scripts/tests/phase8-native.ps1
& scripts/tests/phase8-native-audit.ps1
& scripts/tests/phase8-constructor-latency.ps1
```

For read-only review, copy this directory and invoke its audit with `-Directory <copy> -Repository <repo>`. The audit regenerates derived files. It verifies exact run order/membership, source/lock/recipe/binary references, run/process lifetimes, configured and observed guards, GPU/present-mode context and peer edited display identity. Every interval/frame in complete runs is checked. Censored traces remain raw-byte pinned with guard/identity/lifetime-counter checks; they are not promoted into completed timing summaries.

Derived per-run intervals.csv/summary.csv/verification.json exist only for eight complete runs. Aggregate comparison.csv, process-observations.csv, scope-gaps.csv and verification.json are invalidated before reanalysis, staged after validation and published with the completion marker last. Scope gaps plus disjoint immediate children reconcile each root's reported UI CPU. Process lifetime observations are independently reconciled with original process.json.

To recapture, check out the producer commit, restore Cargo.lock.snapshot as root Cargo.lock, then run `scripts/build-phase8-native.ps1 -Directory <fresh-target-directory>`. Use its frozen executable with `scripts/profile-phase8-native.ps1` and the manifest's roles/counts, each with a fresh output directory. Keep all failed/adverse runs. Actual UI capture requires Windows and a functioning native GPU/window session; portable validation and C# compilation run on all CI platforms. The default editor has no scenario/probes unless built with native-host-profiling and explicitly configured.

The process budget is 90s/1.5GB observed working set, plus a separate 5s natural-shutdown grace after protocol completion. No global trace, affinity/power change, dependencies or Rust unsafe code are introduced. The 1MB confirmations show substantial UI CPU work and variable non-executing elapsed time; no application speedup or historical Slice11 cause is established.
