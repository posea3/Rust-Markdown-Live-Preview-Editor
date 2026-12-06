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
if($IsWindows){
 $alias=$repo.ToUpperInvariant();$root=Join-Path $repo target/phase-08-stack-cpu-costs
 $null=Assert-Phase8DiagnosticScratchRoot $repo (Join-Path $alias target/case-alias);$cases++
 $null=Assert-Phase8DiagnosticScratchRoot $alias (Join-Path $repo target/case-alias);$cases++
 $token=[guid]::NewGuid().ToString('N');$dir=Join-Path $root ('recompute-'+$token);New-Item -ItemType Directory $dir|Out-Null
 [IO.File]::WriteAllText((Join-Path $dir .phase8-diagnostic-scratch),('phase8-diagnostic-scratch-v1/'+$token));Set-Content (Join-Path $dir value.txt) safe
 Remove-Phase8DiagnosticScratch $repo @{root=$root.ToUpperInvariant();directory=$dir.ToUpperInvariant();token=$token}
 if(Test-Path $dir){throw 'Windows aliased owned scratch was not removed'};$cases++
 "PASS: 3 actual Windows checkout-prefix/ownership alias cases"
}
