#Requires -Version 7.0
param([ValidateSet('All','Source','Tool','Confirmation','History','Ownership','Distribution')][string]$Only='All')
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$source=Join-Path $repo 'docs/performance/2026-11-30-metadata-ownership'
$root=Join-Path $repo ('target/phase-08-metadata-ownership/audit-tests-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory $root -Force|Out-Null
function Copy-Evidence($name){
 $dir=Join-Path $root $name;New-Item -ItemType Directory $dir|Out-Null
 Copy-Item -Path (Join-Path $source '*') -Destination $dir -Recurse -Force
 return $dir
}
function Reject($dir,$message){
 $failure=$null
 try{& (Join-Path $source 'audit-evidence.ps1') -Directory $dir -Repository $repo|Out-Null}catch{$failure=$_.Exception.Message}
 if($null-eq $failure-or $failure-notlike $message){throw "Expected $message; observed $failure"}
}
if($Only-eq 'All'){
$dir=Copy-Evidence 'good'
& (Join-Path $source 'audit-evidence.ps1') -Directory $dir -Repository $repo|Out-Null
$verification=Get-Content (Join-Path $dir 'verification.json') -Raw|ConvertFrom-Json
if($verification.cohorts-ne 21-or $verification.completed_constructor_calls-ne 125-or $verification.completed_ownership_calls-ne 125-or $verification.verified_source_pins-ne 32-or $verification.verified_tool_pins-ne 10-or $verification.verified_ownership_input_frames-ne 62-or $verification.matching_actual_streaming_counter_values-ne 744){throw 'Published archive membership changed'}
$dir=Copy-Evidence 'provenance'
$rows=@(Import-Csv (Join-Path $dir 'cohorts.csv'));$rows[0].source_commit='0000000000000000000000000000000000000000';$rows|Export-Csv (Join-Path $dir 'cohorts.csv') -NoTypeInformation
Reject $dir '*provenance differs*'
$dir=Copy-Evidence 'extra-sample'
$path=Join-Path $dir 'normal-before-warmed/mixed-10kb.csv'
$rows=@(Import-Csv $path);$extra=$rows|Where-Object{$_.kind-eq 'sample'-and $_.sample-eq '0'}|Select-Object *
foreach($row in $extra){$row.sample='5'}
@($rows)+@($extra)|Export-Csv $path -NoTypeInformation
Reject $dir '*Timed row membership differs*'
$dir=Copy-Evidence 'partition'
$path=Join-Path $dir 'detail-before-warmed/mixed-10kb.stages.log'
$text=[IO.File]::ReadAllText($path)
$pattern='(?m)^(init-metric,[0-9]+,tree_nodes,)([0-9]+)'
$changed=([regex]$pattern).Replace($text,{param($match)$match.Groups[1].Value+([long]$match.Groups[2].Value+1)},1)
if($changed-ceq $text){throw 'Partition mutation did not apply'}
[IO.File]::WriteAllText($path,$changed)
Reject $dir '*Constructor counters do not partition*'
}
if($Only-in @('All','Source')){
 $dir=Copy-Evidence 'source-pin';$path=Join-Path $dir 'environment.json'
 $identity=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable
 $identity.variants.before.source_sha256['scripts/profile-phase8.ps1']='0'*64
 $identity|ConvertTo-Json -Depth 12|Set-Content $path
 Reject $dir '*Captured source identity differs*'
}
if($Only-in @('All','Tool')){
 $dir=Copy-Evidence 'tool-pin';$path=Join-Path $dir 'validation.json'
 $validation=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable
 $validation.tool_sha256['scripts/extract-phase8-ownership.ps1']='0'*64
 $validation|ConvertTo-Json -Depth 12|Set-Content $path
 Reject $dir '*Validation tool identity differs*'
}
if($Only-in @('All','Confirmation')){
 $dir=Copy-Evidence 'paired-confirmation-drift'
 foreach($name in @('confirm-a1','confirm-b1')){
  $path=Join-Path $dir "$name/mixed-1mb.csv";$rows=@(Import-Csv $path)
  $changed=@($rows|Where-Object{$_.kind-eq 'meta-sample'-and $_.sample-eq '0'-and $_.phase-eq 'edit'-and $_.stage-eq 'syntax_digest_hi'})
  if($changed.Count-ne 1-or $changed[0].items-eq '0'){throw 'Confirmation mutation did not target a nonzero digest'}
  $changed[0].items='0';$rows|Export-Csv $path -NoTypeInformation
 }
 Reject $dir '*Confirmation metadata differs from primary workload*'
}
if($Only-in @('All','History')){
 $dir=Copy-Evidence 'unavailable-history';$path=Join-Path $dir 'environment.json'
 $identity=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable;$identity.variants.before.source_commit='0'*40
 $identity|ConvertTo-Json -Depth 12|Set-Content $path
 $path=Join-Path $dir 'cohorts.csv';$rows=@(Import-Csv $path)
 foreach($row in $rows){if($row.variant-eq 'before'){$row.source_commit='0'*40}}
 $rows|Export-Csv $path -NoTypeInformation
 Reject $dir '*Historical source commit unavailable*'
}
if($Only-in @('All','Ownership')){
 $dir=Copy-Evidence 'ownership-capacity';$path=Join-Path $dir 'detail-before-warmed/mixed-10kb.stages.log'
 $text=[IO.File]::ReadAllText($path)
 $pattern='(?m)^(ownership-metric,[0-9]+,fenced_info,borrowed,[0-9]+,[0-9]+,)([0-9]+)'
 $changed=([regex]$pattern).Replace($text,{param($match)$match.Groups[1].Value+([long]$match.Groups[2].Value+1)},1)
 if($changed-ceq $text){throw 'Ownership capacity mutation did not apply'}
 [IO.File]::WriteAllText($path,$changed)
 Reject $dir '*Actual ownership allocation/capacity model differs*'
}
if($Only-in @('All','Distribution')){
 foreach($case in @(@{name='sample-calls';call=3;column=4;variant='after';sign=-1},@{name='warmup-calls';call=1;column=4;variant='after';sign=-1},@{name='sample-input';call=3;column=5;variant='before';sign=1})){
  $dir=Copy-Evidence ('ownership-'+$case.name);$path=Join-Path $dir ('detail-'+$case.variant+'-warmed/mixed-10kb.stages.log')
  $text=[IO.File]::ReadAllText($path);$pattern='(?m)^ownership-metric,'+$case.call+',(fenced_info|link_destination),borrowed,[^\r\n]+'
  $matches=[regex]::Matches($text,$pattern)
  if($matches.Count-ne 2){throw 'Distribution mutation did not target two fields'}
  $changed=([regex]$pattern).Replace($text,{
   param($match)
   $parts=$match.Value-split ',';$delta=if($parts[2]-eq 'fenced_info'){$case.sign}else{-$case.sign}
   $parts[$case.column]=[string]([long]$parts[$case.column]+$delta)
   return $parts-join ','
  })
  if($changed-ceq $text){throw 'Distribution mutation did not apply'}
  [IO.File]::WriteAllText($path,$changed)
  Reject $dir '*Ownership input distribution changed within frame*'
 }
}
Write-Output "PASS: archive audit $Only cases ($root)"
