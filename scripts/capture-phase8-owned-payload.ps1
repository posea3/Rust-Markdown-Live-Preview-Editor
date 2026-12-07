#Requires -Version 7.3
param([Parameter(Mandatory)][string]$BuildDirectory,[Parameter(Mandatory)][string]$Directory,
 [Parameter(Mandatory)][ValidateSet('baseline','optimized')][string]$Policy)
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot phase8-owned-payload.ps1)
$buildRoot=(Resolve-Path -LiteralPath $BuildDirectory).ProviderPath
$root=[IO.Path]::GetFullPath($Directory);if(Test-Path -LiteralPath $root){throw 'Owned payload schedule requires fresh output'}
New-Item -ItemType Directory $root|Out-Null
$catalog=[Collections.Generic.List[object]]::new();$head=(git -C $repo rev-parse HEAD).Trim()
foreach($kind in 'parse-cpu','parse-allocation','constructor-cpu','constructor-growth','legacy-normal','legacy-detail'){
 $build=Get-Content (Join-Path $buildRoot ($kind+'-build.json')) -Raw|ConvertFrom-Json -AsHashtable
 if($build.source_commit-cne $head-or @(git -C $repo status --porcelain -uno).Count){throw 'Owned payload schedule source differs'}
 $fixtures=if($kind.StartsWith('constructor-',[StringComparison]::Ordinal)){@('mixed-1mb','metadata-dense','single-line')}else{@(Get-Phase8OwnedPayloadFixtures)}
 foreach($fixture in $fixtures){
  $name=$kind+'-'+$fixture;$dir=Join-Path $root $name;$binary=Join-Path $buildRoot ($kind+'.exe')
  if((Get-FileHash $binary).Hash-cne $build.binary_sha256){throw 'Owned payload schedule frozen binary differs'}
  $started=[DateTimeOffset]::UtcNow.ToString('o');$run='';$status='failed';$errorText=''
  try{
   if($kind.StartsWith('legacy-',[StringComparison]::Ordinal)){
    & (Join-Path $PSScriptRoot profile-phase8-owned-pipeline.ps1) -Fixtures @($fixture) -Samples 1 -Warmups 0 -NoLayout -BinaryPath $binary -OutputDirectory $dir
    $p=@(Import-Csv (Join-Path $dir processes.csv));if($p.Count-ne 1-or $p[0].status-cne 'completed'-or $p[0].exit_code-ne '0'){throw 'Owned payload legacy process failed'}
    if($kind-ceq 'legacy-detail'){foreach($extract in 'allocations','init-allocations','ownership','builder','storage'){& (Join-Path $PSScriptRoot ('extract-phase8-'+$extract+'.ps1')) -Directory $dir|Out-Null}}
   }else{
    $iterations=if($kind-ceq 'parse-cpu'){16}elseif($kind-ceq 'constructor-cpu'){32}else{1}
    & (Join-Path $PSScriptRoot profile-phase8-owned-payload.ps1) -Binary $binary -BuildManifest (Join-Path $buildRoot ($kind+'-build.json')) -Directory $dir -Fixture $fixture -Route $build.route -Policy $Policy -Iterations $iterations
    $run=(Get-Content (Join-Path $dir capture.json) -Raw|ConvertFrom-Json).run_id
   }
   $status='completed'
  }catch{$errorText=$_.Exception.Message}
  $catalog.Add([pscustomobject][ordered]@{directory=$name;kind=$kind;fixture=$fixture;policy=$Policy;source_commit=$head;binary_sha256=$build.binary_sha256;run_id=$run;started_utc=$started;finished_utc=[DateTimeOffset]::UtcNow.ToString('o');status=$status;error=$errorText})
  $catalog|Export-Csv (Join-Path $root catalog.csv) -NoTypeInformation
  if($status-cne 'completed'){throw "Owned payload schedule failed; original attempt retained: $name/$errorText"}
 }
}
if($catalog.Count-ne 42){throw 'Owned payload schedule membership differs'}
"Completed fixed42process owned payload $Policy schedule"
