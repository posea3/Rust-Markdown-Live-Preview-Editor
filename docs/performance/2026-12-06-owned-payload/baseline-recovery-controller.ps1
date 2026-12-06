#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=(Get-Location).ProviderPath;$own=Join-Path $repo target/phase-08-owned-payload-costs
$root=Join-Path $own baseline;$buildRoot=Join-Path $own baseline-build
$initial=@(Import-Csv (Join-Path $root catalog.csv))
if($initial.Count-ne 25-or $initial[-1].directory-cne 'legacy-normal-mixed-10kb'-or $initial[-1].status-cne 'failed'-or $initial[-1].error-cne 'Missing/calibration-incompatible allocation mode'){throw 'Baseline recovery original outcome differs'}
$p=@(Import-Csv (Join-Path $root legacy-normal-mixed-10kb/processes.csv))
if($p.Count-ne 1-or $p[0].status-cne 'completed'-or $p[0].exit_code-ne '0'){throw 'Baseline recovery runtime did not complete'}
Copy-Item -LiteralPath (Join-Path $root catalog.csv) -Destination (Join-Path $root catalog.initial-failed.csv)
$catalog=[Collections.Generic.List[object]]::new();foreach($row in $initial){$catalog.Add($row)}
$catalog[24].status='completed';$catalog[24].error='recovered postprocessing only; original failure retained in catalog.initial-failed.csv'
$head=(git rev-parse HEAD).Trim()
foreach($kind in 'legacy-normal','legacy-detail'){
 $build=Get-Content (Join-Path $buildRoot ($kind+'-build.json')) -Raw|ConvertFrom-Json
 if($head-cne $build.source_commit-or @(git status --porcelain -uno).Count){throw 'Baseline recovery source differs'}
 foreach($fixture in @('mixed-10kb','mixed-100kb','mixed-1mb','mixed-10mb','single-line','metadata-dense','metadata-scalars','deep-single','deep-wide')){
  if($kind-ceq 'legacy-normal'-and $fixture-ceq 'mixed-10kb'){continue}
  $name=$kind+'-'+$fixture;$dir=Join-Path $root $name;$started=[DateTimeOffset]::UtcNow.ToString('o')
  $binary=Join-Path $buildRoot ($kind+'.exe')
  if((Get-FileHash $binary).Hash-cne $build.binary_sha256){throw 'Recovery frozen binary differs'}
  & ./scripts/profile-phase8-owned-pipeline.ps1 -Fixtures @($fixture) -Samples 1 -Warmups 0 -NoLayout -BinaryPath $binary -OutputDirectory $dir
  $p=@(Import-Csv (Join-Path $dir processes.csv));if($p.Count-ne 1-or $p[0].status-cne 'completed'-or $p[0].exit_code-ne '0'){throw 'Recovery runtime failed'}
  if($kind-ceq 'legacy-detail'){foreach($extract in 'allocations','init-allocations','ownership','builder','storage'){& ('./scripts/extract-phase8-'+$extract+'.ps1') -Directory $dir|Out-Null}}
  $catalog.Add([pscustomobject][ordered]@{directory=$name;kind=$kind;fixture=$fixture;policy='baseline';source_commit=$head;binary_sha256=$build.binary_sha256;run_id='';started_utc=$started;finished_utc=[DateTimeOffset]::UtcNow.ToString('o');status='completed';error=''})
  $catalog|Export-Csv (Join-Path $root catalog.csv) -NoTypeInformation
 }
}
if($catalog.Count-ne 42){throw 'Recovery membership differs'}
'Completed remaining17process baseline schedule; no timed attempt replaced'
