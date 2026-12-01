#Requires -Version 7.3
param([switch]$ReviewOnly,[switch]$ConstructorOnly)
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$source=Join-Path $repo 'docs/performance/2026-12-01-parse-latency'
. (Join-Path $repo 'scripts/phase8-parse-latency-identities.ps1')
$root=Join-Path $repo ('target/phase-08-native-cpu-wait/latency-audit-tests-'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory -Force $root|Out-Null
function Copy-Evidence($name){
 $dir=Join-Path $root $name;New-Item -ItemType Directory $dir|Out-Null;Copy-Item -Path (Join-Path $source '*') -Destination $dir -Recurse -Force
 # A regression edits this test or its auditor before capture-time pins change.
 # Reanalysis uses the actual current tools, except in the explicit false-pin case.
 $path=Join-Path $dir 'validation.json';$v=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable
 $v.tool_sha256=@{};foreach($tool in (Get-Phase8LatencyToolFiles)){$v.tool_sha256[$tool]=(Get-FileHash (Join-Path $repo $tool)).Hash}
 $v|ConvertTo-Json -Depth 12|Set-Content $path
 return $dir
}
function Audit($dir){& (Join-Path $source 'audit-evidence.ps1') -Directory $dir -Repository $repo|Out-Null}
function Reject($dir,$pattern){$failure=$null;try{Audit $dir}catch{$failure=$_.Exception.Message};if($null-eq $failure-or $failure-notlike $pattern){throw "Expected $pattern; observed $failure"}}
$dir=Copy-Evidence good;Audit $dir;$v=Get-Content (Join-Path $dir 'verification.json') -Raw|ConvertFrom-Json
if($v.cohorts-ne 107-or $v.kernel_cohorts-ne 95-or $v.pipeline_cohorts-ne 12-or $v.accepted_kernel_samples-ne 1746-or $v.unaccepted_trials-ne 1){throw 'Latency archive membership differs'}
$cases=1;$failures=[Collections.Generic.List[string]]::new()
$legacy=@('duplicate','order','missing','digest','stage','source','tool','pin','excluded')
$review=@('pipeline-fixture','pipeline-extra','pipeline-order','pipeline-kind','pipeline-ns','pipeline-log-torn','pipeline-log-order','pipeline-elapsed-nan','pipeline-elapsed-over','pipeline-peak','pipeline-summary','pipeline-summary-nan','pipeline-summary-missing','replay','excluded-log','stale')
$constructor=@('constructor-case','constructor-identity','constructor-source')
$selected=if($ConstructorOnly){$constructor}elseif($ReviewOnly){$review}else{$legacy+$review+$constructor}
foreach($case in $selected){
 $dir=Copy-Evidence $case
 $pipeline=Join-Path $dir 'pipeline-a1'
 switch($case){
  duplicate{$path=Join-Path $dir 'cohorts.csv';$rows=@(Import-Csv $path);$rows[0]|Export-Csv $path -Append -NoTypeInformation;$message='*cohort membership*'}
  order{$path=Join-Path $dir 'cohorts.csv';$rows=@(Import-Csv $path);$swap=$rows[0];$rows[0]=$rows[1];$rows[1]=$swap;$rows|Export-Csv $path -NoTypeInformation;$message='*cohort schedule*'}
  missing{$path=Join-Path $dir 'factor-normal-0-old/kernel.csv';$text=[IO.File]::ReadAllText($path);$changed=[regex]::Replace($text,'(?m)^timing,sample,19,[^\n]*\n','');if($changed-ceq $text){throw 'Missing mutation failed'};[IO.File]::WriteAllText($path,$changed);$message='*stdout membership*'}
  digest{$path=Join-Path $dir 'factor-normal-0-canonical/kernel.csv';$text=[IO.File]::ReadAllText($path);$parts=($text-split '\r?\n')[0]-split ',';$old=($parts-join ',');$parts[5]='0';[IO.File]::WriteAllText($path,$text.Replace($old,($parts-join ',')));$message='*semantic identity*'}
  stage{$path=Join-Path $dir 'factor-stage-0-old/kernel.log';$text=[IO.File]::ReadAllText($path);$changed=([regex]'(?m)^(stream-parse,1,(?:[0-9]+,){4})([0-9]+)').Replace($text,{param($m)$m.Groups[1].Value+([long]$m.Groups[2].Value+1)},1);if($changed-ceq $text){throw 'Stage mutation failed'};[IO.File]::WriteAllText($path,$changed);$message='*do not partition*'}
  source{$path=Join-Path $dir 'environment-factorial.json';$e=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;$e.source_sha256['crates/mdedit-markdown/src/syntax/metadata_storage.rs']='0'*64;$e|ConvertTo-Json -Depth 12|Set-Content $path;$message='*source pin differs*'}
  tool{$path=Join-Path $dir 'validation.json';$e=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;$e.tool_sha256['scripts/extract-phase8-parse-latency.ps1']='0'*64;$e|ConvertTo-Json -Depth 12|Set-Content $path;$message='*tool identity differs*'}
  pin{$path=Join-Path $dir 'cgu1-normal-0-baseline/process.csv';$p=Import-Csv $path;$p.launcher_affinity_after=1;$p|Export-Csv $path -NoTypeInformation;$message='*launcher affinity was not restored*'}
  excluded{$path=Join-Path $dir 'unaccepted.json';$p=Get-Content $path -Raw|ConvertFrom-Json;$p.accepted=$true;$p|ConvertTo-Json|Set-Content $path;$message='*unaccepted*'}
  pipeline-fixture{$path=Join-Path $pipeline 'mixed-1mb.csv';$p=@(Import-Csv $path);$p[5].fixture='other-fixture';$p|Export-Csv $path -NoTypeInformation;$message='*Pipeline row identity*'}
  pipeline-extra{Add-Content (Join-Path $pipeline 'mixed-1mb.csv') 'mixed-1mb,sample,900,edit,parse,100000000000,0';$message='*Pipeline row membership*'}
  pipeline-order{$path=Join-Path $pipeline 'mixed-1mb.csv';$p=@(Import-Csv $path);$swap=$p[8];$p[8]=$p[9];$p[9]=$swap;$p|Export-Csv $path -NoTypeInformation;$message='*Pipeline row order*'}
  pipeline-kind{Add-Content (Join-Path $pipeline 'mixed-1mb.csv') 'mixed-1mb,unexpected,0,load,parse,1,0';$message='*Pipeline row membership*'}
  pipeline-ns{$path=Join-Path $pipeline 'mixed-1mb.csv';$p=@(Import-Csv $path);$p[5].ns='NaN';$p|Export-Csv $path -NoTypeInformation;$message='*Pipeline numeric*'}
  pipeline-log-torn{[IO.File]::WriteAllText((Join-Path $pipeline 'mixed-1mb.stages.log'),'torn');$message='*Pipeline stage stream*'}
  pipeline-log-order{$path=Join-Path $pipeline 'mixed-1mb.stages.log';$p=[IO.File]::ReadAllLines($path);$swap=$p[0];$p[0]=$p[1];$p[1]=$swap;[IO.File]::WriteAllLines($path,$p);$message='*Pipeline stage stream*'}
  pipeline-elapsed-nan{$path=Join-Path $pipeline 'processes.csv';$p=Import-Csv $path;$p.elapsed_ms='NaN';$p|Export-Csv $path -NoTypeInformation;$message='*Pipeline observed guard*'}
  pipeline-elapsed-over{$path=Join-Path $pipeline 'processes.csv';$p=Import-Csv $path;$p.elapsed_ms='91000';$p|Export-Csv $path -NoTypeInformation;$message='*Pipeline observed guard*'}
  pipeline-peak{$path=Join-Path $pipeline 'processes.csv';$p=Import-Csv $path;$p.observed_peak_working_set_bytes='3000000000';$p|Export-Csv $path -NoTypeInformation;$message='*Pipeline observed guard*'}
  pipeline-summary{$path=Join-Path $pipeline 'summary.csv';$p=@(Import-Csv $path);$p[3].median_ms='-12345';$p|Export-Csv $path -NoTypeInformation;$message='*Pipeline summary*'}
  pipeline-summary-nan{$path=Join-Path $pipeline 'summary.csv';$p=@(Import-Csv $path);$p[3].median_ms='NaN';$p|Export-Csv $path -NoTypeInformation;$message='*Pipeline summary*'}
  pipeline-summary-missing{$path=Join-Path $pipeline 'summary.csv';$p=@(Import-Csv $path);$p[1..($p.Count-1)]|Export-Csv $path -NoTypeInformation;$message='*Pipeline summary*'}
  replay{foreach($file in @('kernel.csv','kernel.log','process.csv')){Copy-Item (Join-Path $dir "factor-normal-0-old/$file") (Join-Path $dir "factor-normal-1-old/$file") -Force};$message='*Duplicate primary capture*'}
  excluded-log{[IO.File]::WriteAllText((Join-Path $dir 'pinned-stage-0-outline/kernel.log'),'torn');$message='*Raw capture identity*'}
  constructor-case{$path=Join-Path $dir 'constructor-kernel.log';$text=[IO.File]::ReadAllText($path);[IO.File]::WriteAllText($path,$text.Replace('ctor,0,0,0,','ctor,0,0,1,'));$message='*Constructor*'}
  constructor-identity{$path=Join-Path $dir 'constructor-kernel.log';$text=[IO.File]::ReadAllText($path);[IO.File]::WriteAllText($path,$text.Replace('Compiling pulldown-cmark','Compiling renamed'));$message='*Constructor log identity*'}
  constructor-source{$path=Join-Path $dir 'validation.json';$v=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;$v.constructor_source_sha256='0'*64;$v|ConvertTo-Json -Depth 12|Set-Content $path;$message='*Constructor source identity*'}
  stale{
   Audit $dir
   [IO.File]::WriteAllText((Join-Path $dir 'factor-normal-0-old/kernel.csv'),'torn')
   $message='*Unconfirmed latency tail*'
  }
 }
 try{
  Reject $dir $message
  if($case-ceq 'stale'){foreach($file in @('comparison.csv','process-observations.csv','diagnostic-gaps.csv','constructor-summary.csv','verification.json')){if(Test-Path (Join-Path $dir $file)){throw "Stale aggregate success survives: $file"}}}
  $cases++;Write-Output "PASS $case"
 }catch{$failures.Add("${case}: $($_.Exception.Message)");Write-Output "FAIL $case"}
}
if($failures.Count){throw ($failures-join "`n")}
Write-Output "PASS: $cases latency archive integrity cases ($root)"
