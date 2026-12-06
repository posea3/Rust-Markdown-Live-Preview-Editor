#Requires -Version 7.3
$ErrorActionPreference='Stop';$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $repo scripts/phase8-diagnostic-scratch.ps1)
$own=Join-Path $repo ('target/phase-08-owned-payload-costs/scratch-tests-'+[guid]::NewGuid().ToString('N'));$root=Join-Path $own generated
$dir=Join-Path $own inputs;New-Item -ItemType Directory $dir -Force|Out-Null;Set-Content (Join-Path $dir original.csv) preserved
$result=Invoke-Phase8DiagnosticScratch -Repository $repo -Root $root -Work {param($path) Copy-Item -LiteralPath (Join-Path $dir original.csv) -Destination $path;42}
if($result-ne 42-or @(Get-ChildItem $root -Force).Count){throw 'Successful diagnostic scratch was not removed'};$cases=1
$failure=$null;try{Invoke-Phase8DiagnosticScratch $repo $root {param($path) Set-Content (Join-Path $path failed.log) evidence;throw 'expected diagnostic failure'}}catch{$failure=$_.Exception.Message}
$kept=@(Get-ChildItem $root -Directory);if($failure-cne 'expected diagnostic failure'-or $kept.Count-ne 1-or -not (Test-Path (Join-Path $kept[0].FullName failed.log))){throw 'Failed diagnostic evidence was removed'};$cases++
$sentinel=Join-Path $own sentinel;New-Item -ItemType Directory $sentinel|Out-Null;Set-Content (Join-Path $sentinel keep.txt) unchanged
$bad=@{directory=$kept[0].FullName;root=$root;token='f'*32};$failed=$false;try{Remove-Phase8DiagnosticScratch $repo $bad}catch{$failed=$true};if(-not $failed-or -not (Test-Path (Join-Path $sentinel keep.txt))){throw 'Foreign scratch ownership accepted'};$cases++
if($IsWindows){
 $linked=Join-Path $own linked;New-Item -ItemType Junction -Path $linked -Target $sentinel|Out-Null
 $failed=$false;try{Invoke-Phase8DiagnosticScratch $repo $linked {throw 'should not run'}}catch{$failed=$true};if(-not $failed){throw 'Linked scratch ancestor accepted'};$cases++
 $failed=$false;try{Invoke-Phase8DiagnosticScratch $repo $root {param($path) New-Item -ItemType Junction -Path (Join-Path $path link) -Target $sentinel|Out-Null}}catch{$failed=$true}
 if(-not $failed-or (Get-Content (Join-Path $sentinel keep.txt))-cne 'unchanged'){throw 'Linked scratch child deleted target'};$cases++
}
$failed=$false;try{Invoke-Phase8DiagnosticScratch $repo (Join-Path $repo docs) {throw 'should not run'}}catch{$failed=$true};if(-not $failed){throw 'Scratch outside target accepted'};$cases++
"PASS: $cases diagnostic success/failure/ownership/link/boundary cases"
