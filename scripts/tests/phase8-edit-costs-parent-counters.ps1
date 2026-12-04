#Requires -Version 7.3
param([string]$ReaderScript)
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
if(-not $ReaderScript){$ReaderScript=Join-Path $repo scripts/phase8-edit-costs.ps1}
. $ReaderScript
$dir=Join-Path $repo docs/performance/2026-12-04-edit-source-allocation/edit-0-stages-baseline
$lines=[IO.File]::ReadAllLines((Join-Path $dir stdout.log));$cpu=@(Import-Csv (Join-Path $dir cpu.csv));$meta=Get-Content (Join-Path $dir capture.json) -Raw|ConvertFrom-Json -AsHashtable;$process=Get-Content (Join-Path $dir process.json) -Raw|ConvertFrom-Json -AsHashtable
$null=Read-Phase8EditCostRecords -Lines $lines -Cpu $cpu -Capture $meta -Process $process
$row=@($lines|Where-Object {$_-like 'ROW,*,projection,*'})[0];$cases=1
foreach($index in @(9,10,11,12,13)){
 $parts=$row-split ',';$parts[$index]=if($index-eq 9){'1'}elseif($index-eq 12){'1000001'}else{'0'}
 $bad=$lines.Replace($row,($parts-join ','));$failure=$null
 try{Read-Phase8EditCostRecords -Lines $bad -Cpu $cpu -Capture $meta -Process $process|Out-Null}catch{$failure=$_.Exception.Message}
 if(-not $failure-or $failure-notlike '*Edit-cost*'){throw "Child allocation counter exceeded inclusive parent: column $index"};$cases++
}
Write-Output "PASS: $cases actual staged inclusive allocation counter cases"
