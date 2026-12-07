param([ValidateSet('baseline','candidate')][string]$Stage='baseline')
$ErrorActionPreference='Stop'
$repo=$PWD.ProviderPath;$own=Join-Path $repo target/phase-08-parser-storage-costs
$hostBuild=Join-Path $own ('frozen-'+$Stage);$diagBuild=Join-Path $own ('frozen-'+$Stage+'-diagnostics')
$policy=if($Stage-ceq 'baseline'){'baseline'}else{'optimized'}
foreach($kind in 'cpu','allocation'){foreach($fixture in 'mixed-10kb','mixed-1mb'){
 & (Get-Command pwsh).Source -NoProfile -File scripts/profile-phase8-edit-costs.ps1 -Binary (Join-Path $hostBuild ($kind+'.exe')) -BuildManifest (Join-Path $hostBuild ($kind+'-build.json')) -Directory (Join-Path $own ($Stage+'-'+$kind+'-'+$fixture)) -Fixture $fixture -Role stages -Policy $policy -Measurement $kind -Samples 1 -Warmups 0 -Protocol 4
 if($LASTEXITCODE-ne 0){throw "Parser-storage $Stage host probe failed: $kind/$fixture"}
}}
. ./scripts/phase8-edit-costs-provenance.ps1
$tools=@('scripts/profile-phase8.ps1','scripts/phase8-csv-records.ps1','scripts/extract-phase8-allocations.ps1','scripts/extract-phase8-init-allocations.ps1','scripts/extract-phase8-builder.ps1','scripts/extract-phase8-ownership.ps1','scripts/extract-phase8-storage.ps1','scripts/phase8-storage-models.ps1')
$head=(git rev-parse HEAD).Trim();$pins=[ordered]@{}
foreach($tool in $tools){$bytes=Read-Phase8GitBytes $repo @('show',($head+':'+$tool)) 'Parser diagnostic capture tool unavailable';$pins[$tool]=@(Get-Phase8IdentityHashes $bytes)[0];Assert-Phase8Identity $pins[$tool] ([IO.File]::ReadAllBytes((Join-Path $repo $tool))) 'Parser diagnostic capture tool changed'}
foreach($mode in 'normal','detail'){
 $dir=Join-Path $own ($Stage+'-parse-'+$mode)
 & ./scripts/profile-phase8.ps1 -Fixtures @('mixed-10kb','mixed-100kb','mixed-1mb','mixed-10mb','single-line','metadata-dense') -Samples 1 -Warmups 0 -TimeoutSeconds 90 -MaxWorkingSetBytes 1500000000 -NoLayout -BinaryPath (Join-Path $diagBuild ($mode+'.exe')) -OutputDirectory $dir
 $processes=@(Import-Csv (Join-Path $dir processes.csv))
 if($processes.Count-ne 6-or @($processes|Where-Object {$_.status-cne 'completed'-or $_.exit_code-ne '0'}).Count){throw "Parser diagnostic incomplete outcome: $Stage/$mode"}
 @{schema=1;source_commit=$head;mode=$mode;binary_sha256=(Get-FileHash (Join-Path $diagBuild ($mode+'.exe'))).Hash;tool_sha256=$pins}|ConvertTo-Json -Depth 5|Set-Content (Join-Path $dir capture-tools.json)
 if($mode-ceq 'detail'){
  foreach($tool in @('scripts/extract-phase8-allocations.ps1','scripts/extract-phase8-init-allocations.ps1','scripts/extract-phase8-ownership.ps1','scripts/extract-phase8-builder.ps1','scripts/extract-phase8-storage.ps1')){& $tool -Directory $dir}
 }
}
"Completed $Stage attribution probes:4host+6normal+6detail"
