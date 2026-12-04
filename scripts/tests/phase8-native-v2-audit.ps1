#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$source=Join-Path $repo 'docs/performance/2026-12-02-native-cpu-wait-v2'
. (Join-Path $repo 'scripts/phase8-native-evidence.ps1')
$root=Join-Path $repo ('target/phase-08-native-cpu-wait/audit-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root|Out-Null
function Copy-Evidence($name){
 $dir=Join-Path $root $name;New-Item -ItemType Directory -Path $dir|Out-Null;Copy-Item -Path (Join-Path $source '*') -Destination $dir -Force -Recurse
 $path=Join-Path $dir 'validation.json';$v=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;$v.tool_sha256=@{};foreach($tool in (Get-Phase8NativeToolFiles -Protocol 2)){$v.tool_sha256[$tool]=(Get-FileHash (Join-Path $repo $tool)).Hash};$v|ConvertTo-Json -Depth 10|Set-Content $path
 return $dir
}
function Audit($dir){& (Join-Path $source 'audit-evidence.ps1') -Directory $dir -Repository $repo|Out-Null}
$dir=Copy-Evidence good;Audit $dir
$v=Get-Content (Join-Path $dir 'verification.json') -Raw|ConvertFrom-Json
if($v.cohorts-ne 8-or $v.accepted_cohorts-ne 8-or $v.censored_cohorts-ne 0-or $v.accepted_samples-ne 16){throw 'Native archive membership differs'}
foreach($observation in (Import-Csv (Join-Path $dir 'process-observations.csv'))){
 $p=Get-Content (Join-Path $dir ($observation.cohort+'/process.json')) -Raw|ConvertFrom-Json
 if([decimal]$observation.ui_lifetime_cpu_ms-ne [decimal]$p.ui_cpu_100ns/10000-or [decimal]$observation.process_lifetime_cpu_ms-ne [decimal]$p.process_cpu_100ns/10000){throw 'Native process observation differs from raw lifetime counters'}
}
if(-not (Test-Path (Join-Path $dir 'scope-gaps.csv'))){throw 'Native scope-gap evidence missing'}
$gaps=@(Import-Csv (Join-Path $dir 'scope-gaps.csv'))
foreach($cohort in @('confirm-0-stages','confirm-1-stages')){
 $intervals=@(Import-Csv (Join-Path $dir ($cohort+'/intervals.csv')))
 foreach($r in ($intervals|Where-Object {$_.parent-ceq '0'-and $_.kind-cne 'control'})){
  $cpu=[decimal]0;foreach($child in ($intervals|Where-Object parent -CEQ $r.seq)){$cpu+=[decimal]$child.ui_cpu_ns}
  foreach($gap in ($gaps|Where-Object {$_.cohort-ceq $cohort-and $_.root-ceq $r.seq})){$cpu+=[decimal]$gap.ui_cpu_ns}
  if($cpu-ne [decimal]$r.ui_cpu_ns){throw 'Native direct scopes plus gaps do not partition UI CPU'}
 }
}
$cases=1
foreach($case in @('missing','order','source','tool','run-replay','raw-censor','counter','frame','guard','stale')){
 $dir=Copy-Evidence $case
 switch($case){
  missing{$path=Join-Path $dir 'cohorts.csv';$r=@(Import-Csv $path);$r[1..($r.Count-1)]|Export-Csv $path -NoTypeInformation}
  order{$path=Join-Path $dir 'cohorts.csv';$r=@(Import-Csv $path);$x=$r[0];$r[0]=$r[1];$r[1]=$x;$r|Export-Csv $path -NoTypeInformation}
  source{$path=Join-Path $dir 'environment.json';$e=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;$e.source_sha256['examples/ime-lab/src/native_profile.rs']='0'*64;$e|ConvertTo-Json -Depth 12|Set-Content $path}
  tool{$path=Join-Path $dir 'validation.json';$e=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;$e.tool_sha256['scripts/extract-phase8-native.ps1']='0'*64;$e|ConvertTo-Json -Depth 12|Set-Content $path}
  run-replay{foreach($file in @('capture.json','metadata.json','process.json','native.csv','frames.csv','stderr.log','stdout.log')){Copy-Item -LiteralPath (Join-Path $dir "confirm-0-total/$file") -Destination (Join-Path $dir "confirm-1-total/$file") -Force}}
  raw-censor{[IO.File]::WriteAllText((Join-Path $dir 'confirm-0-stages/native.csv'),'torn')}
  counter{$path=Join-Path $dir 'confirm-0-total/native.csv';$r=@(Import-Csv $path);$r[-1].thread_user_100ns='0';$r|Export-Csv $path -NoTypeInformation}
  frame{$path=Join-Path $dir 'confirm-0-total/frames.csv';$r=@(Import-Csv $path);$r[-1].source_digest='0';$r|Export-Csv $path -NoTypeInformation}
  guard{$path=Join-Path $dir 'confirm-0-total/process.json';$p=Get-Content $path -Raw|ConvertFrom-Json;$p.observed_peak_working_set_bytes='NaN';$p|ConvertTo-Json|Set-Content $path}
  stale{Audit $dir;[IO.File]::WriteAllText((Join-Path $dir 'confirm-0-total/native.csv'),'torn')}
 }
 $failure=$null;try{Audit $dir}catch{$failure=$_.Exception.Message}
 if($null-eq $failure){throw "Native archive corruption accepted: $case"}
 foreach($name in @('verification.json','comparison.csv','process-observations.csv','scope-gaps.csv')){if(Test-Path (Join-Path $dir $name)){throw "Native stale success survives: $case/$name"}}
 foreach($cohort in (Get-Phase8NativeSchedule -Protocol 2)){foreach($name in @('verification.json','intervals.csv','summary.csv')){if(Test-Path (Join-Path $dir ($cohort.cohort+'/'+$name))){throw "Native per-run stale success survives: $case/$($cohort.cohort)/$name"}}}
 $cases++;Write-Output "PASS $case"
}
Write-Output "PASS: $cases native archive integrity cases ($root)"
