#Requires -Version 7.3
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$helper=Join-Path $repo scripts/phase8-group-parse-scan-diagnostics.ps1
if(Test-Path $helper){. $helper}
$canonical=Join-Path $repo docs/performance/2026-12-04-group-parse-scan-diagnostics
$null=Test-Phase8GroupParseScanDiagnostics $canonical $repo
$root=Join-Path $repo ('target/phase-08-group-parse-scan-costs/diagnostic-faults-'+[guid]::NewGuid().ToString('N'));$cases=1
foreach($fault in @('missing','trimmed','outcome')){
 $dir=Join-Path $root $fault;New-Item -ItemType Directory (Split-Path $dir -Parent) -Force|Out-Null
 Copy-Item -LiteralPath $canonical -Destination $dir -Recurse
 switch($fault){
  missing{Remove-Item -LiteralPath (Join-Path $dir candidate-cpu-mixed-10kb/stdout.log)}
  trimmed{$m=Get-Content (Join-Path $dir raw.manifest.json) -Raw|ConvertFrom-Json -AsHashtable;$m.files=@{};$m.attempts=@();$m|ConvertTo-Json -Depth 8|Set-Content (Join-Path $dir raw.manifest.json)}
  outcome{Set-Content -LiteralPath (Join-Path $dir catalog.csv) -Value 'omitted'}
 }
 $failed=$false;try{Test-Phase8GroupParseScanDiagnostics $dir $repo|Out-Null}catch{if($_.Exception.Message-notlike '*Group parse scan*'){throw};$failed=$true}
 if(-not $failed){throw "Diagnostic mutation accepted: $fault"};$cases++
}
Write-Output "PASS: $cases group parse scan retained inventory/outcome cases"
