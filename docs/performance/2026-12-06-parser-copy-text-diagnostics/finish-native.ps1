$ErrorActionPreference='Stop';$own='target/phase-08-parser-copy-text-costs';$pwsh=(Get-Command pwsh).Source
foreach($action in 'edit','selection'){foreach($role in 'total','stages'){
 $name='native-isolated-'+$action+'-'+$role
 & $pwsh -NoProfile -File scripts/profile-phase8-native.ps1 -Binary (Join-Path $own frozen-native/native-host.exe) -BuildManifest (Join-Path $own frozen-native/environment.json) -Directory (Join-Path $own $name) -Fixture mixed-10kb -Role $role -FirstRefresh optimized -Action $action -Samples 1 -Warmups 0 *> (Join-Path $own ($name+'.log'))
 if($LASTEXITCODE){throw "Isolated native smoke failed: $name"}
 "Completed $name"
}}
'PASS four990c6d8native6smokes in isolated observer processes'
