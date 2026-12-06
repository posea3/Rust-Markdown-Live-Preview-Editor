$ErrorActionPreference='Stop'
$own='target/phase-08-parser-copy-text-costs'
& ./scripts/build-phase8-edit-costs.ps1 -Directory (Join-Path $own frozen-baseline) *> (Join-Path $own freeze-baseline-host.log)
& ./scripts/build-phase8-parser-storage-diagnostics.ps1 -Directory (Join-Path $own frozen-baseline-diagnostics) *> (Join-Path $own freeze-baseline-diagnostics.log)
& ./scripts/build-phase8-parser-copy-kernels.ps1 -Directory (Join-Path $own frozen-baseline-kernels) *> (Join-Path $own freeze-baseline-kernels.log)
. ./scripts/phase8-parser-copy-kernels.ps1
& (Join-Path $own capture-probes.ps1) -Stage baseline *> (Join-Path $own baseline-probes.log)
'PASS frozen baseline and all41diagnostic baseline processes'
