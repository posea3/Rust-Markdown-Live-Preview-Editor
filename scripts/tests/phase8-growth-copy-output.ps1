#Requires -Version 7.3
param([string]$FixtureDirectory='')
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-growth-copy.ps1)
$fixture=if($FixtureDirectory){$FixtureDirectory}else{Join-Path $repo ('target/phase-08-growth-copy-hotpath/output-tests-'+[guid]::NewGuid().ToString('N'))};$fixture=Assert-Phase8GrowthCopyOutput $repo $fixture;New-Item -ItemType Directory $fixture|Out-Null
$outside=Join-Path $fixture redirected;New-Item -ItemType Directory $outside|Out-Null;$link=Join-Path $fixture link
New-Item -ItemType $(if($IsWindows){'Junction'}else{'SymbolicLink'}) -Path $link -Target $outside|Out-Null
$cases=0
# Retained in this plan's guarded scratch cleanup, including the link itself.
$output=Join-Path $link native
try{& (Join-Path $repo scripts/capture-phase8-growth-copy.ps1) -BuildDirectory $fixture -CandidateCommit ('a'*40) -Group native -Profiler (Join-Path $fixture missing.exe) -Directory $output|Out-Null}catch{}
if(Test-Path (Join-Path $outside native)){throw 'Growth wrapper wrote through linked output before rejecting inputs'};$cases++
$normal=Join-Path $fixture fresh;if((Assert-Phase8GrowthCopyOutput $repo $normal)-cne [IO.Path]::GetFullPath($normal)){throw 'Fresh owned output rejected'};$cases++
foreach($bad in @($fixture,(Join-Path $link fresh),(Join-Path $repo target/phase-08-other/output),(Join-Path $repo docs/output))){$failed=$false;try{Assert-Phase8GrowthCopyOutput $repo $bad|Out-Null}catch{$failed=$true};if(-not $failed){throw 'Unsafe/existing output accepted'};$cases++}
"PASS: $cases growth/copy writer containment/link/freshness cases"
