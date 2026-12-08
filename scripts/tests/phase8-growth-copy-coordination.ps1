#Requires -Version 7.3
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-growth-copy.ps1)
$first=Enter-Phase8GrowthCopyCapture $repo;$cases=0
try{$failed=$false;try{$other=Enter-Phase8GrowthCopyCapture $repo;$other.Dispose()}catch{$failed=$true};if(-not $failed){throw 'Concurrent capture accepted'};$cases++}finally{$first.Dispose()}
$again=Enter-Phase8GrowthCopyCapture $repo;$again.Dispose();$cases++
$head=(git -C $repo rev-parse HEAD).Trim();$base=Get-Phase8GrowthCopyRuntime baseline ''
Assert-Phase8GrowthCopyBuildController $repo $base $head $base;$cases++
foreach($bad in @('HEAD',('A'*40),('0'*40))){$failed=$false;try{Assert-Phase8GrowthCopyBuildController $repo $bad $head $base}catch{$failed=$true};if(-not $failed){throw 'Unverifiable build controller accepted'};$cases++}
"PASS: $cases exclusive capture/release/frozen controller ancestry cases"
