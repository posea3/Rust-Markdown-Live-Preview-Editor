# First-refresh selection experiment — 2026-12-03

This is one complete, separately analyzed twelve-process Windows experiment. It shares frozen producer b90ce8f1b97275c7121195159fbc2be452582792 and executable SHA256 64749C0B8580E030AC5F4BD2C9D470D95883143B99D8FBEE555DEE414484FB70 with the other action. Source preparation is indexed, anchors and reservation refresh are optimized under both first-refresh policies.

- Action: caret 0→1 at unchanged source revision, reset 0 without Undo; warm source workload
- Capture interval: 2026-12-03 23:17:59.0457293 +09:00 → 2026-12-03 23:20:55.3547951 +09:00 (Asia/Seoul).
- Outcome: 12 completed, 0 censored; 20 samples, 4 warmups, 60 startup/frame/reset mapping proofs and 84 contexts.
- Total-role 1 MB UI CPU medians: 171.875 → 125 ms; reduction 27.27%.
- Action gate accepted: True. Both total savings exceed 31.25 ms, median reduction is at least 10%, and both stage pairs prove source reuse with matching projection construction.
- Bindings: 344 producer sources, 47 current tools, 132 raw capture files, binary/recipe and dependency lock. No executable or bit-identical rebuild claim is published.

The fixed counterbalanced schedule, per-run raw records, all pair outcomes, helper/source work, first-refresh breakdown, observed process memory/lifetime CPU and limits are described in the [report](../../phase-08-first-refresh.md). CPU parent/child values are inclusive; stages and total roles are never pooled. Stage regressions and the edit total-pair regression remain reported. Retained source memory and teardown are costs, not an established memory saving.

The archive marker, input manifests and raw bytes certify this action only. Generated verification/comparison files are rebuilt from inputs. Reanalysis requires PowerShell 7.3/.NET 7+ and complete Git history:

```powershell
pwsh -NoProfile -File docs/performance/2026-12-03-first-refresh-selection/audit-evidence.ps1 -Directory docs/performance/2026-12-03-first-refresh-selection -Action selection
```