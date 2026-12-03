# Corrected Slice 16 reservation-only refresh reuse — protocol 5

Owned lifetimes span **2026-12-03 13:53:05–13:56:07 Asia/Seoul**. [Report, measurements and limits](../../phase-08-refresh-reuse.md). Producer `ec8e0672211188d80aa46cc0a56ef16fce1a37b0` and executable SHA256 `49ED1E8EC952F826C875D3009E81D11D1F52BA3C46D5DD19D5F647B15F45AE68` serve both refresh policies, with preparation=indexed and anchor_layout=optimized fixed.

This repeats the entire experiment after the composition-only error invalidation fix. The [first complete experiment](../2026-12-03-refresh-reuse/README.md) and its producer/outcomes remain separate. No process is selectively replaced and no producers or roles are pooled.

All 12 fresh processes complete under the same 90 s/1.5 GB/5 s guards. Four 10 KB/100 KB controls use 3 samples/1 edit warmup, followed by two reversed 1 MB blocks × total/stages × baseline/optimized with 1 sample/no edit warmup. No builds/tests run concurrently with capture. All 20 primary samples, 4 edit warmups, 24 reset presents, 60 mapping proofs and 84 context records pass; 560 intervals and 20 live-refresh breakdown rows regenerate.

The fixed gate passes: total-role UI CPU median **492.1875→265.625 ms (46.03%)**; paired savings 265.625/187.500 ms both exceed 31.25 ms. Both stage pairs show fresh builds 1/1 and baseline reservation rebuild 1 versus optimized reuse 1, with no opposite/composition branch. Stage roles remain separate: block-1 stage wall increases 980.6811→1,206.4156 ms despite lower CPU. Short CPU zeros do not mean zero work. Observed process peaks do not establish a general memory saving.

This is internal first editing through present return on one Windows host. OS input/IME, pixels, GPU execution, physical presentation, scheduler causes and broader workloads remain unestablished.

The frozen manifest pins 338 producer sources; validation separately pins 40 current tools and 132 raw files. Each cohort retains capture.json, metadata.json, process.json, native.csv, frames.csv, stderr.log, stdout.log, .native-profile-run, contexts.csv, build-manifest.json and preparation.csv. raw-captures.csv binds these 11 files per cohort in schedule order. Binary/recipe and dependency lock are bound separately; no executable or bit-identical rebuild claim is published. Git attributes preserve captured bytes on Windows and Unix checkouts.

The post-timing witness captures actual widget range/cursor/geometry once per widget. One fresh full-build baseline frame remains alive through expected display/widget/source-offset proof and never invokes reuse. Production projection/caret rules, observed reservations and the shaped buffer remain shared. Peer source/display/context/witness and restored before/reset checks stay required.

Protocol 5 adds refresh identity and five branch groups after the original nine, retaining 11 columns. Counts match parser/overlay graphs; helper walls fit and enclose direct children within full-build, overlay-only and childless classes. Total mode emits zero helper rows. Frozen-source handshakes reject relabeling, including stripped 5→4 data. Exit/lifetime/span/guard and historical 1/2/3/4 checks remain distinct.

Use PowerShell 7.3/.NET 7+ and full Git history:

```powershell
& docs/performance/2026-12-03-refresh-reuse/audit-evidence.ps1 -Directory ./docs/performance/2026-12-03-refresh-reuse-corrected
& scripts/tests/phase8-native-refresh-reuse.ps1
& scripts/tests/phase8-native-refresh-reuse-evidence.ps1
& scripts/tests/phase8-native-refresh-reuse-audit.ps1 -Evidence ./docs/performance/2026-12-03-refresh-reuse-corrected
```

The canonical auditor is shared from the first archive. For a read-only archive, copy this directory and pass `-Directory <copy> -Repository <repo>`. Its ownership marker and safe fixed destinations precede invalidation. Strict source/tool/raw/lock/build/run/policy/graph/CPU/peer/chronology/guard checks precede publication; failure removes all derived successes. Positive regressions copy marker/tool pins verbatim. Hidden-marker and expected-child-exit handling also work in the CI shell.

Derived files are verification.json, comparison.csv, pairs.csv, process-observations.csv, scope-gaps.csv, preparation-comparison.csv, refresh-pairs.csv, refresh-breakdown.csv and per-run intervals/summary/work/verification. Parent/child CPU and helper wall are inclusive. Allocator capacity and physical presentation are not inferred from these rows.

To recapture, check out the producer, restore Cargo.lock.snapshot to root Cargo.lock, then run `scripts/build-phase8-native.ps1 -Directory <fresh-frozen-directory>`. Iterate every ordered row of `Get-Phase8RefreshReuseSchedule` from scripts/phase8-native-refresh-reuse-evidence.ps1. Call scripts/profile-phase8-native.ps1 with frozen binary/BuildManifest, indexed preparation, optimized anchors and the row's refresh policy/fixture/role/samples/warmups. Use fresh directories and retain every outcome. Copy environment/lock, create matching ownership/cohort/raw/current-tool manifests, then run the shared canonical auditor. Never replace individual runs or pool producers/roles. `-AllowDirty` is unbound development-only. Capture needs Windows/GPU/window; audits/models run on all three CI platforms. Final review and exact final-head six-job CI results are recorded in the PR.
