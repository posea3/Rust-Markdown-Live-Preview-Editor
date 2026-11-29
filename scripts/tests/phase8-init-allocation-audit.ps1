#Requires -Version 7.0
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$source=Join-Path $repo 'docs/performance/2026-11-29-parser-init-allocations'
$root=Join-Path $repo ('target/phase-08-parser-init-allocations/audit-tests-'+[guid]::NewGuid().ToString('N'))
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
$dir=Copy-Evidence 'good'
& (Join-Path $source 'audit-evidence.ps1') -Directory $dir -Repository $repo|Out-Null
$verification=Get-Content (Join-Path $dir 'verification.json') -Raw|ConvertFrom-Json
if($verification.cohorts-ne 21-or $verification.completed_constructor_calls-ne 124-or $verification.matching_actual_streaming_counter_values-ne 744){throw 'Published archive membership changed'}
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
Write-Output "PASS: valid archive and3 rejected evidence mutations ($root)"
