#Requires -Version 7.0
param([ValidateSet('All','Partition','Metadata','Children','Source','Tool','Drift','Constructor','Pair')][string]$Only='All')
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$source=Join-Path $repo 'docs/performance/2026-11-30-canonical-metadata'
$root=Join-Path $repo ('target/phase-08-canonical-metadata/audit-tests-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $root|Out-Null
function Copy-Evidence($name){$dir=Join-Path $root $name;New-Item -ItemType Directory $dir|Out-Null;Copy-Item -Path (Join-Path $source '*') -Destination $dir -Recurse -Force;return $dir}
function Reject($dir,[string[]]$messages){$failure=$null;try{& (Join-Path $source 'audit-evidence.ps1') -Directory $dir -Repository $repo|Out-Null}catch{$failure=$_.Exception.Message};$matches=@($messages|Where-Object{$null-ne $failure-and $failure-like $_});if($matches.Count-eq 0){throw "Expected $messages; observed $failure"}}
if($Only-eq 'All'){
 $dir=Copy-Evidence good
 & (Join-Path $source 'audit-evidence.ps1') -Directory $dir -Repository $repo|Out-Null
 $v=Get-Content (Join-Path $dir 'verification.json') -Raw|ConvertFrom-Json
 if($v.cohorts-ne 21-or $v.completed_builder_calls-ne 124-or $v.censored_builder_calls-ne 1-or $v.verified_retention_models-ne 62-or $v.verified_source_pins-ne 49-or $v.verified_tool_pins-ne 18-or $v.completed_storage_calls-ne 124-or $v.censored_storage_calls-ne 1-or $v.verified_storage_builder_frames-ne 124){throw 'Published storage archive membership differs'}
 Write-Output 'PASS original storage archive'
}
if($Only-in @('All','Partition')){
 $dir=Copy-Evidence partition;$path=Join-Path $dir 'detail-before-warmed/mixed-10kb.stages.log';$text=[IO.File]::ReadAllText($path)
 $pattern='(?m)^(builder-metric,[0-9]+,children,)([0-9]+)'
 $changed=([regex]$pattern).Replace($text,{param($m)$m.Groups[1].Value+([long]$m.Groups[2].Value+1)},1)
 if($changed-ceq $text){throw 'Partition mutation did not apply'};[IO.File]::WriteAllText($path,$changed)
 Reject $dir '*Builder counters do not partition*'
 Write-Output 'PASS invalid request partition'
}
if($Only-in @('All','Metadata')){
 $dir=Copy-Evidence metadata;$path=Join-Path $dir 'detail-after-warmed/mixed-10kb.stages.log';$text=[IO.File]::ReadAllText($path)
 $heading='(?m)^(storage-meta,1,heading_empty,[0-9]+,)0,0'
 $code='(?m)^(storage-meta,1,code,[0-9]+,)([0-9]+),([0-9]+)'
 if([regex]::Matches($text,$heading).Count-ne 1-or [regex]::Matches($text,$code).Count-ne 1){throw 'Metadata drift targets missing'}
 $text=([regex]$heading).Replace($text,('${1}1,88'),1)
 $text=([regex]$code).Replace($text,{param($m)$m.Groups[1].Value+([long]$m.Groups[2].Value-1)+','+([long]$m.Groups[3].Value-88)},1)
 [IO.File]::WriteAllText($path,$text)
 Reject $dir '*Metadata category backing changed outside selected values*'
 Write-Output 'PASS metadata category drift (warmup, cancelling totals)'
}
if($Only-in @('All','Children')){
 $dir=Copy-Evidence children;$path=Join-Path $dir 'detail-before-warmed/mixed-10kb.stages.log';$text=[IO.File]::ReadAllText($path)
 $pattern='(?m)^(storage-children,1,(paragraph_math|other),[0-9]+,[0-9]+,)([0-9]+)'
 if([regex]::Matches($text,$pattern).Count-ne 2){throw 'Child drift targets missing'}
 $text=([regex]$pattern).Replace($text,{param($m)$delta=if($m.Groups[2].Value-eq 'paragraph_math'){-1}else{1};$m.Groups[1].Value+([long]$m.Groups[3].Value+$delta)})
 [IO.File]::WriteAllText($path,$text)
 Reject $dir @('*Math paragraph capacity differs*','*Child slot change outside selected math policy*','*Storage categories differ from builder census*')
 Write-Output 'PASS child category drift (warmup, cancelling totals)'
}
if($Only-in @('All','Source')){
 $dir=Copy-Evidence source;$path=Join-Path $dir 'environment.json';$data=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable
 $data.variants.before.source_sha256['crates/mdedit-markdown/src/syntax.rs']='0'*64;$data|ConvertTo-Json -Depth 12|Set-Content $path
 Reject $dir '*Captured source identity differs*'
 Write-Output 'PASS false historical source pin'
}
if($Only-in @('All','Tool')){
 $dir=Copy-Evidence tool;$path=Join-Path $dir 'validation.json';$data=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable
 $data.tool_sha256['scripts/extract-phase8-storage.ps1']='0'*64;$data|ConvertTo-Json -Depth 12|Set-Content $path
 Reject $dir '*Validation tool identity differs*'
 Write-Output 'PASS false current tool pin'
}
if($Only-in @('All','Drift')){
 $dir=Copy-Evidence drift;$path=Join-Path $dir 'detail-after-warmed/mixed-10kb.stages.log';$text=[IO.File]::ReadAllText($path)
 $pattern='(?m)^(builder-metric,3,(node_payload|builder_stack),)([0-9]+)'
 if([regex]::Matches($text,$pattern).Count-ne 2){throw 'Component drift did not target two stages'}
 $changed=([regex]$pattern).Replace($text,{param($m)$delta=if($m.Groups[2].Value-eq 'node_payload'){-1}else{1};$m.Groups[1].Value+([long]$m.Groups[3].Value+$delta)})
 [IO.File]::WriteAllText($path,$changed)
 Reject $dir '*Unchanged builder component differs*'
 Write-Output 'PASS cancelling builder component drift'
}
if($Only-in @('All','Constructor')){
 $dir=Copy-Evidence constructor;$path=Join-Path $dir 'detail-after-warmed/mixed-10kb.stages.log';$text=[IO.File]::ReadAllText($path)
 $pattern='(?m)^(init-metric,1,(tree_nodes|other),)([0-9]+)'
 if([regex]::Matches($text,$pattern).Count-ne 2){throw 'Constructor drift targets missing'}
 $changed=([regex]$pattern).Replace($text,{param($m)$delta=if($m.Groups[2].Value-eq 'tree_nodes'){1}else{-1};$m.Groups[1].Value+([long]$m.Groups[3].Value+$delta)})
 [IO.File]::WriteAllText($path,$changed)
 Reject $dir '*Unchanged parse/constructor component differs*'
 Write-Output 'PASS cancelling constructor component drift'
}
if($Only-in @('All','Pair')){
 $dir=Copy-Evidence pair
 foreach($variant in @('before','after')){
  $path=Join-Path $dir "detail-$variant-warmed/mixed-10kb.stages.log";$text=[IO.File]::ReadAllText($path)
  $pattern='(?m)^(storage-children,1,(paragraph_other|list_item),[0-9]+,[0-9]+,)([0-9]+)'
  if([regex]::Matches($text,$pattern).Count-ne 2){throw 'Paired census targets missing'}
  $text=([regex]$pattern).Replace($text,{param($m)$delta=if($m.Groups[2].Value-eq 'paragraph_other'){1}else{-1};$m.Groups[1].Value+([long]$m.Groups[3].Value+$delta)})
  [IO.File]::WriteAllText($path,$text)
 }
 Reject $dir '*Storage categories differ from builder census*'
 Write-Output 'PASS paired absolute census drift (same totals/deltas)'
}
Write-Output "PASS: storage archive audit $Only cases ($root)"
