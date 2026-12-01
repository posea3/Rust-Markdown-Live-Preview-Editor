#Requires -Version 7.0
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$source=Join-Path $repo 'docs/performance/2026-12-01-parse-latency'
$root=Join-Path $repo ('target/phase-08-parse-latency/audit-tests-'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory -Force $root|Out-Null
function Copy-Evidence($name){$dir=Join-Path $root $name;New-Item -ItemType Directory $dir|Out-Null;Copy-Item -Path (Join-Path $source '*') -Destination $dir -Recurse -Force;return $dir}
function Audit($dir){& (Join-Path $source 'audit-evidence.ps1') -Directory $dir -Repository $repo|Out-Null}
function Reject($dir,$pattern){$failure=$null;try{Audit $dir}catch{$failure=$_.Exception.Message};if($null-eq $failure-or $failure-notlike $pattern){throw "Expected $pattern; observed $failure"}}
$dir=Copy-Evidence good;Audit $dir;$v=Get-Content (Join-Path $dir 'verification.json') -Raw|ConvertFrom-Json
if($v.cohorts-ne 107-or $v.kernel_cohorts-ne 95-or $v.pipeline_cohorts-ne 12-or $v.accepted_kernel_samples-ne 1746-or $v.unaccepted_trials-ne 1){throw 'Latency archive membership differs'}
$cases=1
foreach($case in @('duplicate','order','missing','digest','stage','source','tool','pin','excluded')){
 $dir=Copy-Evidence $case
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
 }
 Reject $dir $message;$cases++;Write-Output "PASS $case"
}
Write-Output "PASS: $cases latency archive integrity cases ($root)"
