#Requires -Version 7.3
param([string]$ScratchRoot='target/phase-08-edit-source-costs')
$ErrorActionPreference='Stop'
$repo=Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$helper=Join-Path $repo scripts/phase8-edit-costs-diagnostics.ps1
if(Test-Path -LiteralPath $helper){. $helper}
$source=Join-Path $repo docs/performance/2026-12-04-edit-source-diagnostics
$verified=Test-Phase8EditCostDiagnostics -Directory $source -Repository $repo
if($verified.attempts-ne 33-or $verified.files-ne 267-or $verified.failed-ne 1){throw 'Literal retained attempt/file/outcome counts differ'}
$root=Join-Path $repo ($ScratchRoot+'/diagnostics-model-'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory $root|Out-Null
$cases=1
foreach($fault in @('empty','omit-failure','outcome','extra','missing','repinned-byte')){
 $dir=Join-Path $root $fault;Copy-Item -LiteralPath $source -Destination $dir -Recurse -Force
 $path=Join-Path $dir raw.manifest.json;$m=Get-Content $path -Raw|ConvertFrom-Json -AsHashtable
 switch($fault){
  empty{$m.files=@{}}
  omit-failure{$failed='development/dev-wrong-kind-4ce1f43ef9a440bf9b941108c1e8af36';foreach($file in @($m.files.Keys|Where-Object {$_-like ($failed+'/*')})){$m.files.Remove($file)};$target=[IO.Path]::GetFullPath((Join-Path $dir $failed));if(-not $target.StartsWith([IO.Path]::GetFullPath($dir)+[IO.Path]::DirectorySeparatorChar,[StringComparison]::Ordinal)){throw 'Diagnostic test deletion escaped case root'};Remove-Item -LiteralPath $target -Recurse -Force}
  outcome{$c=@(Import-Csv (Join-Path $dir catalog.csv));$r=@($c|Where-Object process_status -CEQ failed)[0];$r.process_status='completed';$r.exit_code='0';$c|Export-Csv (Join-Path $dir catalog.csv) -NoTypeInformation;$m.files['catalog.csv']=(Get-FileHash (Join-Path $dir catalog.csv)).Hash}
  extra{Set-Content -LiteralPath (Join-Path $dir unlisted.txt) extra}
  missing{Remove-Item -LiteralPath (Join-Path $dir catalog.csv)}
  repinned-byte{Add-Content -LiteralPath (Join-Path $dir probe-initial-rejection.txt) changed;$m.files['probe-initial-rejection.txt']=(Get-FileHash (Join-Path $dir probe-initial-rejection.txt)).Hash}
 }
 $m|ConvertTo-Json -Depth 8|Set-Content -LiteralPath $path
 $failure=$null;try{Test-Phase8EditCostDiagnostics -Directory $dir -Repository $repo|Out-Null}catch{$failure=$_.Exception.Message}
 if(-not $failure-or $failure-notlike '*Edit-cost*'){throw "Retained diagnostic mutation accepted: $fault / $failure"};$cases++
}
Write-Output "PASS: $cases fixed diagnostic inventory/outcome cases"
