param([ValidateSet('baseline','candidate')][string]$Stage)
$ErrorActionPreference='Stop';$own='target/phase-08-parser-copy-text-costs'
$kernel=Join-Path $own ('frozen-'+$Stage+'-kernels');$legacy=Join-Path $own ('frozen-'+$Stage+'-diagnostics')
$fixtures=@('mixed-10kb','mixed-100kb','mixed-1mb','mixed-10mb','single-line','metadata-dense')
$policy=if($Stage-ceq 'baseline'){'baseline'}else{'optimized'}
foreach($mode in 'cpu','allocation'){
 foreach($f in $fixtures){
  & ./scripts/profile-phase8-parser-copy-kernels.ps1 -Binary (Join-Path $kernel ($mode+'.exe')) -BuildManifest (Join-Path $kernel ($mode+'-build.json')) -Directory (Join-Path $own ($Stage+'-kernel-'+$mode+'-'+$f+'-parse')) -Fixture $f -Route parse -Policy $policy -Iterations 16
 }
}
foreach($f in @('mixed-1mb','metadata-dense','single-line')){
 foreach($p in @($(if($Stage-ceq 'baseline'){'pr39'}else{@()}),$policy)|Where-Object {$_}){
  & ./scripts/profile-phase8-parser-copy-kernels.ps1 -Binary (Join-Path $kernel cpu.exe) -BuildManifest (Join-Path $kernel cpu-build.json) -Directory (Join-Path $own ($Stage+'-kernel-cpu-'+$f+'-constructor-'+$p)) -Fixture $f -Route constructor -Policy $p -Iterations 32
 }
}
foreach($f in $fixtures){
 foreach($p in @($policy)+$(if($Stage-ceq 'baseline'-and $f-cin @('mixed-1mb','metadata-dense','single-line')){@('pr39')}else{@()})){
  & ./scripts/profile-phase8-parser-copy-kernels.ps1 -Binary (Join-Path $kernel growth.exe) -BuildManifest (Join-Path $kernel growth-build.json) -Directory (Join-Path $own ($Stage+'-kernel-growth-'+$f+'-'+$p)) -Fixture $f -Route growth -Policy $p -Iterations 1
 }
}
foreach($mode in 'normal','detail'){
 $dir=Join-Path $own ($Stage+'-parse-'+$mode)
 & ./scripts/profile-phase8.ps1 -Fixtures $fixtures -Samples 1 -Warmups 0 -NoLayout -BinaryPath (Join-Path $legacy ($mode+'.exe')) -OutputDirectory $dir
 $m=Get-Content (Join-Path $legacy ($mode+'-build.json')) -Raw|ConvertFrom-Json -AsHashtable
 $tools=@{};foreach($f in @('scripts/profile-phase8.ps1','scripts/phase8-csv-records.ps1','scripts/extract-phase8-allocations.ps1','scripts/extract-phase8-init-allocations.ps1','scripts/extract-phase8-ownership.ps1','scripts/extract-phase8-builder.ps1','scripts/extract-phase8-storage.ps1','scripts/phase8-storage-models.ps1')){$tools[$f]=@(Get-Phase8IdentityHashes ([IO.File]::ReadAllBytes((Join-Path $PWD $f))))[0]}
 @{schema=1;mode=$mode;source_commit=$m.source_commit;binary_sha256=$m.binary_sha256;tool_sha256=$tools}|ConvertTo-Json -Depth 5|Set-Content (Join-Path $dir capture-tools.json)
 if($mode-ceq 'detail'){foreach($s in @('allocations','init-allocations','ownership','builder','storage')){& ('./scripts/extract-phase8-'+$s+'.ps1') -Directory $dir}}
}
if($Stage-ceq 'baseline'){
 $hostDir=Join-Path $own frozen-baseline
 foreach($kind in 'cpu','allocation'){
  & ./scripts/profile-phase8-edit-costs.ps1 -Binary (Join-Path $hostDir ($kind+'.exe')) -BuildManifest (Join-Path $hostDir ($kind+'-build.json')) -Directory (Join-Path $own ('baseline-probe-'+$kind)) -Fixture mixed-10kb -Role stages -Policy baseline -Measurement $kind -Samples 3 -Warmups 1 -Protocol 5
 }
}
"Completed parser copy $Stage probes"
