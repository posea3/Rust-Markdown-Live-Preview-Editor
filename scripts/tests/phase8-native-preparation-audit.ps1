#Requires -Version 7.3
param([string]$Evidence)
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo 'scripts/phase8-native-preparation-evidence.ps1')
. (Join-Path $PSScriptRoot 'support/native-preparation-fixture.ps1')
$root=Join-Path $repo ('target/phase-08-render-preparation/audit-'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory $root -Force|Out-Null
$source=if($Evidence){[IO.Path]::GetFullPath($Evidence)}else{Join-Path $root 'synthetic'}
if(-not $Evidence){New-Phase8PreparationFixture -Directory $source -Repository $repo}
function Copy-Evidence($name){
 $dir=Join-Path $root $name;New-Item -ItemType Directory $dir|Out-Null;Copy-Item -Path (Join-Path $source '*') -Destination $dir -Force -Recurse
 $path=Join-Path $dir 'validation.json';$v=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable
 foreach($file in (Get-Phase8PreparationToolFiles)){$v.tool_sha256[$file]=(Get-FileHash (Join-Path $repo $file)).Hash};$v|ConvertTo-Json -Depth 12|Set-Content $path
 return $dir
}
function Repin($dir){
 $path=Join-Path $dir 'raw-captures.csv';$raw=@(Import-Csv $path);foreach($r in $raw){$r.sha256=(Get-FileHash (Join-Path $dir ($r.cohort+'/'+$r.file))).Hash};$raw|Export-Csv $path -NoTypeInformation
 $path=Join-Path $dir 'validation.json';$v=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;$v.raw_manifest_sha256=(Get-FileHash (Join-Path $dir 'raw-captures.csv')).Hash;$v|ConvertTo-Json -Depth 12|Set-Content $path
}
function Audit($dir){& (Join-Path $repo 'docs/performance/2026-12-02-render-preparation/audit-evidence.ps1') -Directory $dir -Repository $repo|Out-Null}
# Positive fixture is complete before invoking the real archive command.
$dir=Join-Path $root 'initial';New-Item -ItemType Directory $dir|Out-Null;Copy-Item -Path (Join-Path $source '*') -Destination $dir -Recurse -Force
Audit $dir
$v=Get-Content (Join-Path $dir 'verification.json') -Raw|ConvertFrom-Json
if($v.cohorts-ne 12-or $v.accepted_cohorts-ne 12-or $v.accepted_samples-ne 20-or $v.accepted_warmups-ne 4-or $v.mapping_proofs-ne 60-or -not $v.optimization_accepted){throw 'Preparation archive/gate membership differs'}
if(-not $Evidence-and $v.ui_cpu_reduction_percent-ne 50){throw 'Preparation synthetic literal gate differs'}
$cases=1
foreach($case in @('missing','order','source','tool','mapping','peer-mapping','unit','stage','strategy','manifest','replay','missing-reset','stale')){
 $dir=Copy-Evidence $case
 switch($case){
  missing{$path=Join-Path $dir 'cohorts.csv';$r=@(Import-Csv $path);$r[1..($r.Count-1)]|Export-Csv $path -NoTypeInformation}
  order{$path=Join-Path $dir 'cohorts.csv';$r=@(Import-Csv $path);$swap=$r[0];$r[0]=$r[1];$r[1]=$swap;$r|Export-Csv $path -NoTypeInformation}
  source{$path=Join-Path $dir 'environment.json';$e=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;$e.source_sha256['examples/ime-lab/src/main.rs']='0'*64;$e|ConvertTo-Json -Depth 12|Set-Content $path;$hash=(Get-FileHash $path).Hash;$path=Join-Path $dir 'validation.json';$v=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;$v.environment_sha256=$hash;$v|ConvertTo-Json -Depth 12|Set-Content $path}
  tool{$path=Join-Path $dir 'validation.json';$e=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;$e.tool_sha256['scripts/extract-phase8-native.ps1']='0'*64;$e|ConvertTo-Json -Depth 12|Set-Content $path}
  mapping{$path=Join-Path $dir 'native-0-stages-indexed/preparation.csv';$r=@(Import-Csv $path);$r[-1].reference_digest='999';$r|Export-Csv $path -NoTypeInformation;Repin $dir}
  peer-mapping{$path=Join-Path $dir 'native-0-stages-indexed/preparation.csv';$r=@(Import-Csv $path);$r[-1].digest='999';$r[-1].reference_digest='999';$r|Export-Csv $path -NoTypeInformation;Repin $dir}
  unit{$path=Join-Path $dir 'native-0-stages-indexed/preparation.csv';$r=@(Import-Csv $path);$r[1].units=[string]([long]$r[1].calls*65);$r|Export-Csv $path -NoTypeInformation;Repin $dir}
  stage{$path=Join-Path $dir 'native-0-stages-indexed/native.csv';$r=@(Import-Csv $path);foreach($row in $r){if($row.stage-ceq 'table_specs'){$row.stage='table_buffers'}elseif($row.stage-ceq 'table_buffers'){$row.stage='table_specs'}};$r|Export-Csv $path -NoTypeInformation;Repin $dir}
  strategy{$path=Join-Path $dir 'native-0-total-indexed/capture.json';$c=Get-Content $path -Raw|ConvertFrom-Json;$c.preparation='legacy';$c|ConvertTo-Json|Set-Content $path;Repin $dir}
  manifest{[IO.File]::AppendAllText((Join-Path $dir 'native-0-total-indexed/build-manifest.json'),' ');Repin $dir}
  replay{foreach($file in (Get-Phase8PreparationRawFiles)){Copy-Item -LiteralPath (Join-Path $dir ('native-0-total-legacy/'+$file)) -Destination (Join-Path $dir ('native-1-total-legacy/'+$file)) -Force};Repin $dir}
  missing-reset{$path=Join-Path $dir 'native-0-stages-indexed/preparation.csv';$r=@(Import-Csv $path);$r[0..($r.Count-2)]|Export-Csv $path -NoTypeInformation;Repin $dir}
  stale{Audit $dir;[IO.File]::WriteAllText((Join-Path $dir 'native-0-total-legacy/native.csv'),'torn')}
 }
 $failure=$null;try{Audit $dir}catch{$failure=$_.Exception.Message}
 if(-not $failure){throw "Preparation archive corruption accepted: $case"}
 foreach($name in @('verification.json','comparison.csv','pairs.csv','process-observations.csv','scope-gaps.csv','preparation-comparison.csv')){if(Test-Path (Join-Path $dir $name)){throw "Preparation stale aggregate survives: $case/$name"}}
 foreach($s in (Get-Phase8PreparationSchedule)){foreach($name in @('verification.json','intervals.csv','summary.csv','preparation-summary.csv')){if(Test-Path (Join-Path $dir ($s.cohort+'/'+$name))){throw "Preparation stale per-run success survives: $case/$($s.cohort)/$name"}}}
 $cases++;Write-Output "PASS $case"
}
$dir=Copy-Evidence derived;Audit $dir;$expected=Get-Content (Join-Path $dir 'verification.json') -Raw|ConvertFrom-Json
foreach($name in @('verification.json','comparison.csv','pairs.csv','preparation-comparison.csv','native-0-stages-indexed/preparation-summary.csv')){[IO.File]::WriteAllText((Join-Path $dir $name),'forged success')};Audit $dir
$actual=Get-Content (Join-Path $dir 'verification.json') -Raw|ConvertFrom-Json
if($actual.ui_cpu_reduction_percent-ne $expected.ui_cpu_reduction_percent-or -not $actual.optimization_accepted){throw 'Preparation derived gate was trusted instead of recomputed'};$cases++
$dir=Copy-Evidence censored;$path=Join-Path $dir 'native-1-total-legacy/process.json';$p=Get-Content $path -Raw|ConvertFrom-Json;$p.status='timeout';$p.exit_code=1;$p.done=$false;$p.elapsed_ms=90000;$p.error='Native deadline';$p|ConvertTo-Json|Set-Content $path
$path=Join-Path $dir 'cohorts.csv';$r=@(Import-Csv $path);$r[-1].status='timeout';$r[-1].accepted='False';$r[-1].reason='Native deadline';$r|Export-Csv $path -NoTypeInformation;Repin $dir;Audit $dir
$v=Get-Content (Join-Path $dir 'verification.json') -Raw|ConvertFrom-Json
if($v.censored_cohorts-ne 1-or $v.accepted_cohorts-ne 11-or $v.optimization_accepted-or (Test-Path (Join-Path $dir 'native-1-total-legacy/verification.json'))){throw 'Preparation censored process promoted to optimization evidence'};$cases++
Write-Output "PASS: $cases preparation archive integrity cases ($root)"
