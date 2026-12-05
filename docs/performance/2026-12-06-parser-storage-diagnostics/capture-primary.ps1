$ErrorActionPreference='Stop'
. ./scripts/phase8-edit-costs-evidence.ps1
$own=(Resolve-Path -LiteralPath target/phase-08-parser-storage-costs).ProviderPath
$frozen=Join-Path $own frozen-candidate
foreach($kind in 'cpu','allocation'){
 $dir=Join-Path $own ('primary-'+$kind)
 if(Test-Path -LiteralPath $dir){throw 'Fresh primary schedule root required'}
 New-Item -ItemType Directory $dir|Out-Null
 [IO.File]::WriteAllText((Join-Path $dir '.edit-cost-archive'),('phase8-edit-costs-v4/'+$kind),[Text.UTF8Encoding]::new($false))
 foreach($file in @('environment.json','cpu-build.json','allocation-build.json','cpu-cargo.jsonl','allocation-cargo.jsonl','cpu-build.log','allocation-build.log','Cargo.lock.snapshot')){Copy-Item -LiteralPath (Join-Path $frozen $file) -Destination (Join-Path $dir $file)}
 foreach($s in @(Get-Phase8EditCostSchedule)){
  & (Get-Command pwsh).Source -NoProfile -File scripts/profile-phase8-edit-costs.ps1 -Binary (Join-Path $frozen ($kind+'.exe')) -BuildManifest (Join-Path $frozen ($kind+'-build.json')) -Directory (Join-Path $dir $s.cohort) -Fixture $s.fixture -Role $s.role -Policy $s.policy -Measurement $kind -Samples $s.samples -Warmups $s.warmups -Protocol 4
  if($LASTEXITCODE-ne 0){throw "Parser storage primary schedule failed: $kind/$($s.cohort)"}
  "Captured $kind/$($s.cohort)"
 }
}
'Completed full24process parser storage schedules'
