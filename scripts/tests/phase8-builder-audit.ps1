#Requires -Version 7.0
param([ValidateSet('All','Partition','Capacity','Source','Tool','Drift')][string]$Only='All')
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$source=Join-Path $repo 'docs/performance/2026-11-30-builder-allocations'
$root=Join-Path $repo ('target/phase-08-builder-allocations/audit-tests-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $root|Out-Null
function Copy-Evidence($name){$dir=Join-Path $root $name;New-Item -ItemType Directory $dir|Out-Null;Copy-Item -Path (Join-Path $source '*') -Destination $dir -Recurse -Force;return $dir}
function Reject($dir,$message){$failure=$null;try{& (Join-Path $source 'audit-evidence.ps1') -Directory $dir -Repository $repo|Out-Null}catch{$failure=$_.Exception.Message};if($null-eq $failure-or $failure-notlike $message){throw "Expected $message; observed $failure"}}
if($Only-eq 'All'){
 $dir=Copy-Evidence good
 & (Join-Path $source 'audit-evidence.ps1') -Directory $dir -Repository $repo|Out-Null
 $v=Get-Content (Join-Path $dir 'verification.json') -Raw|ConvertFrom-Json
 if($v.cohorts-ne 21-or $v.completed_builder_calls-ne 124-or $v.censored_builder_calls-ne 1-or $v.verified_retention_models-ne 62-or $v.verified_source_pins-ne 38-or $v.verified_tool_pins-ne 16){throw 'Published builder archive membership differs'}
}
if($Only-in @('All','Partition')){
 $dir=Copy-Evidence partition;$path=Join-Path $dir 'detail-before-warmed/mixed-10kb.stages.log';$text=[IO.File]::ReadAllText($path)
 $pattern='(?m)^(builder-metric,[0-9]+,children,)([0-9]+)'
 $changed=([regex]$pattern).Replace($text,{param($m)$m.Groups[1].Value+([long]$m.Groups[2].Value+1)},1)
 if($changed-ceq $text){throw 'Partition mutation did not apply'};[IO.File]::WriteAllText($path,$changed)
 Reject $dir '*Builder counters do not partition*'
}
if($Only-in @('All','Capacity')){
 $dir=Copy-Evidence capacity;$path=Join-Path $dir 'detail-before-warmed/mixed-10kb.stages.log';$text=[IO.File]::ReadAllText($path)
 $pattern='(?m)^(builder-shape,[0-9]+,(?:[0-9]+,){8})([0-9]+)'
 $changed=([regex]$pattern).Replace($text,{param($m)$m.Groups[1].Value+([long]$m.Groups[2].Value+1)},1)
 if($changed-ceq $text){throw 'Capacity mutation did not apply'};[IO.File]::WriteAllText($path,$changed)
 Reject $dir '*Child slot change outside selected list policy*'
}
if($Only-in @('All','Source')){
 $dir=Copy-Evidence source;$path=Join-Path $dir 'environment.json';$envData=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable
 $envData.variants.before.source_sha256['crates/mdedit-markdown/src/syntax.rs']='0'*64;$envData|ConvertTo-Json -Depth 12|Set-Content $path
 Reject $dir '*Captured source identity differs*'
}
if($Only-in @('All','Tool')){
 $dir=Copy-Evidence tool;$path=Join-Path $dir 'validation.json';$data=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable
 $data.tool_sha256['scripts/extract-phase8-builder.ps1']='0'*64;$data|ConvertTo-Json -Depth 12|Set-Content $path
 Reject $dir '*Validation tool identity differs*'
}
if($Only-in @('All','Drift')){
 $dir=Copy-Evidence drift;$path=Join-Path $dir 'detail-after-warmed/mixed-10kb.stages.log';$text=[IO.File]::ReadAllText($path)
 $pattern='(?m)^(builder-metric,3,(node_payload|builder_stack),)([0-9]+)'
 if([regex]::Matches($text,$pattern).Count-ne 2){throw 'Component drift did not target two stages'}
 $changed=([regex]$pattern).Replace($text,{param($m)$delta=if($m.Groups[2].Value-eq 'node_payload'){-1}else{1};$m.Groups[1].Value+([long]$m.Groups[3].Value+$delta)})
 if($changed-ceq $text){throw 'Component drift mutation did not apply'};[IO.File]::WriteAllText($path,$changed)
 Reject $dir '*Unchanged builder component differs*'
}
Write-Output "PASS: builder archive audit $Only cases ($root)"
