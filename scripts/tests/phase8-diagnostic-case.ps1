#Requires -Version 7.3
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-diagnostic-scratch.ps1)
$lower=Join-Path $repo target/case-probe;$upper=Join-Path $repo TARGET/case-probe
if(-not (Test-Phase8DiagnosticScratchBoundary $repo $lower $false)){throw 'Exact Unix target prefix rejected'};$cases=1
if(Test-Phase8DiagnosticScratchBoundary $repo $upper $false){throw 'Unix TARGET sibling accepted'};$cases++
if(-not (Test-Phase8DiagnosticScratchBoundary $repo $upper $true)){throw 'Windows target alias rejected'};$cases++
foreach($path in @((Join-Path $repo targeted/probe),(Join-Path $repo target/../docs/probe),(Join-Path $repo target))){foreach($windows in $true,$false){if(Test-Phase8DiagnosticScratchBoundary $repo $path $windows){throw 'Target boundary escape accepted'};$cases++}}
$actual=Assert-Phase8DiagnosticScratchRoot $repo $lower;if($actual-cne [IO.Path]::GetFullPath($lower)){throw 'Actual platform root differs'};$cases++
$failed=$false;try{Assert-Phase8DiagnosticScratchRoot $repo $upper|Out-Null}catch{$failed=$true}
if($failed-eq [bool]$IsWindows){throw 'Actual platform case policy differs'};$cases++
"PASS: $cases Unix/Windows exact target boundary cases"
