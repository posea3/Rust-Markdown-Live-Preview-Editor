$ErrorActionPreference='Stop';$own='target/phase-08-parser-copy-text-costs';$frozen=Join-Path $own frozen-primary-b
. ./scripts/phase8-edit-costs-audit.ps1
foreach($kind in 'cpu','allocation'){
 $dir=Join-Path $own ('primary-b-'+$kind);if(Test-Path $dir){throw 'Primary parser copy output must be fresh'};New-Item -ItemType Directory $dir|Out-Null
 foreach($name in @('environment.json','Cargo.lock.snapshot','cpu-build.json','cpu-build.log','cpu-cargo.jsonl','allocation-build.json','allocation-build.log','allocation-cargo.jsonl')){Copy-Item -LiteralPath (Join-Path $frozen $name) -Destination $dir}
 [IO.File]::WriteAllText((Join-Path $dir .edit-cost-archive),('phase8-edit-costs-v5/'+$kind),[Text.UTF8Encoding]::new($false))
 foreach($s in @(Get-Phase8EditCostSchedule)){
  & ./scripts/profile-phase8-edit-costs.ps1 -Binary (Join-Path $frozen ($kind+'.exe')) -BuildManifest (Join-Path $frozen ($kind+'-build.json')) -Directory (Join-Path $dir $s.cohort) -Fixture $s.fixture -Role $s.role -Policy $s.policy -Measurement $kind -Samples $s.samples -Warmups $s.warmups -Protocol 5
  "Captured $kind/$($s.cohort)"
 }
 $pins=[ordered]@{};foreach($file in Get-Phase8EditCostRawFiles|Sort-Object){$pins[$file]=(Get-FileHash (Join-Path $dir $file)).Hash}
 @{schema=1;measurement=$kind;files=$pins}|ConvertTo-Json -Depth 5|Set-Content (Join-Path $dir raw.manifest.json)
 $tools=[ordered]@{};foreach($file in Get-Phase8EditCostToolFiles -Protocol 5|Sort-Object){$tools[$file]=@(Get-Phase8IdentityHashes ([IO.File]::ReadAllBytes((Join-Path $PWD $file))))[0]}
 @{schema=1;tool_sha256=$tools}|ConvertTo-Json -Depth 5|Set-Content (Join-Path $dir validation.json)
}
$result=Invoke-Phase8EditCostAudit (Join-Path $own primary-b-cpu) (Join-Path $own primary-b-allocation) $PWD.ProviderPath -Protocol 5
$result|ConvertTo-Json -Depth 8|Set-Content (Join-Path $own result-b.json)
'Completed full24process parser copy text schedules'
