# First complete Slice 16 reservation-only refresh reuse — protocol 5

This first experiment remains preserved under its original producer. The [corrected complete experiment](../2026-12-03-refresh-reuse-corrected/README.md) repeats all 12 processes after the final review's composition-error invalidation fix and supplies the final performance claim. Producers and roles are kept separate. Git attributes restore/preserve the original captured bytes; raw/source/environment pins remain unchanged, while current validators were strengthened.

Owned process lifetimes span 2026-12-03 12:19:15–12:22:29 Asia/Seoul. [Report, measurements and limits](../../phase-08-refresh-reuse.md). Producer `1ce52ac5fb1e312416548fd6cb5981fe9ce8cf11` and one executable SHA256 `B8A99C2657C1219410F909FC140F7D86CEAAE1FD1E3F645F1DF35BF6E54E7F08` serve both refresh_reuse policies. Both retain preparation=indexed and anchor_layout=optimized. The frozen manifest binds 338 producer sources; validation separately binds 40 current tools and 132 raw files. No executable or bit-identical rebuild claim is published.

All 12 fresh processes complete under unchanged 90 s/1.5 GB/5 s guards. Four 10 KB/100 KB total controls use 3 samples/1 edit warmup, followed by two reversed 1 MB blocks × total/stages × baseline/optimized with 1 sample/no edit warmup. No builds/tests run concurrently with capture. All 20 primary samples, 4 edit warmups, 24 reset presents, 60 mapping proofs and 84 context records pass; 560 intervals and 20 live-refresh breakdown rows regenerate.

The fixed gate passes: total-role UI CPU median **468.750→242.1875 ms (48.33%)**; pair savings 187.500/265.625 ms both exceed 31.25 ms. Both stage pairs demonstrate fresh builds 1/1 and baseline reservation rebuild 1 versus candidate reuse 1, with no opposite/composition branch. Stage roles remain separate: one optimized stage wall increases despite lower CPU. Short CPU zeros do not mean zero work, and measured process peaks establish no memory saving. This is internally driven first editing through present return on one Windows host; OS input/IME, pixels, GPU execution, physical presentation and broader workloads remain unestablished.

Each cohort retains 11 raw files: capture.json,metadata.json,process.json,native.csv,frames.csv,stderr.log,stdout.log,.native-profile-run,contexts.csv,build-manifest.json,preparation.csv. raw-captures.csv binds all 132 in fixed schedule order. All adverse outcomes would remain ineligible for the complete gate; none occur in this capture. Earlier experiments, including both Slice 15 archives, remain separate and unchanged.

The witness captures actual widget source range/cursor/geometry once per geometry-loop widget. After root-end acknowledgement, one fresh full-build baseline frame remains alive through expected display/widget/offset proof and never uses the new reuse path. Existing production projection/caret rules, observed reservation values and current shaped buffer are shared. Peer source/display/context/witness and restored before/reset checks remain required.

Protocol 5 adds the observed refresh policy and five branch groups after the original nine, without changing 11-column preparation.csv. Deferred timers stay inside their live-refresh parent; counts match the parser/overlay graph and helper wall brackets its direct children. Total mode emits zero helper rows. Formal versions are bound to frozen-source handshakes; stripped 5→4 data cannot receive certification. Actual exit/lifetime/span/guard checks and historical 1/2/3/4 readers remain distinct.

Use PowerShell 7.3/.NET 7+ and full Git history:

```powershell
& docs/performance/2026-12-03-refresh-reuse/audit-evidence.ps1
& scripts/tests/phase8-native-refresh-reuse.ps1
& scripts/tests/phase8-native-refresh-reuse-evidence.ps1
& scripts/tests/phase8-native-refresh-reuse-audit.ps1 -Evidence ./docs/performance/2026-12-03-refresh-reuse
```

For a read-only source archive, copy this directory and pass `-Directory <copy> -Repository <repo>` to the canonical auditor. Its unique marker and safe fixed destinations precede invalidation. Strict source/tool/raw/lock/build/run/policy/graph/CPU/peer/chronology/guard checks precede publication; any failure removes all derived successes. The first positive regression copies inputs verbatim, including marker/tool pins; hidden-marker and expected-child-exit handling also work in the CI shell.

Derived files include verification.json,comparison.csv,pairs.csv,process-observations.csv,scope-gaps.csv,preparation-comparison.csv,refresh-pairs.csv,refresh-breakdown.csv plus per-run intervals/summary/work/verification. Parent/child CPU and helper wall are inclusive and cannot be added. Source payload, allocator capacity and physical presentation are not inferred from these rows.

To recapture, check out the producer, restore Cargo.lock.snapshot to root Cargo.lock, and run `scripts/build-phase8-native.ps1 -Directory <fresh-frozen-directory>`. Iterate all ordered rows of `Get-Phase8RefreshReuseSchedule` in scripts/phase8-native-refresh-reuse-evidence.ps1; call scripts/profile-phase8-native.ps1 with the frozen binary/BuildManifest, indexed preparation, optimized anchors and each row's refresh policy/fixture/role/samples/warmups. Use fresh output directories and retain every outcome. Copy environment/lock, create the matching ownership marker and cohort/raw/current-tool manifests, then run the canonical auditor. Never replace individual runs or pool producers/roles. `-AllowDirty` is unbound development-only. Capture requires Windows/GPU/window; portable audits/models run on all three CI platforms. Exact final-head six-job CI and final review results are recorded in the PR.
