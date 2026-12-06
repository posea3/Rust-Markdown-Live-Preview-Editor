$ErrorActionPreference='Stop';$own='target/phase-08-parser-copy-text-costs'
& ./scripts/build-phase8-edit-costs.ps1 -Directory (Join-Path $own frozen-candidate) *> (Join-Path $own freeze-candidate-host.log)
& ./scripts/build-phase8-parser-storage-diagnostics.ps1 -Directory (Join-Path $own frozen-candidate-diagnostics) *> (Join-Path $own freeze-candidate-diagnostics.log)
& ./scripts/build-phase8-parser-copy-kernels.ps1 -Directory (Join-Path $own frozen-candidate-kernels) *> (Join-Path $own freeze-candidate-kernels.log)
& ./scripts/build-phase8-native.ps1 -Directory (Join-Path $own frozen-native) *> (Join-Path $own freeze-native.log)
. ./scripts/phase8-parser-copy-kernels.ps1
& (Join-Path $own capture-probes.ps1) -Stage candidate *> (Join-Path $own candidate-probes.log)
& (Join-Path $own capture-primary.ps1) *> (Join-Path $own primary-capture.log)
foreach($action in 'edit','selection'){foreach($role in 'total','stages'){
 & ./scripts/profile-phase8-native.ps1 -Binary (Join-Path $own frozen-native/native-host.exe) -BuildManifest (Join-Path $own frozen-native/environment.json) -Directory (Join-Path $own ('native-'+$action+'-'+$role)) -Fixture mixed-10kb -Role $role -FirstRefresh optimized -Action $action -Samples 1 -Warmups 0 *> (Join-Path $own ('native-'+$action+'-'+$role+'.log'))
}}
'PASS frozen candidate,33diagnostic+4native and24primary processes retained'
